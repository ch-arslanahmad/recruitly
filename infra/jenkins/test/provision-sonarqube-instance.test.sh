#!/usr/bin/env bash
set -Eeuo pipefail

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../scripts" && pwd)"
temp_dir="$(mktemp -d)"
trap 'rm -rf -- "${temp_dir}"' EXIT

cat >"${temp_dir}/curl" <<'MOCK'
#!/usr/bin/env bash
set -Eeuo pipefail
printf '%s\n' "$*" >>"${MOCK_LOG}"
case "$*" in
  *"/api/settings/values?keys=sonar.core.serverBaseURL"*) exit 22 ;;
  *"/api/users/change_password"*) printf '{}' ;;
  *"/api/projects/search?projects=recruitly"*) printf '{"components":[]}' ;;
  *"/api/projects/create"*) printf '{"project":{"key":"recruitly"}}' ;;
  *"/api/user_tokens/generate"*) printf '{"token":"mock-analysis-token"}' ;;
  *) exit 1 ;;
esac
MOCK

cat >"${temp_dir}/aws" <<'MOCK'
#!/usr/bin/env bash
set -Eeuo pipefail
printf '%s\n' "$*" >>"${MOCK_LOG}"
if [[ "$1 $2" == "secretsmanager get-secret-value" ]]; then
  if [[ "$*" == *"sonarqube-admin-password"* ]]; then
    printf '%s' "mock-generated-admin-password"
  else
    cat "${MOCK_SECRET}"
  fi
elif [[ "$1 $2" == "secretsmanager put-secret-value" ]]; then
  for arg in "$@"; do
    if [[ "${arg}" == file://* ]]; then
      cat "${arg#file://}" >"${MOCK_SECRET}"
    fi
  done
else
  exit 1
fi
MOCK

chmod +x "${temp_dir}/curl" "${temp_dir}/aws"
export PATH="${temp_dir}:${PATH}"
export MOCK_LOG="${temp_dir}/calls"
export MOCK_SECRET="${temp_dir}/stored-secret"

"${script_dir}/provision-sonarqube-instance.sh" >/dev/null

[[ "$(<"${MOCK_SECRET}")" == "mock-analysis-token" ]]
grep -q -- '/api/users/change_password' "${MOCK_LOG}"
grep -q -- '/api/projects/create' "${MOCK_LOG}"
grep -q -- 'type=PROJECT_ANALYSIS_TOKEN' "${MOCK_LOG}"
grep -q -- 'projectKey=recruitly' "${MOCK_LOG}"
grep -q -- 'put-secret-value' "${MOCK_LOG}"
grep -q -- 'get-secret-value' "${MOCK_LOG}"
if grep -q -- 'mock-generated-admin-password\|mock-analysis-token' "${MOCK_LOG}"; then
  echo "A secret value leaked into command arguments." >&2
  exit 1
fi

echo "Automated SonarQube provisioning mock test passed."
