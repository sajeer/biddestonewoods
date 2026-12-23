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

## Prerequisites

Recommended: **2 vCPU, 4 GB RAM, 32 GB+ SSD** (minimum: 1 vCPU, 1 GB RAM + 2 GB swap, 10 GB disk).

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
7. **Configure Discourse OR Restore from R2**:
   - **Fresh install**: Complete [portal/settings.md](../portal/settings.md), run the pre-launch restore drill in [backup-restore.md](./backup-restore.md), and bulk-invite residents using a local copy of `portal/invites.csv.example`.
   - **Migration / Disaster Recovery**: Follow **Disaster Recovery** in [backup-restore.md](./backup-restore.md) to restore your latest R2 snapshot directly at `https://community.biddestonewoods.us/admin/backups`.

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
- **Resident Offboarding**: Suspend/anonymize departed accounts and reassign their lot's `household_voters` seat.
