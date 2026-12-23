#!/usr/bin/env bash
# Safely render portal/app.yml.template into /var/discourse/containers/app.yml (mode 600).
# - Strips Windows CRLF (\r) line endings from portal/.env and app.yml.template
# - Validates required environment variables are set and non-placeholder
# - Uses an explicit envsubst variable allowlist (preserves any Discourse $home vars)
# - Refuses to write if any ${...} placeholder remains unexpanded
#
# Usage (from WSL 2 Ubuntu or Linux):
#   bash portal/render-app-yml.sh                           # writes /var/discourse/containers/app.yml (uses sudo)
#   bash portal/render-app-yml.sh /tmp/app.yml.dryrun       # writes to a custom test path without sudo

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ENV_FILE="${ENV_FILE:-${SCRIPT_DIR}/.env}"
TEMPLATE_FILE="${SCRIPT_DIR}/app.yml.template"
OUTPUT_PATH="${1:-/var/discourse/containers/app.yml}"

if ! command -v envsubst >/dev/null 2>&1; then
  echo "ERROR: envsubst is required. Install with: sudo apt install -y gettext-base" >&2
  exit 1
fi

if [[ ! -f "${ENV_FILE}" ]]; then
  echo "ERROR: Environment file not found: ${ENV_FILE}" >&2
  echo "Copy portal/.env.example to portal/.env and populate your real credentials first." >&2
  exit 1
fi

if [[ ! -f "${TEMPLATE_FILE}" ]]; then
  echo "ERROR: Template file not found: ${TEMPLATE_FILE}" >&2
  exit 1
fi

# Source portal/.env while stripping any Windows CRLF (\r) characters
set -a
# shellcheck disable=SC1090
source <(tr -d '\r' < "${ENV_FILE}")
set +a

REQUIRED_VARS=(
  ADMIN_EMAILS
  SMTP_USER
  SMTP_PASSWORD
  R2_BUCKET
  CF_ACCOUNT_ID
  R2_ACCESS_KEY_ID
  R2_SECRET_ACCESS_KEY
  TUNNEL_NETWORK
)

for var_name in "${REQUIRED_VARS[@]}"; do
  val="${!var_name:-}"
  if [[ -z "${val}" ]]; then
    echo "ERROR: Required variable ${var_name} is empty in ${ENV_FILE}" >&2
    exit 1
  fi
  if [[ "${val}" == replace-with-* ]]; then
    echo "ERROR: Required variable ${var_name} still contains a placeholder value in ${ENV_FILE}" >&2
    exit 1
  fi
done

ALLOWLIST='${ADMIN_EMAILS} ${SMTP_USER} ${SMTP_PASSWORD} ${R2_BUCKET} ${CF_ACCOUNT_ID} ${R2_ACCESS_KEY_ID} ${R2_SECRET_ACCESS_KEY} ${TUNNEL_NETWORK}'

TMP_OUT="$(mktemp)"
trap 'rm -f "${TMP_OUT}"' EXIT

tr -d '\r' < "${TEMPLATE_FILE}" | envsubst "${ALLOWLIST}" > "${TMP_OUT}"

if grep -qE '\$\{[A-Z0-9_]+\}' "${TMP_OUT}"; then
  echo "ERROR: Unexpanded placeholder(s) remain in rendered output:" >&2
  grep -nE '\$\{[A-Z0-9_]+\}' "${TMP_OUT}" >&2
  exit 1
fi

if [[ "${OUTPUT_PATH}" == /var/discourse/* ]]; then
  sudo install -m 600 "${TMP_OUT}" "${OUTPUT_PATH}"
else
  install -m 600 "${TMP_OUT}" "${OUTPUT_PATH}"
fi

echo "Rendered ${OUTPUT_PATH} cleanly (mode 600, LF line endings, zero unexpanded placeholders)."
