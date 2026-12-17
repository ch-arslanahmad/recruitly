#!/usr/bin/env bash
set -Eeuo pipefail
umask 077

region="us-east-1"
sonar_url="http://127.0.0.1:9000"
admin_secret="sonarqube-admin-password"
analysis_secret="sonar-token"
project_key="recruitly"
project_name="Recruitly"
token_name="jenkins-recruitly-analysis"
temp_dir="$(mktemp -d)"
admin_password=""
analysis_token=""

log() {
  printf '[provision-sonarqube-instance] %s\n' "$*"
}

fail() {
  log "ERROR: $*"
  exit 1
}

cleanup() {
  unset admin_password analysis_token
  rm -rf -- "${temp_dir}"
}
trap cleanup EXIT

for command_name in aws curl jq; do
  command -v "${command_name}" >/dev/null 2>&1 \
    || fail "Required command not found: ${command_name}"
done

admin_password="$(aws secretsmanager get-secret-value \
  --region "${region}" \
  --secret-id "${admin_secret}" \
  --query SecretString \
  --output text)" || fail "Could not retrieve the generated SonarQube admin password."
[[ -n "${admin_password}" && "${admin_password}" != "None" ]] \
  || fail "The SonarQube admin password secret is empty."

# Test the generated password against an endpoint that requires system
# administration; the public system-status endpoint is not an auth check.
auth_config="${temp_dir}/auth.conf"
printf 'user = "admin:%s"\n' "${admin_password}" >"${auth_config}"
chmod 0600 "${auth_config}"

if ! curl --fail --silent --show-error --max-time 15 \
  --config "${auth_config}" \
  "${sonar_url}/api/settings/values?keys=sonar.core.serverBaseURL" \
  >/dev/null 2>&1; then
  # Fresh Community Build instances start with admin/admin and require a
  # password change. Only the generated password is retained in Secrets Manager.
  printf 'user = "admin:admin"\n' >"${temp_dir}/initial-auth.conf"
  chmod 0600 "${temp_dir}/initial-auth.conf"
  printf '%s' "${admin_password}" >"${temp_dir}/new-admin-password"
  chmod 0600 "${temp_dir}/new-admin-password"
  curl --fail --silent --show-error --max-time 30 \
    --config "${temp_dir}/initial-auth.conf" \
    --request POST "${sonar_url}/api/users/change_password" \
    --data-urlencode "login=admin" \
    --data-urlencode "previousPassword=admin" \
    --data-urlencode "password@${temp_dir}/new-admin-password" \
    >/dev/null || fail "Could not set the generated SonarQube admin password."
fi

sonar_request() {
  local method="$1"
  local endpoint="$2"
  shift 2
  curl --fail --silent --show-error --connect-timeout 10 --max-time 30 \
    --config "${auth_config}" \
    --request "${method}" "$@" "${sonar_url}${endpoint}"
}

project_search="$(sonar_request GET \
  "/api/projects/search?projects=${project_key}")" \
  || fail "Could not query SonarQube projects."
if [[ "$(jq -r '[.components[]? | select(.key == "recruitly")] | length' \
  <<<"${project_search}")" == "0" ]]; then
  sonar_request POST "/api/projects/create" \
    --data-urlencode "project=${project_key}" \
    --data-urlencode "name=${project_name}" >/dev/null \
    || fail "Could not create the Recruitly SonarQube project."
  log "Created SonarQube project '${project_key}'."
fi

generated="$(sonar_request POST "/api/user_tokens/generate" \
  --data-urlencode "name=${token_name}" \
  --data-urlencode "type=PROJECT_ANALYSIS_TOKEN" \
  --data-urlencode "projectKey=${project_key}")" \
  || fail "Could not generate the project analysis token."
analysis_token="$(jq -er '.token | select(type == "string" and length > 0)' \
  <<<"${generated}")" || fail "SonarQube response did not contain a token."
unset generated

printf '%s' "${analysis_token}" >"${temp_dir}/analysis-token"
aws secretsmanager put-secret-value \
  --region "${region}" \
  --secret-id "${analysis_secret}" \
  --secret-string "file://${temp_dir}/analysis-token" >/dev/null \
  || fail "Could not store the generated analysis token."
stored_value="$(aws secretsmanager get-secret-value \
  --region "${region}" \
  --secret-id "${analysis_secret}" \
  --query SecretString \
  --output text)" || fail "Token stored, but read-back verification failed."
[[ "${stored_value}" == "${analysis_token}" ]] \
  || fail "Secrets Manager read-back did not match the generated token."
unset stored_value

log "SonarQube is ready; Jenkins analysis token stored and verified."
