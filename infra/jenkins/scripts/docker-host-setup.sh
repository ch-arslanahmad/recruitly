#!/usr/bin/env bash
set -Eeuo pipefail

log() {
  printf '[docker-host-setup] %s\n' "$*"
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

log "Adding Docker's official Ubuntu package repository."
apt-get update
apt-get install --yes ca-certificates curl
install -m 0755 -d /etc/apt/keyrings
curl --fail --location --silent --show-error --retry 5 \
  https://download.docker.com/linux/ubuntu/gpg \
  --output /etc/apt/keyrings/docker.asc
chmod 0644 /etc/apt/keyrings/docker.asc

cat > /etc/apt/sources.list.d/docker.sources <<REPOSITORY
Types: deb
URIs: https://download.docker.com/linux/ubuntu
Suites: ${UBUNTU_CODENAME:-${VERSION_CODENAME}}
Components: stable
Architectures: $(dpkg --print-architecture)
Signed-By: /etc/apt/keyrings/docker.asc
REPOSITORY

log "Installing Docker Engine, Buildx, and Compose."
apt-get update
apt-get install --yes docker-ce docker-ce-cli containerd.io \
  docker-buildx-plugin docker-compose-plugin
systemctl enable --now docker

log "Checking Docker Engine and Compose."
docker info >/dev/null || fail "Docker Engine is not responding."
docker compose version

log "Preparing the Jenkins deployment account."
if ! id --user jenkins-deploy >/dev/null 2>&1; then
  useradd --create-home --shell /bin/bash jenkins-deploy
fi
usermod --append --groups docker jenkins-deploy
install -d -o jenkins-deploy -g jenkins-deploy -m 0755 \
  /home/jenkins-deploy/recruitly

log "Docker host setup is complete."
