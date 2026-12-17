#!/usr/bin/env bash
set -Eeuo pipefail

log() {
  printf '[sonarqube-setup] %s\n' "$*"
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

# SonarQube can start with 4 GiB; 8 GiB is recommended for production use.
# Warn on smaller hosts, but continue so the chosen instance can be tested.
memory_kib="$(awk '/^MemTotal:/ { print $2 }' /proc/meminfo)"
if (( memory_kib < 8 * 1024 * 1024 )); then
  log "WARNING: Detected $((memory_kib / 1024)) MiB RAM. Continuing with SonarQube setup; startup or analysis may be memory-constrained."
fi

export DEBIAN_FRONTEND=noninteractive

log "Installing Docker Engine and the Compose plugin for SonarQube."
apt-get update
apt-get install --yes awscli ca-certificates curl jq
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

apt-get update
apt-get install --yes docker-ce docker-ce-cli containerd.io \
  docker-buildx-plugin docker-compose-plugin
systemctl enable --now docker

if ! docker info >/dev/null 2>&1; then
  fail "Docker Engine did not become ready."
fi

# SonarQube embeds Elasticsearch, which requires these Linux host settings.
log "Applying SonarQube host settings for Elasticsearch."
cat > /etc/sysctl.d/99-sonarqube.conf <<'SYSCTL'
vm.max_map_count=524288
fs.file-max=131072
SYSCTL
sysctl --system

df -h /

install -d -m 0755 /opt/sonarqube

# Pin the Community Build image version and keep data in named Docker volumes.
cat > /opt/sonarqube/compose.yaml <<'COMPOSE'
name: sonarqube

services:
  sonarqube:
    image: sonarqube:26.12.0.136340-community
    container_name: sonarqube
    restart: unless-stopped
    ports:
      - "9000:9000"
    ulimits:
      nofile:
        soft: 131072
        hard: 131072
      nproc:
        soft: 8192
        hard: 8192
    volumes:
      - sonarqube_data:/opt/sonarqube/data
      - sonarqube_extensions:/opt/sonarqube/extensions
      - sonarqube_logs:/opt/sonarqube/logs

volumes:
  sonarqube_data:
  sonarqube_extensions:
  sonarqube_logs:
COMPOSE

log "Validating and starting the SonarQube container."
docker compose --file /opt/sonarqube/compose.yaml config >/dev/null
docker compose --file /opt/sonarqube/compose.yaml pull
docker compose --file /opt/sonarqube/compose.yaml up --detach

log "Waiting for SonarQube to report healthy."
for attempt in $(seq 1 180); do
  if curl --fail --silent --show-error --max-time 3 \
    http://127.0.0.1:9000/api/system/status 2>/dev/null \
    | grep --quiet '"status"[[:space:]]*:[[:space:]]*"UP"'; then
    log "SonarQube is healthy on port 9000."
    break
  fi
  sleep 5
done

if ! curl --fail --silent --show-error --max-time 3 \
  http://127.0.0.1:9000/api/system/status 2>/dev/null \
  | grep --quiet '"status"[[:space:]]*:[[:space:]]*"UP"'; then
  docker compose --file /opt/sonarqube/compose.yaml logs --tail 80 || true
  fail "SonarQube did not report healthy within 15 minutes."
fi

log "Provisioning SonarQube administrator password, project, and Jenkins token."
/usr/local/sbin/provision-sonarqube-instance.sh
