#!/usr/bin/env bash
# Export a verified, portable Discourse backup (.tar.gz + SHA256SUMS + handoff manifest)
# for host migration or cross-account owner exit (docs/owner-handoff.md).
#
# Never stores secrets inside Git. Output folder is created with mode 700.
#
# Usage (from WSL 2 Ubuntu or Linux):
#   # Trigger a fresh backup and export to ~/biddestone-handoff-YYYYMMDD:
#   bash ~/biddestone-woods/portal/scripts/export-handoff-backup.sh
#
#   # Export the latest existing backup without running a new dump (faster):
#   SKIP_BACKUP=1 bash ~/biddestone-woods/portal/scripts/export-handoff-backup.sh
#
#   # Export directly to a custom directory (e.g., mounted USB drive):
#   bash ~/biddestone-woods/portal/scripts/export-handoff-backup.sh /mnt/e/biddestone-handoff

set -euo pipefail

CONTAINER_NAME="${DISCOURSE_CONTAINER:-app}"
OUT_DIR="${1:-$HOME/biddestone-handoff-$(date -u '+%Y%m%d')}"
TMP_CONTAINER_DIR="/tmp/biddestone-handoff-export"

if ! docker inspect -f '{{.State.Running}}' "$CONTAINER_NAME" 2>/dev/null | grep -qx "true"; then
  echo "ERROR: Discourse container '$CONTAINER_NAME' is not running." >&2
  exit 1
fi

cleanup() {
  docker exec "$CONTAINER_NAME" rm -rf "$TMP_CONTAINER_DIR" >/dev/null 2>&1 || true
}
trap cleanup EXIT

mkdir -p "$OUT_DIR"
chmod 700 "$OUT_DIR"

echo "=== Biddestone Woods Portable Handoff Backup Export ==="
echo "Output directory: $OUT_DIR (mode 700)"

if [[ "${SKIP_BACKUP:-0}" != "1" ]]; then
  echo "[1/4] Triggering fresh Discourse backup (PostgreSQL + uploads + themes)..."
  docker exec "$CONTAINER_NAME" discourse backup
else
  echo "[1/4] SKIP_BACKUP=1 set — exporting latest existing backup from R2/store..."
fi

echo "[2/4] Downloading latest backup archive inside container '$CONTAINER_NAME'..."
docker exec "$CONTAINER_NAME" sh -c "rm -rf '$TMP_CONTAINER_DIR' && mkdir -p '$TMP_CONTAINER_DIR' && chown discourse:discourse '$TMP_CONTAINER_DIR' && chmod 700 '$TMP_CONTAINER_DIR'"

BACKUP_FILENAME="$(docker exec -i "$CONTAINER_NAME" rails runner - <<'RUBY'
store = BackupRestore::BackupStore.create
latest = store.latest_file
abort "ERROR: No backup archive found in Discourse BackupStore." unless latest

dest = File.join("/tmp/biddestone-handoff-export", latest.filename)
if store.remote?
  store.download_file(latest.filename, dest)
else
  require "fileutils"
  FileUtils.cp(latest.source, dest)
end

abort "ERROR: Downloaded archive missing at #{dest}" unless File.exist?(dest)
puts latest.filename
RUBY
)"
BACKUP_FILENAME="$(echo "$BACKUP_FILENAME" | tail -n 1 | tr -d '\r')"

if [[ -z "$BACKUP_FILENAME" ]]; then
  echo "ERROR: Could not determine exported backup filename." >&2
  exit 1
fi

echo "[3/4] Copying '$BACKUP_FILENAME' to $OUT_DIR and verifying integrity..."
docker cp "$CONTAINER_NAME:$TMP_CONTAINER_DIR/$BACKUP_FILENAME" "$OUT_DIR/$BACKUP_FILENAME"
chmod 600 "$OUT_DIR/$BACKUP_FILENAME"

# Verify tar.gz archive integrity without extracting
tar -tzf "$OUT_DIR/$BACKUP_FILENAME" >/dev/null
(
  cd "$OUT_DIR"
  sha256sum "$BACKUP_FILENAME" > SHA256SUMS
)
SIZE_HUMAN="$(du -h "$OUT_DIR/$BACKUP_FILENAME" | awk '{print $1}')"
SHA_VALUE="$(awk '{print $1}' "$OUT_DIR/SHA256SUMS")"

echo "[4/4] Writing HANDOFF-MANIFEST.txt..."
cat > "$OUT_DIR/HANDOFF-MANIFEST.txt" <<EOF
Biddestone Woods Resident Portal — Portable Handoff Backup
==========================================================
Exported (UTC): $(date -u '+%Y-%m-%d %H:%M:%SZ')
Archive file:   ${BACKUP_FILENAME}
Archive size:   ${SIZE_HUMAN}
SHA-256:        ${SHA_VALUE}
Tar integrity:  VERIFIED (tar -tzf passed)

INCLUDED IN THIS ARCHIVE:
- Full PostgreSQL database (all resident accounts, groups, categories, topics, polls, site settings)
- All uploaded photos, PDFs, SVG brand logos, and custom Biddestone Woods theme

NOT INCLUDED IN THIS ARCHIVE (retrieve from shared HOA Password Manager Vault):
- portal/.env (Cloudflare Tunnel token, Brevo SMTP credentials, R2 keys, ADMIN_EMAILS)
- infra/cloudflare/terraform.tfvars, backend.hcl, and TF_VAR_state_passphrase
- Domain registrar, Cloudflare, GitHub, and Brevo logins

CLI RESTORE ON REPLACEMENT HOST (see docs/backup-restore.md & docs/owner-handoff.md):
1. Verify checksum:
     sha256sum -c SHA256SUMS
2. Copy archive into the new Discourse container backup folder:
     sudo mkdir -p /var/discourse/shared/standalone/backups/default
     sudo cp "${BACKUP_FILENAME}" /var/discourse/shared/standalone/backups/default/
3. Enable restore & run CLI restore:
     docker exec app discourse enable_restore
     docker exec app discourse restore "${BACKUP_FILENAME}"
4. Disable restore in Admin -> Settings -> Backups (allow_restore = false).

SECURITY: Do NOT commit this folder or archive to Git. Store on encrypted media only.
EOF
chmod 600 "$OUT_DIR/HANDOFF-MANIFEST.txt" "$OUT_DIR/SHA256SUMS"

echo ""
echo "=== Export Complete ==="
echo "Archive:  $OUT_DIR/$BACKUP_FILENAME ($SIZE_HUMAN)"
echo "SHA-256:  $SHA_VALUE"
echo "Manifest: $OUT_DIR/HANDOFF-MANIFEST.txt"
