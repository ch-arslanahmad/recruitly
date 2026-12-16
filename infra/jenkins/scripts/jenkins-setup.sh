#!/usr/bin/env bash
set -Eeuo pipefail

log() {
  printf '[jenkins-setup] %s\n' "$*"
}

fail() {
  log "ERROR: $*"
  exit 1
}

jenkins_version="2.580.3"
plugin_manager_version="2.17.0"
plugin_manager_sha256="791f4b82363b6ee5686c180cb203237b4452d25154102caa3c960d662714f497"
plugin_manifest="/usr/local/share/jenkins/plugins.txt"
casc_source="/usr/local/share/jenkins/jenkins.yaml"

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
apt-get install --yes "jenkins=${jenkins_version}"

# Package installation can start Jenkins. Stop it before writing plugin files.
systemctl stop jenkins || true

if [[ ! -r "${plugin_manifest}" ]]; then
  fail "Plugin manifest not found at ${plugin_manifest}."
fi
if [[ ! -r "${casc_source}" ]]; then
  fail "Jenkins Configuration as Code file not found at ${casc_source}."
fi

log "Downloading the pinned Jenkins Plugin Installation Manager."
plugin_manager_jar="/usr/local/lib/jenkins-plugin-manager-${plugin_manager_version}.jar"
install -d -m 0755 /usr/local/lib
curl --fail --location --silent --show-error --retry 5 \
  "https://github.com/jenkinsci/plugin-installation-manager-tool/releases/download/${plugin_manager_version}/jenkins-plugin-manager-${plugin_manager_version}.jar" \
  --output "${plugin_manager_jar}"
printf '%s  %s\n' "${plugin_manager_sha256}" "${plugin_manager_jar}" \
  | sha256sum --check --status \
  || fail "Jenkins Plugin Installation Manager checksum verification failed."

log "Resolving and downloading the pinned Jenkins plugins."
plugin_download_dir="$(mktemp --directory /tmp/jenkins-plugins.XXXXXX)"
trap 'rm -rf -- "${plugin_download_dir}"' EXIT
java -jar "${plugin_manager_jar}" \
  --war /usr/share/java/jenkins.war \
  --plugin-download-directory "${plugin_download_dir}" \
  --plugin-file "${plugin_manifest}" \
  --latest false

jenkins_plugin_dir="/var/lib/jenkins/plugins"
install -d -o jenkins -g jenkins -m 0755 "${jenkins_plugin_dir}"
cp --archive "${plugin_download_dir}/." "${jenkins_plugin_dir}/"
chown --recursive jenkins:jenkins "${jenkins_plugin_dir}"
apt-mark hold jenkins

log "Configuring Jenkins Configuration as Code."
metadata_token="$(curl --fail --silent --show-error \
  --request PUT \
  --header "X-aws-ec2-metadata-token-ttl-seconds: 21600" \
  http://169.254.169.254/latest/api/token)"
jenkins_public_dns="$(curl --fail --silent --show-error \
  --header "X-aws-ec2-metadata-token: ${metadata_token}" \
  http://169.254.169.254/latest/meta-data/public-hostname)"
unset metadata_token
[[ -n "${jenkins_public_dns}" ]] || fail "Could not determine the Jenkins public DNS name."
jenkins_url="http://${jenkins_public_dns}:8080/"
install -o jenkins -g jenkins -m 0600 \
  "${casc_source}" /var/lib/jenkins/jenkins.yaml
install -d -m 0755 /etc/systemd/system/jenkins.service.d
cat > /etc/systemd/system/jenkins.service.d/override.conf <<SYSTEMD
[Service]
Environment="JAVA_OPTS=-Djenkins.install.runSetupWizard=false"
Environment="CASC_JENKINS_CONFIG=/var/lib/jenkins/jenkins.yaml"
Environment="JENKINS_URL=${jenkins_url}"
SYSTEMD
systemctl daemon-reload

log "Starting Jenkins with the pinned plugin set."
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
