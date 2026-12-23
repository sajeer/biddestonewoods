#!/usr/bin/env bash
# Read-only health check for Biddestone Woods Discourse portal (community.biddestonewoods.us).
# Checks containers, zero host ports, biddestone_net, WSL disk space, HTTPS, Access OTP, and Sidekiq.
set -euo pipefail

PORTAL_URL="${PORTAL_URL:-https://community.biddestonewoods.us}"
DISCOURSE_CONTAINER="${DISCOURSE_CONTAINER:-app}"
TUNNEL_CONTAINER="${TUNNEL_CONTAINER:-biddestone_tunnel}"
TUNNEL_NETWORK="${TUNNEL_NETWORK:-biddestone_net}"
FAILS=0

pass() { printf '[PASS] %s\n' "$1"; }
warn() { printf '[WARN] %s\n' "$1"; }
fail() { printf '[FAIL] %s\n' "$1"; FAILS=$((FAILS + 1)); }

echo "=== Biddestone Woods Portal Health Check ($(date -u '+%Y-%m-%d %H:%M:%SZ')) ==="

# 1. Container status & zero host ports
CONTAINERS=("$DISCOURSE_CONTAINER")
if [[ -n "$TUNNEL_CONTAINER" ]]; then
  CONTAINERS+=("$TUNNEL_CONTAINER")
fi
for cname in "${CONTAINERS[@]}"; do
  if ! docker inspect "$cname" >/dev/null 2>&1; then
    fail "Container '$cname' does not exist"
    continue
  fi
  status="$(docker inspect "$cname" --format '{{.State.Status}}')"
  ports="$(docker inspect "$cname" --format '{{.HostConfig.PortBindings}}')"
  nets="$(docker inspect "$cname" --format '{{range $k, $v := .NetworkSettings.Networks}}{{$k}} {{end}}')"
  if [[ "$status" == "running" ]]; then
    pass "Container '$cname' is running (networks: ${nets})"
  else
    fail "Container '$cname' status is '$status'"
  fi
  if [[ "$ports" == "map[]" || -z "$ports" ]]; then
    pass "Container '$cname' binds zero public host ports"
  else
    fail "Container '$cname' exposes unexpected host ports: $ports"
  fi
  if [[ "$nets" == *"${TUNNEL_NETWORK}"* ]]; then
    pass "Container '$cname' is attached to ${TUNNEL_NETWORK}"
  else
    fail "Container '$cname' is NOT attached to ${TUNNEL_NETWORK} (found: $nets)"
  fi
done

# 2. Disk space inside WSL2 / Linux ext4
if [[ -d /var/discourse ]]; then
  avail_kb="$(df -Pk /var/discourse | awk 'NR==2 {print $4}')"
  avail_gb="$((avail_kb / 1024 / 1024))"
  if (( avail_gb >= 10 )); then
    pass "Free disk on /var/discourse: ${avail_gb} GB (>= 10 GB)"
  else
    warn "Low free disk on /var/discourse: ${avail_gb} GB (< 10 GB recommended before rebuilds)"
  fi
else
  warn "/var/discourse directory not found on this host"
fi

# 3. Live HTTPS reachability & Cloudflare Access OTP gate on /admin
if command -v curl >/dev/null 2>&1; then
  root_code="$(curl -sS -o /dev/null -w '%{http_code}' "${PORTAL_URL}/" || true)"
  root_code="${root_code:-000}"
  if [[ "$root_code" == "200" || "$root_code" == "302" ]]; then
    pass "${PORTAL_URL}/ returned HTTP ${root_code}"
  else
    fail "${PORTAL_URL}/ returned HTTP ${root_code}"
  fi

  admin_headers="$(curl -sSI "${PORTAL_URL}/admin" || true)"
  if echo "$admin_headers" | grep -qi 'cloudflareaccess\.com'; then
    pass "${PORTAL_URL}/admin redirects to Cloudflare Access One-Time PIN"
  else
    fail "${PORTAL_URL}/admin did NOT redirect to Cloudflare Access"
  fi
else
  warn "curl not installed; skipped external HTTPS checks"
fi

# 4. Internal Discourse & Sidekiq check (read-only)
if docker inspect "$DISCOURSE_CONTAINER" >/dev/null 2>&1 && [[ "$(docker inspect "$DISCOURSE_CONTAINER" --format '{{.State.Status}}')" == "running" ]]; then
  sidekiq_out="$(docker exec "$DISCOURSE_CONTAINER" rails runner 'require "sidekiq/api"; s = Sidekiq::Stats.new; puts "enqueued=#{s.enqueued} failed=#{s.failed} processes=#{s.processes_size} backups=#{BackupRestore::BackupStore.create.files.size}"' 2>/dev/null || echo 'ERROR')"
  if [[ "$sidekiq_out" != "ERROR" ]]; then
    pass "Discourse Rails/Sidekiq/R2 check: ${sidekiq_out}"
  else
    warn "Could not query Sidekiq/R2 stats via rails runner (Discourse may still be starting)"
  fi
fi

echo "=== Summary: ${FAILS} failure(s) ==="
exit "$FAILS"
