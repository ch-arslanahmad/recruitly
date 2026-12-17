#!/usr/bin/env bash
set -Eeuo pipefail

token=""
IFS= read -r token || [[ -n "${token}" ]]

lower_token="${token,,}"
if [[ -z "${token}" ]] ||
  [[ "${token}" =~ [[:space:]] ]] ||
  [[ "${lower_token}" =~ (placeholder|dummy|changeme|replace[-_[:space:]]?me|your[-_[:space:]]?(github[-_[:space:]]?)?token|token[-_[:space:]]?here) ]]; then
  exit 1
fi

status="$(
  printf 'Authorization: Bearer %s\nAccept: application/vnd.github+json\n' "${token}" |
    curl \
      --silent \
      --show-error \
      --connect-timeout 10 \
      --max-time 30 \
      --header @- \
      --output /dev/null \
      --write-out '%{http_code}' \
      "https://api.github.com/repos/ch-arslanahmad/recruitly"
)" || exit 1

[[ "${status}" == "200" ]]
