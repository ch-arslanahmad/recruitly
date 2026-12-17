#!/usr/bin/env bash
set -Eeuo pipefail
umask 077

region="${AWS_REGION:-us-east-1}"
project_key="recruitly"
project_name="Recruitly"
token_name="jenkins-recruitly-analysis"
temp_dir=""

log() {
  printf '[provision-sonarqube-token] %s\n' "$*"
}

fail() {
  log "ERROR: $*"
  exit 1
}

cleanup() {
  unset bootstrap_token analysis_token
  if [[ -n "${temp_dir}" ]]; then
    rm -rf -- "${temp_dir}"
  fi
}
trap cleanup EXIT

for command_name in aws curl jq; do
  command -v "${command_name}" >/dev/null 2>&1 \
    || fail "Required command not found: ${command_name}"
done

read -r -p "SonarQube base URL (for example http://host:9000): " sonar_url
sonar_url="${sonar_url%/}"
[[ "${sonar_url}" =~ ^https?://[^/[:space:]]+(:[0-9]+)?$ ]] \
  || fail "Enter an HTTP(S) origin URL without a path."

read -r -s -p "Authorized SonarQube admin token (not stored): " bootstrap_token
printf '\n'
[[ -n "${bootstrap_token}" ]] || fail "The admin token cannot be empty."

read -r -p "Replace AWS Secrets Manager 'sonar-token' after provisioning? [y/N] " answer
[[ "${answer}" == "y" || "${answer}" == "Y" ]] \
  || fail "No token was created or stored."

# Keep the bootstrap credential out of curl's argument list and never persist it.
sonar_request() {
  local method="$1"
  local endpoint="$2"
  shift 2
  curl --fail --silent --show-error \
    --connect-timeout 10 --max-time 30 \
    --request "${method}" \
    --config <(printf 'header = "Authorization: Bearer %s"\n' "${bootstrap_token}") \
    "$@" "${sonar_url}${endpoint}"
}

if ! project_search="$(sonar_request GET "/api/projects/search?projects=${project_key}")"; then
  fail "Could not query SonarQube projects; check URL, token, and permissions."
fi

if [[ "$(jq -r '[.components[]? | select(.key == "recruitly")] | length' <<<"${project_search}")" == "0" ]]; then
  if ! sonar_request POST "/api/projects/create" \
    --data-urlencode "project=${project_key}" \
    --data-urlencode "name=${project_name}" >/dev/null; then
    fail "Could not create project 'recruitly'; check administrator permissions."
  fi
  log "Created SonarQube project '${project_key}'."
else
  log "SonarQube project '${project_key}' already exists."
fi

if ! generated="$(sonar_request POST "/api/user_tokens/generate" \
  --data-urlencode "name=${token_name}" \
  --data-urlencode "type=PROJECT_ANALYSIS_TOKEN" \
  --data-urlencode "projectKey=${project_key}")"; then
  fail "Could not create project analysis token; check administrator permissions and token policy."
fi
analysis_token="$(jq -er '.token | select(type == "string" and length > 0)' <<<"${generated}")" \
  || fail "SonarQube response did not contain a token."
unset generated bootstrap_token

temp_dir="$(mktemp -d)"
printf '%s' "${analysis_token}" >"${temp_dir}/secret"
aws secretsmanager put-secret-value \
  --region "${region}" \
  --secret-id sonar-token \
  --secret-string "file://${temp_dir}/secret" >/dev/null \
  || fail "Could not store the analysis token in Secrets Manager."

stored_value="$(aws secretsmanager get-secret-value \
  --region "${region}" \
  --secret-id sonar-token \
  --query SecretString \
  --output text)" || fail "Token was stored, but read-back verification failed."
[[ "${stored_value}" == "${analysis_token}" ]] \
  || fail "Secrets Manager read-back did not match the generated token."
unset stored_value
log "Project analysis token stored and verified in Secrets Manager secret 'sonar-token'."
