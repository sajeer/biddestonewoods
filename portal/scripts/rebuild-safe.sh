#!/usr/bin/env bash
# Guarded quarterly/security Discourse rebuild for zz-desktop (WSL 2 Ubuntu + Docker Desktop).
# Enforces all shared-host safety rules:
# - Checks >= 10 GB free disk on /var/discourse
# - Runs an on-demand R2 backup before rebuilding (unless SKIP_BACKUP=1)
# - Captures before/after docker ps -a and docker network ls baselines
# - Renders /var/discourse/containers/app.yml cleanly via portal/render-app-yml.sh
# - NEVER runs ./launcher cleanup or any docker prune command
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PORTAL_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
MIN_FREE_GB="${MIN_FREE_GB:-10}"

echo "=== Biddestone Woods Safe Discourse Rebuild ($(date -u '+%Y-%m-%d %H:%M:%SZ')) ==="

# 1. Disk space check
avail_kb="$(df -Pk /var/discourse | awk 'NR==2 {print $4}')"
avail_gb="$((avail_kb / 1024 / 1024))"
if (( avail_gb < MIN_FREE_GB )); then
  echo "ERROR: Only ${avail_gb} GB free on /var/discourse (need >= ${MIN_FREE_GB} GB). Aborting." >&2
  exit 1
fi
echo "[OK] Free disk space on /var/discourse: ${avail_gb} GB"

# 2. Pre-rebuild R2 backup
if [[ "${SKIP_BACKUP:-0}" != "1" ]]; then
  echo "--- Step 1/5: Triggering pre-upgrade R2 backup ---"
  bash "${SCRIPT_DIR}/backup-now.sh"
else
  echo "[WARN] SKIP_BACKUP=1 set — skipping pre-upgrade backup"
fi

# 3. Capture before baseline (shared homelab protection)
BEFORE_PS="$(mktemp)"
BEFORE_NET="$(mktemp)"
AFTER_PS="$(mktemp)"
AFTER_NET="$(mktemp)"
trap 'rm -f "${BEFORE_PS}" "${BEFORE_NET}" "${AFTER_PS}" "${AFTER_NET}"' EXIT

docker ps -a --format '{{.Names}}' | awk '$0 != "app"' | sort > "${BEFORE_PS}"
docker network ls --format '{{.Name}}' | sort > "${BEFORE_NET}"

# 4. Re-render app.yml cleanly (CRLF-safe, mode 600)
echo "--- Step 2/5: Rendering /var/discourse/containers/app.yml ---"
bash "${PORTAL_DIR}/render-app-yml.sh"

# 5. Pull discourse_docker and rebuild app
echo "--- Step 3/5: Updating /var/discourse and rebuilding app ---"
cd /var/discourse
sudo git pull
sudo ./launcher rebuild app --skip-prereqs

# 6. Post-rebuild verification against baseline
echo "--- Step 4/5: Comparing shared-host baseline ---"
docker ps -a --format '{{.Names}}' | awk '$0 != "app"' | sort > "${AFTER_PS}"
docker network ls --format '{{.Name}}' | sort > "${AFTER_NET}"

if diff -u "${BEFORE_PS}" "${AFTER_PS}"; then
  echo "[OK] Unrelated homelab containers unchanged"
else
  echo "[WARN] Container list changed — inspect diff above!" >&2
fi

if diff -u "${BEFORE_NET}" "${AFTER_NET}"; then
  echo "[OK] Docker networks unchanged"
else
  echo "[WARN] Docker network list changed — inspect diff above!" >&2
fi

echo "--- Step 5/5: Running read-only health check ---"
bash "${SCRIPT_DIR}/health-check.sh"
