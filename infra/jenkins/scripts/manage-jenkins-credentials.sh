#!/usr/bin/env bash
set -Eeuo pipefail
umask 077

region="${AWS_REGION:-us-east-1}"
temp_dir=""

log() {
  printf '[manage-jenkins-credentials] %s\n' "$*"
}

fail() {
  log "ERROR: $*"
  exit 1
}

usage() {
  cat <<'USAGE'
Usage:
  manage-jenkins-credentials.sh store-github-token
  manage-jenkins-credentials.sh store-sonar-token
  manage-jenkins-credentials.sh setup-deploy-key <docker-host-ip-or-dns> <operator-ssh-key>

AWS CLI credentials for the target account and region are required.
USAGE
}

confirm_replace() {
  local secret_name="$1"
  local answer
  read -r -p "Replace the current Secrets Manager value for '${secret_name}'? [y/N] " answer
  [[ "${answer}" == "y" || "${answer}" == "Y" ]] \
    || fail "No value was changed."
}

write_secret_file() {
  local secret_name="$1"
  local value_file="$2"

  aws secretsmanager put-secret-value \
    --region "${region}" \
    --secret-id "${secret_name}" \
    --secret-string "file://${value_file}" \
    >/dev/null
  log "Updated secret '${secret_name}'."
}

store_token() {
  local secret_name="$1"
  local prompt="$2"
  local token

  confirm_replace "${secret_name}"
  read -r -s -p "${prompt}: " token
  printf '\n'
  [[ -n "${token}" ]] || fail "The token cannot be empty."

  temp_dir="$(mktemp --directory)"
  trap 'rm -rf -- "${temp_dir}"' EXIT
  printf '%s' "${token}" > "${temp_dir}/secret"
  unset token
  write_secret_file "${secret_name}" "${temp_dir}/secret"
}

setup_deploy_key() {
  local host="$1"
  local operator_key="$2"
  local public_key
  local quoted_public_key

  [[ -r "${operator_key}" ]] || fail "Cannot read operator SSH key: ${operator_key}"
  confirm_replace "docker-host-ssh"

  temp_dir="$(mktemp --directory)"
  trap 'rm -rf -- "${temp_dir}"' EXIT
  ssh-keygen -q -t ed25519 -N "" -C "jenkins-deploy" \
    -f "${temp_dir}/docker-host-ssh"
  write_secret_file "docker-host-ssh" "${temp_dir}/docker-host-ssh"

  public_key="$(<"${temp_dir}/docker-host-ssh.pub")"
  printf -v quoted_public_key '%q' "${public_key}"
  log "Installing the public key for jenkins-deploy on ${host}."
  ssh \
    -o BatchMode=yes \
    -o IdentitiesOnly=yes \
    -i "${operator_key}" \
    "ubuntu@${host}" \
    "sudo bash -s -- ${quoted_public_key}" <<'REMOTE'
set -Eeuo pipefail
public_key="$1"

if ! id --user jenkins-deploy >/dev/null 2>&1; then
  useradd --create-home --shell /bin/bash jenkins-deploy
fi
usermod --append --groups docker jenkins-deploy
install -d -o jenkins-deploy -g jenkins-deploy -m 0700 \
  /home/jenkins-deploy/.ssh
touch /home/jenkins-deploy/.ssh/authorized_keys
if ! grep --fixed-strings --line-regexp --quiet "${public_key}" \
  /home/jenkins-deploy/.ssh/authorized_keys; then
  printf '%s\n' "${public_key}" \
    >> /home/jenkins-deploy/.ssh/authorized_keys
fi
chown jenkins-deploy:jenkins-deploy \
  /home/jenkins-deploy/.ssh/authorized_keys
chmod 0600 /home/jenkins-deploy/.ssh/authorized_keys
REMOTE

  log "Deployment key is stored and its public key is installed."
  log "The jenkins-deploy account is in the docker group, which grants Docker-level root access."
}

if (( $# == 0 )); then
  usage
  exit 2
fi

case "$1" in
  store-github-token)
    (( $# == 1 )) || { usage; exit 2; }
    store_token "github-token" "Paste the GitHub token"
    ;;
  store-sonar-token)
    (( $# == 1 )) || { usage; exit 2; }
    store_token "sonar-token" "Paste the SonarQube token"
    ;;
  setup-deploy-key)
    (( $# == 3 )) || { usage; exit 2; }
    setup_deploy_key "$2" "$3"
    ;;
  *)
    usage
    exit 2
    ;;
esac
