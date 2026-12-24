# Linux Host Deployment & Migration Runbook

Runbook for deploying Biddestone Woods on a dedicated **Linux host** (mini PC, Raspberry Pi 5, or cloud VPS) — or migrating off Windows Docker Desktop + WSL 2 via Cloudflare R2 restore in `< 15 minutes`.

> Hosting on Windows 10/11 with Docker Desktop + WSL 2? See [runbook-windows.md](./runbook-windows.md).

---

## Shared-Host Docker Safety Rules

- Do **not** install, upgrade, or reconfigure Docker Engine if the host already runs other homelab services (`do not install docker.io`).
- **NEVER run** `./launcher cleanup`, `docker system prune`, `docker container prune`, `docker image prune`, `docker network prune`, `docker compose down -v`, or `rm -rf /var/discourse/shared`.
- Capture `docker ps -a` and `docker network ls` before and after deployment to confirm unrelated services are untouched.
- Reclaim old Discourse images only via targeted `docker image rm <image-id>` after verifying ownership.

---

## Prerequisites & Hardware Notes

Recommended: **2+ vCPU, 4 GB+ RAM, 32 GB+ SSD** (minimum: 1 vCPU, 2 GB RAM + 2 GB swap, 16 GB+ disk).

> **Raspberry Pi 5 (`arm64`) & Mini PC Notes:**
> - Official `discourse_docker` supports both `amd64` (x86_64 mini PC / VPS) and `arm64` (`aarch64`, Raspberry Pi 5 running 64-bit Debian/Ubuntu).
> - On a **Raspberry Pi 5**, use the **4 GB or 8 GB RAM** model and boot/store `/var/discourse` on an **NVMe HAT or USB SSD — never a microSD card** (PostgreSQL and Redis write amplification will wear out microSD cards quickly).
> - If transferring off personal Cloudflare/GitHub/Brevo accounts at the same time, follow [docs/owner-handoff.md](./owner-handoff.md) alongside this runbook.

1. **Install required tools** (Debian / Ubuntu / Raspberry Pi OS):
   ```bash
   sudo apt update
   sudo apt install -y git gettext-base ca-certificates curl
   ```
2. **Verify Docker & Swap**:
   ```bash
   docker --version
   docker compose version
   free -h
   swapon --show
   ```
   *(Ensure at least 2 GB swap exists if RAM is under 4 GB.)*
3. **Clone repository at `/opt/biddestone` and prepare `portal/.env`**:
   ```bash
   sudo mkdir -p /opt/biddestone
   sudo chown "$USER":"$USER" /opt/biddestone
   cd /opt/biddestone
   cp portal/.env.example portal/.env
   chmod 600 portal/.env
   ```

---

## Deployment Steps

1. **Public Site (`https://biddestonewoods.us`)**: Connect your private GitHub repo to Cloudflare Pages (`hugo --minify --source site`, output `site/public`, pinned `HUGO_VERSION`, PR previews enabled, custom domain `biddestonewoods.us`).
2. **Email, DNS, R2 & Access**: Complete [dns-email.md](./dns-email.md), [backup-restore.md](./backup-restore.md), and [cloudflare-access.md](./cloudflare-access.md). Populate `portal/.env` and save a copy in your shared 2-admin HOA vault.
3. **Start Dedicated Cloudflare Tunnel (`biddestone_net`)**:
   ```bash
   cd /opt/biddestone
   docker compose -f portal/tunnel/compose.yaml --env-file portal/.env config
   docker compose -f portal/tunnel/compose.yaml --env-file portal/.env up -d
   docker ps --filter name=biddestone_tunnel
   docker logs --tail 20 biddestone_tunnel
   ```
4. **Clone Official `discourse_docker` & Render `app.yml`**:
   ```bash
   sudo git clone https://github.com/discourse/discourse_docker.git /var/discourse
   cd /opt/biddestone
   bash portal/render-app-yml.sh
   ```
5. **Bootstrap Discourse**:
   ```bash
   cd /var/discourse
   sudo ./launcher rebuild app
   ```
6. **Verify Zero Host Ports & Shared-Host Integrity**:
   ```bash
   docker ps -a --format 'table {{.Names}}\t{{.Image}}\t{{.Status}}\t{{.Ports}}'
   docker network ls
   ```
7. **Configure Discourse OR Restore from Backup**:
   - **Fresh install**: Run `portal/scripts/configure-biddestone.rb` + `portal/scripts/install-theme.sh`, complete the pre-launch restore drill in [backup-restore.md](./backup-restore.md), and authorize resident emails.
   - **Migration / Disaster Recovery**: Follow the **CLI Restore** (same R2 account) or **Cross-Account / Offline `.tar.gz` Restore** (`export-handoff-backup.sh`) in [backup-restore.md](./backup-restore.md).

8. **Schedule Daily Duplicate `@household_voters` Audit (`systemd` timer — Linux equivalent of Windows Task Scheduler)**:
   Create `/etc/systemd/system/biddestone-voter-audit.service`:
   ```ini
   [Unit]
   Description=Biddestone Woods duplicate @household_voters audit
   After=docker.service

   [Service]
   Type=oneshot
   ExecStart=/bin/bash -c 'docker exec -i app rails runner - < /opt/biddestone/portal/scripts/check-duplicate-voters.rb'
   ```
   Create `/etc/systemd/system/biddestone-voter-audit.timer`:
   ```ini
   [Unit]
   Description=Run Biddestone Woods duplicate voter audit daily at 08:00

   [Timer]
   OnCalendar=*-*-* 08:00:00
   Persistent=true

   [Install]
   WantedBy=timers.target
   ```
   Enable and verify:
   ```bash
   sudo systemctl daemon-reload
   sudo systemctl enable --now biddestone-voter-audit.timer
   sudo systemctl list-timers biddestone-voter-audit.timer
   ```

---

## Ongoing Maintenance & Updates

- **Public Site**: Edit via Pages CMS (`https://app.pagescms.org`) or PR branches → preview `*.pages.dev` → merge to `main`.
- **Routine Discourse Updates (Monthly)**: Use `https://community.biddestonewoods.us/admin/upgrade`.
- **Quarterly / Security CLI Rebuilds & `cloudflared` Updates**:
  1. Complete the **Mandatory Pre-Upgrade Checklist** in [backup-restore.md](./backup-restore.md) (manual R2 backup + verify in R2 + `df -h /var/discourse`).
  2. Bump the pinned `cloudflared` tag in `portal/tunnel/compose.yaml`, then run:
     ```bash
     cd /opt/biddestone
     docker compose -f portal/tunnel/compose.yaml --env-file portal/.env pull
     docker compose -f portal/tunnel/compose.yaml --env-file portal/.env up -d
     ```
  3. If `portal/.env` or `portal/app.yml.template` changed, re-run `bash portal/render-app-yml.sh`, then rebuild:
     ```bash
     cd /var/discourse
     sudo git pull
     sudo ./launcher rebuild app
     ```
- **OS Patching**: Patch the Linux host monthly and confirm `biddestone_tunnel` and `app` start cleanly after reboot.
- **Resident Offboarding & Board Rotation**: Use `portal/scripts/offboard-resident.rb` on household move-outs and `portal/scripts/rotate-leadership.rb` after annual elections (see [docs/board-guide.md](./board-guide.md)).
