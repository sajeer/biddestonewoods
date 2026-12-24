---
name: discourse-ops
description: >-
  Manage, configure, back up, upgrade, and troubleshoot the self-hosted Biddestone Woods
  Discourse resident portal (community.biddestonewoods.us) on the shared Windows 11 Pro
  Docker Desktop + WSL 2 homelab host (zz-desktop). Use when running Discourse health checks,
  applying site settings/groups/categories via Rails runner, triggering or restoring Cloudflare
  R2 backups, troubleshooting Brevo SMTP or Cloudflare Tunnel/Access, offboarding residents,
  or performing safe quarterly ./launcher rebuilds.
---

# Biddestone Woods Discourse Operations (`community.biddestonewoods.us`)

Operational skill for administering the official `discourse_docker` single-container portal (`app`) running on `zz-desktop` (Windows 11 Pro, Docker Desktop WSL 2 backend, Ubuntu 24.04) alongside 24 existing homelab containers.

## Hard Safety Guardrails

1. **Zero Public Host Ports**: Never bind `80`, `443`, `5432`, or `6379` on the host. `app` and `biddestone_tunnel` communicate strictly over the internal `biddestone_net` bridge network (`Ports: map[]`).
2. **Shared Homelab Isolation**:
   - **NEVER run** `./launcher cleanup`, `docker system prune`, `docker container prune`, `docker image prune`, `docker network prune`, `docker compose down -v`, or `rm -rf /var/discourse/shared`.
   - **NEVER run** `wsl --shutdown`, `wsl --terminate`, restart Docker Desktop, or modify `.wslconfig` without explicit user approval (stops all 24 homelab containers).
   - Capture `docker ps -a` and `docker network ls` before and after any container rebuild.
   - Clean up old Discourse images only with targeted `docker image rm <id>` after verifying ownership.
3. **Native Linux `ext4` Only**: All Discourse files (`/var/discourse`) and live `portal/.env` live inside WSL 2 Ubuntu (`/home/sajeer/biddestone-woods/portal/.env`, mode `600`, LF endings) — never mount PostgreSQL data under `/mnt/c/`.
4. **Verify Before Guessing Settings**: Always check `SiteSetting.respond_to?(name)` before setting any Discourse `SiteSetting` in Rails runner. Never add a `git clone` hook for `discourse-solved` (bundled in Discourse core).
5. **No Secrets in Git or Chat Logs**: Never commit `portal/.env`, rendered `app.yml`, or real resident CSVs. Store backups in the shared 2-admin HOA password manager vault.

## Key Paths

- **WSL 2 Live Portal Workspace**: `/home/sajeer/biddestone-woods/portal/` (contains gitignored `.env` mode `600`, `app.yml.template`, `render-app-yml.sh`, `tunnel/compose.yaml`, `scripts/`)
- **Discourse Installation**: `/var/discourse` (`/var/discourse/containers/app.yml` mode `600`, `/var/discourse/shared/standalone`)
- **Windows Repo Copy**: `C:\Apps\BiddestoneWoods\` (`portal/scripts/`, `windows/`, `infra/cloudflare/`, `docs/`)

## Standard Workflows

### 1. Health & Baseline Check (Read-Only)
Run in WSL 2 Ubuntu:
```bash
bash ~/biddestone-woods/portal/scripts/health-check.sh
```
Verifies: `app` and `biddestone_tunnel` running on `biddestone_net` with zero host ports, WSL free disk (`df -h /var/discourse`), `https://community.biddestonewoods.us/` HTTP status, `/admin` returning `302` to Cloudflare Access One-Time PIN, and Sidekiq queue health.

### 2. Apply Phase 5 Settings, Groups & Categories (Idempotent)
Preview first (`DRY_RUN=1`), then apply:
```bash
docker exec -i -e DRY_RUN=1 app rails runner - < ~/biddestone-woods/portal/scripts/configure-biddestone.rb
docker exec -i app rails runner - < ~/biddestone-woods/portal/scripts/configure-biddestone.rb
```
Verifies every `SiteSetting` with `respond_to?`, creates `leadership`, `household_voters`, and `residents` groups, creates the 5 HOA categories (including private `Leadership Drafts` and Solved on `Community Q&A`), and configures `default_categories_watching_first_post` for `Newsletters`.

### 3. On-Demand Cloudflare R2 Backup & Portable Handoff Export
```bash
# Trigger an on-demand R2 backup:
bash ~/biddestone-woods/portal/scripts/backup-now.sh

# Export a verified portable backup (.tar.gz + SHA256SUMS + HANDOFF-MANIFEST.txt, mode 700)
# for host migration or cross-account owner exit (see docs/owner-handoff.md):
bash ~/biddestone-woods/portal/scripts/export-handoff-backup.sh
# Or export the latest existing R2 archive without running a new dump:
SKIP_BACKUP=1 bash ~/biddestone-woods/portal/scripts/export-handoff-backup.sh
```
For disaster recovery or cross-account migration restore, prefer CLI restore over the Web UI to avoid tunnel timeouts:
```bash
docker exec app discourse enable_restore
docker exec app discourse restore <biddestone-woods-YYYY-MM-DD-HHMMSS-v....tar.gz>
docker exec app rails runner 'SiteSetting.allow_restore = false'
```

### 4. Routine Monthly Updates vs. Quarterly CLI Rebuild
- **Monthly / Routine**: Upgrade via Web UI at `https://community.biddestonewoods.us/admin/upgrade` (behind Cloudflare Access OTP).
- **Quarterly / Security CLI Rebuild**: Run the guarded rebuild wrapper in WSL 2 Ubuntu (off-peak evening):
  ```bash
  bash ~/biddestone-woods/portal/scripts/rebuild-safe.sh
  ```
  Checks `>= 10 GB` free disk, runs an on-demand R2 backup first, snapshots `docker ps -a` / `docker network ls`, re-renders `/var/discourse/containers/app.yml` via `portal/render-app-yml.sh`, pulls `/var/discourse`, runs `sudo ./launcher rebuild app --skip-prereqs`, and verifies zero host ports & untouched homelab containers.

### 5. Resident Move-Out & Rental Offboarding (Silent Hard-Lock)
Dry-run first (default), then apply with `CONFIRM=1`. Preserves past posts under the resident's name, wipes private Street Number & Contact Phone Number fields, cancels pending invites, strips groups/Moderator, revokes sessions/API keys, and silently hard-locks (`active=false` + long-term `suspended_till`) with **zero automated email sent** (blocking email-code self-reactivation):
```bash
# Single email (also warns if co-residents share the same street number):
docker exec -i -e EMAIL=departing@example.com app rails runner - < ~/biddestone-woods/portal/scripts/offboard-resident.rb
docker exec -i -e EMAIL=departing@example.com -e CONFIRM=1 app rails runner - < ~/biddestone-woods/portal/scripts/offboard-resident.rb

# Whole household by Street Number (e.g., both spouses at the same house number):
docker exec -i -e STREET_NUMBER="33000" app rails runner - < ~/biddestone-woods/portal/scripts/offboard-resident.rb
docker exec -i -e STREET_NUMBER="33000" -e CONFIRM=1 app rails runner - < ~/biddestone-woods/portal/scripts/offboard-resident.rb

# Catch any non-staff account already removed from @residents by a board member in the Web UI:
docker exec -i -e SYNC_REMOVED=1 app rails runner - < ~/biddestone-woods/portal/scripts/offboard-resident.rb
docker exec -i -e SYNC_REMOVED=1 -e CONFIRM=1 app rails runner - < ~/biddestone-woods/portal/scripts/offboard-resident.rb
```

### 6. Annual Board Leadership Transition (Post-Election)
Dry-run first (default), then apply with `CONFIRM=1`. Supports a 1–2 week handoff overlap (`ADD_EMAILS` right after election, then `REMOVE_EMAILS` after handoff) or single-step swap. Keeps outgoing officers in `@residents`/`@household_voters` and never strips Portal Admin (`admin=true`) automatically:
```bash
# Step 1 — Onboard incoming officer(s) (@leadership, Group Owner on @residents/@household_voters, Moderator):
docker exec -i -e ADD_EMAILS="incoming@example.com" app rails runner - < ~/biddestone-woods/portal/scripts/rotate-leadership.rb
docker exec -i -e ADD_EMAILS="incoming@example.com" -e CONFIRM=1 app rails runner - < ~/biddestone-woods/portal/scripts/rotate-leadership.rb

# Step 2 — After 1-2 week overlap, demote outgoing officer(s) back to regular resident:
docker exec -i -e REMOVE_EMAILS="outgoing@example.com" app rails runner - < ~/biddestone-woods/portal/scripts/rotate-leadership.rb
docker exec -i -e REMOVE_EMAILS="outgoing@example.com" -e CONFIRM=1 app rails runner - < ~/biddestone-woods/portal/scripts/rotate-leadership.rb
```
Also complete the printed external checklist: Cloudflare Email Routing verification + `infra/cloudflare/terraform.tfvars` (`president@`/`secretary@`/`treasurer@`/`board@`) + `tofu apply`, and opt-in GitHub / Pages CMS collaborator updates.

### 7. Duplicate Household Voter Audit (`@leadership` Alert)
Checks active `@household_voters` grouped by normalized `Street Number` and sends a deduplicated Private Message to `@leadership` if any lot has > 1 voter (auto-closes the PM once resolved). Scheduled daily via `\Biddestone\CheckDuplicateVoters` (`windows/check-duplicate-voters.ps1`), and runnable anytime before an official HOA poll:
```bash
# Dry-run preview (no PM created):
docker exec -i -e DRY_RUN=1 app rails runner - < ~/biddestone-woods/portal/scripts/check-duplicate-voters.rb

# Live check:
docker exec -i app rails runner - < ~/biddestone-woods/portal/scripts/check-duplicate-voters.rb
```

### 8. Troubleshooting Quick Commands (Read-Only)
- **Discourse logs**: `docker exec app tail -n 100 /shared/log/rails/production.log`
- **SMTP / email delivery logs**: `docker exec app rails runner "puts EmailLog.order(created_at: :desc).limit(10).map { |e| [e.created_at, e.email_type, e.to_address, e.bounced].join(' | ') }"`
- **Skipped emails**: `docker exec app rails runner "puts SkippedEmailLog.order(created_at: :desc).limit(10).map { |e| [e.created_at, e.email_type, e.to_address, e.reason].join(' | ') }"`
- **Tunnel logs**: `docker logs --tail 30 biddestone_tunnel`
- **Verify real client IPs** (not Cloudflare edge IPs): inspect `/admin/logs/staff_action_logs` or `docker exec app rails runner "puts User.where(admin: true).map { |u| [u.username, u.ip_address.to_s].join(': ') }"`.
