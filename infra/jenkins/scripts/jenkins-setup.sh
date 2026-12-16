#!/usr/bin/env bash
set -Eeuo pipefail

log() {
  printf '[jenkins-setup] %s\n' "$*"
}

fail() {
  log "ERROR: $*"
  exit 1
}

if [[ "${EUID}" -ne 0 ]]; then
  fail "Run this script as root."
fi

if [[ ! -r /etc/os-release ]]; then
  fail "Cannot identify the operating system."
fi

# This script is written for the Ubuntu 24.04 AMI used by this project.
source /etc/os-release
if [[ "${ID:-}" != "ubuntu" || "${VERSION_ID:-}" != "24.04" ]]; then
  fail "Expected Ubuntu 24.04; found ${PRETTY_NAME:-unknown}."
fi

# Keep a small, persistent swap file as a buffer for temporary memory pressure.
swap_file="/swapfile"
swap_size_bytes=$((1024 * 1024 * 1024))
if ! swapon --noheadings --raw --show=NAME | grep --fixed-strings --line-regexp --quiet "${swap_file}"; then
  if [[ ! -e "${swap_file}" ]]; then
    available_kib="$(df --output=avail / | tail -n 1 | tr -d ' ')"
    if (( available_kib < 1153434 )); then
      fail "Not enough free disk space to create a 1-GiB swap file safely."
    fi
    fallocate --length "${swap_size_bytes}" "${swap_file}"
  elif [[ ! -f "${swap_file}" || "$(stat --format=%s "${swap_file}")" -ne "${swap_size_bytes}" ]]; then
    fail "${swap_file} already exists but is not the expected 1-GiB regular file; refusing to replace it."
  fi

  chmod 0600 "${swap_file}"
  mkswap "${swap_file}"
  swapon "${swap_file}"
fi

if ! grep --fixed-strings --line-regexp --quiet "${swap_file} none swap sw 0 0" /etc/fstab; then
  printf '%s\n' "${swap_file} none swap sw 0 0" >> /etc/fstab
fi
log "Enabled a persistent 1-GiB swap file."

export DEBIAN_FRONTEND=noninteractive

log "Installing Java and repository tools."
apt-get update
apt-get install --yes ca-certificates curl fontconfig openjdk-21-jre

log "Adding the Jenkins Long-Term Support package repository."
install -m 0755 -d /etc/apt/keyrings
curl --fail --location --silent --show-error --retry 5 \
  https://pkg.jenkins.io/debian-stable/jenkins.io-2026.key \
  --output /etc/apt/keyrings/jenkins-keyring.asc
chmod 0644 /etc/apt/keyrings/jenkins-keyring.asc

cat > /etc/apt/sources.list.d/jenkins.list <<'REPOSITORY'
deb [signed-by=/etc/apt/keyrings/jenkins-keyring.asc] https://pkg.jenkins.io/debian-stable binary/
REPOSITORY

log "Installing and starting Jenkins."
apt-get update
apt-get install --yes jenkins
systemctl enable --now jenkins

log "Waiting for the Jenkins web service."
for attempt in $(seq 1 180); do
  if curl --fail --silent --show-error --max-time 3 \
    http://127.0.0.1:8080/login >/dev/null 2>&1; then
    log "Jenkins is responding on port 8080."
    exit 0
  fi
  sleep 5
done

systemctl status jenkins --no-pager || true
fail "Jenkins did not respond on port 8080 within 15 minutes."
