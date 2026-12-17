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
if [[ "$1 $2" == "secretsmanager put-secret-value" ]]; then
  for arg in "$@"; do
    if [[ "${arg}" == file://* ]]; then
      cat "${arg#file://}" >"${MOCK_SECRET}"
    fi
  done
elif [[ "$1 $2" == "secretsmanager get-secret-value" ]]; then
  cat "${MOCK_SECRET}"
else
  exit 1
fi
MOCK

chmod +x "${temp_dir}/curl" "${temp_dir}/aws"
export PATH="${temp_dir}:${PATH}"
export MOCK_LOG="${temp_dir}/calls"
export MOCK_SECRET="${temp_dir}/stored-secret"

printf '%s\n' \
  "http://sonarqube.test:9000" \
  "mock-bootstrap-token" \
  "y" | "${script_dir}/provision-sonarqube-token.sh" >/dev/null

[[ "$(<"${MOCK_SECRET}")" == "mock-analysis-token" ]]
grep -q -- '/api/projects/create' "${MOCK_LOG}"
grep -q -- 'type=PROJECT_ANALYSIS_TOKEN' "${MOCK_LOG}"
grep -q -- 'projectKey=recruitly' "${MOCK_LOG}"
grep -q -- 'put-secret-value' "${MOCK_LOG}"
grep -q -- 'get-secret-value' "${MOCK_LOG}"
if grep -q -- 'mock-bootstrap-token' "${MOCK_LOG}"; then
  echo "Bootstrap token leaked into command arguments." >&2
  exit 1
fi

echo "SonarQube token provisioning mock test passed."
