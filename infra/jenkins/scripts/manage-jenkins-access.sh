#!/usr/bin/env bash
set -Eeuo pipefail
umask 077

region="${AWS_REGION:-us-east-1}"
script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
temp_dir=""

log() {
  printf '[manage-jenkins-access] %s\n' "$*"
}

fail() {
  log "ERROR: $*"
  exit 1
}

usage() {
  cat <<'USAGE'
Usage:
  manage-jenkins-access.sh validate-github-token
  manage-jenkins-access.sh store-github-token
  manage-jenkins-access.sh setup-deploy-key <docker-host-ip-or-dns> <operator-ssh-key>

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

validate_github_token() {
  local token="$1"

  printf '%s' "${token}" |
    bash "${script_dir}/validate-github-token.sh"
}

prompt_and_validate_github_token() {
  local token
  read -r -s -p "Paste the GitHub token: " token
  printf '\n'
  [[ -n "${token}" ]] || fail "The token cannot be empty."

  if ! validate_github_token "${token}"; then
    unset token
    fail "GitHub rejected the token or it cannot read the repository and list its webhooks."
  fi
  unset token
  log "GitHub token validation passed for ch-arslanahmad/recruitly."
}

store_github_token() {
  local secret_name="github-token"
  local token
  local token_region="us-east-1"

  read -r -s -p "Paste the GitHub token: " token
  printf '\n'
  [[ -n "${token}" ]] || fail "The token cannot be empty."

  if ! validate_github_token "${token}"; then
    unset token
    fail "GitHub rejected the token or it cannot access ch-arslanahmad/recruitly. No value was changed."
  fi

  temp_dir="$(mktemp --directory)"
  trap 'rm -rf -- "${temp_dir}"' EXIT
  printf '%s' "${token}" > "${temp_dir}/secret"
  unset token

  if aws secretsmanager describe-secret \
    --region "${token_region}" \
    --secret-id "${secret_name}" \
    >/dev/null 2>&1; then
    confirm_replace "${secret_name}"
    aws secretsmanager put-secret-value \
      --region "${token_region}" \
      --secret-id "${secret_name}" \
      --secret-string "file://${temp_dir}/secret" \
      >/dev/null || fail "Could not update '${secret_name}'."
    aws secretsmanager tag-resource \
      --region "${token_region}" \
      --secret-id "${secret_name}" \
      --tags Key=jenkins:credentials:type,Value=string \
      >/dev/null || fail "Token was stored, but the Jenkins credential tag could not be applied."
  else
    aws secretsmanager create-secret \
      --region "${token_region}" \
      --name "${secret_name}" \
      --description "GitHub token used by Jenkins" \
      --secret-string "file://${temp_dir}/secret" \
      --tags Key=jenkins:credentials:type,Value=string \
      >/dev/null || fail "Could not create '${secret_name}'. Check AWS credentials and permissions."
  fi

  local stored_value candidate_hash stored_hash
  stored_value="$(aws secretsmanager get-secret-value \
    --region "${token_region}" \
    --secret-id "${secret_name}" \
    --query SecretString \
    --output text)" || fail "Token was written, but read-back verification failed."
  candidate_hash="$(sha256sum "${temp_dir}/secret" | cut -d ' ' -f 1)"
  stored_hash="$(printf '%s' "${stored_value}" | sha256sum | cut -d ' ' -f 1)"
  unset stored_value
  [[ "${candidate_hash}" == "${stored_hash}" ]] \
    || fail "The stored value did not match the validated token. Check AWSPREVIOUS and restore promptly if needed."
  log "stored and verified."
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
  validate-github-token)
    (( $# == 1 )) || { usage; exit 2; }
    prompt_and_validate_github_token
    ;;
  store-github-token)
    (( $# == 1 )) || { usage; exit 2; }
    store_github_token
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
