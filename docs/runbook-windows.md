# Windows Deployment & Operations Runbook (Docker Desktop + WSL 2)

Primary runbook for deploying and maintaining Biddestone Woods on your **Windows 10/11** homelab PC running **Docker Desktop (WSL 2 backend)**.

- **Public Site (`https://biddestonewoods.us`)**: Hugo Extended + Pages CMS on Cloudflare Pages ($0/month; stays online 24/7 even when Windows reboots).
- **Private Portal (`https://community.biddestonewoods.us`)**: Official `discourse_docker` single-container `app.yml` inside WSL 2 Ubuntu `ext4`, exposed via a dedicated pinned `cloudflared` tunnel (`portal/tunnel/compose.yaml`) with **zero open host ports**.

> Migrating later to a Linux mini PC or VPS? See [runbook-linux.md](./runbook-linux.md).

---

## Shared Homelab Docker Safety Rules

Because this Windows Docker Desktop host runs other homelab services:
- **Do NOT** install, upgrade, or reconfigure Docker Engine inside WSL 2.
- **NEVER run** `./launcher cleanup`, `docker system prune`, `docker container prune`, `docker image prune`, `docker network prune`, `docker compose down -v`, or `rm -rf /var/discourse/shared`.
- **Capture a before-and-after baseline** before Phase 4 (Discourse bootstrap):
  ```powershell
  docker ps -a --format "table {{.Names}}\t{{.Image}}\t{{.Status}}\t{{.Ports}}"
  docker network ls
  ```
- Reclaim old Discourse images only with targeted `docker image rm <image-id>` after verifying the image belongs to Discourse.

---

## Prerequisites

Recommended: **Windows 10/11 64-bit, 8 GB+ RAM (4–6 GB allocated to WSL 2), 40 GB+ free SSD space**.

### 1. WSL 2 + Ubuntu
In **PowerShell (Admin)**:
```powershell
wsl --install -d Ubuntu
wsl -l -v   # Confirm Ubuntu shows VERSION 2
```

### 2. Configure `.wslconfig` (Prevent Rebuild OOM)
Create or edit `C:\Users\<YourUsername>\.wslconfig`:
```ini
[wsl2]
memory=4GB
swap=4GB
processors=2
```
*(Use `memory=6GB` if your host has 16 GB+ RAM.)* Apply with:
```powershell
wsl --shutdown
```

### 3. Verify Docker Desktop WSL 2 Integration
1. **Docker Desktop → Settings → General**: Enable **Use the WSL 2 based engine** and **Start Docker Desktop when you sign in to your computer**.
2. **Docker Desktop → Settings → Resources → WSL Integration**: Toggle **Ubuntu** **ON**, then **Apply & Restart**.
3. Verify Docker responds in both PowerShell (`docker compose version`) and WSL 2 Ubuntu (`docker version`).

### 4. Install Linux Utilities Inside WSL 2 Ubuntu
```bash
sudo apt update
sudo apt install -y git gettext-base ca-certificates curl
```

### 5. Create Local `portal/.env` & 2-Admin HOA Vault
In **Windows PowerShell**:
```powershell
cd C:\Apps\BiddestoneWoods
Copy-Item portal\.env.example portal\.env
```
Create a shared HOA vault in your password manager (e.g., Bitwarden Free/Org) accessible to **at least 2 HOA admins** for storing `portal/.env` plus Cloudflare, GitHub, Brevo, and R2 recovery credentials.

---

## Phase 1 — Public Website on Cloudflare Pages (`https://biddestonewoods.us`)

1. Create a **private GitHub repository**, push `main`, and add your backup HOA admin as a collaborator.
2. Connect the private repo in **Cloudflare Dashboard → Workers & Pages → Create → Pages → Connect to Git**:
   - **Production branch**: `main`
   - **Framework preset**: `Hugo` (or `None`)
   - **Build command**: `hugo --minify --source site`
   - **Build output directory**: `site/public`
   - **Environment variable**: `HUGO_VERSION` = `0.172.0` *(or current Hugo Extended release; ensure extended build is used)*.
   - Keep **Preview deployments** enabled for non-`main` branches so Pull Requests generate `*.pages.dev` preview links for board review.
3. Add custom domains **`biddestonewoods.us`** and **`www.biddestonewoods.us`** (redirecting `www` → apex).
4. Optional local Hugo build & EXIF check (if you install Hugo Extended + `exiftool` locally):
   ```bash
   hugo --minify --source site
   exiftool -r -GPSLatitude -GPSLongitude site/public/
   ```
   Expected: zero Hugo warnings and zero GPS tags in `site/public/`.
5. Verify security headers (`Strict-Transport-Security`, `X-Content-Type-Options`, `Referrer-Policy`, `Content-Security-Policy`) from `site/static/_headers` are present on `https://biddestonewoods.us`.

---

## Phase 2 — DNS, Email, Dedicated Tunnel, Access OTP & R2

1. **Email & DNS**: Follow [dns-email.md](./dns-email.md) to configure Cloudflare Email Routing (`board@biddestonewoods.us`), Brevo Free SMTP, **one combined SPF record**, Brevo DKIM, and DMARC (`p=none` → `p=quarantine`).
2. **Cloudflare R2**: Follow [backup-restore.md](./backup-restore.md) to create the private `biddestone-discourse-backups` bucket and scoped R2 API token.
3. **Populate `portal/.env`** with your Tunnel token (`TUNNEL_TOKEN`), `TUNNEL_NETWORK=biddestone_net`, **2+ admin emails** (`ADMIN_EMAILS`), Brevo SMTP credentials (`SMTP_USER`, `SMTP_PASSWORD`), and R2 keys (`CF_ACCOUNT_ID`, `R2_BUCKET`, `R2_ACCESS_KEY_ID`, `R2_SECRET_ACCESS_KEY`), then save a copy into your shared 2-admin HOA password vault.
4. **Dedicated Cloudflare Tunnel**:
   - In **Cloudflare Zero Trust → Networks → Tunnels → Create a tunnel** (`Cloudflared`), name it `biddestone-portal`, set Public Hostname **`https://community.biddestonewoods.us` → `http://app:80`**, and paste the token into `portal/.env`.
   - Start the tunnel **before** bootstrapping Discourse so `biddestone_net` exists (PowerShell):
     ```powershell
     cd C:\Apps\BiddestoneWoods
     docker compose -f portal\tunnel\compose.yaml --env-file portal\.env config
     docker compose -f portal\tunnel\compose.yaml --env-file portal\.env up -d
     docker ps --filter name=biddestone_tunnel
     docker logs --tail 20 biddestone_tunnel
     ```
5. **Cloudflare Access, Compatibility Rule & Alerts**: Follow [cloudflare-access.md](./cloudflare-access.md) to protect `community.biddestonewoods.us/admin*` with One-Time PIN (2+ admins), disable Rocket Loader & Email Obfuscation via a scoped Configuration Rule, and enable Tunnel Health + uptime alerts.

---

## Phase 3 — Bootstrap Official Discourse Inside WSL 2 Ubuntu

Run all commands in this section inside your **WSL 2 Ubuntu** terminal.

### 3.1 Clone `discourse_docker` on Native WSL 2 `ext4`
Clone into `/var/discourse` (**never** under `/mnt/c/`):
```bash
sudo git clone https://github.com/discourse/discourse_docker.git /var/discourse
```

### 3.2 Render `/var/discourse/containers/app.yml` Safely
`portal/render-app-yml.sh` strips Windows CRLF (`\r`), validates all required variables in `portal/.env`, runs allowlisted `envsubst`, refuses to write if any `${...}` placeholder remains, and sets mode `600`:

```bash
cd /mnt/c/Apps/BiddestoneWoods
bash portal/render-app-yml.sh
```

Verify the rendered file has Unix LF line endings, string `docker_args`, and `community.biddestonewoods.us`:
```bash
sudo grep -nE 'DISCOURSE_HOSTNAME|docker_args|CORS_RULE' /var/discourse/containers/app.yml
sudo file /var/discourse/containers/app.yml
```

### 3.3 Bootstrap & Launch Discourse
```bash
cd /var/discourse
sudo ./launcher rebuild app
```

> **Docker Desktop `/var/lib/docker` check**: Because Docker Desktop stores layers in its managed `docker-desktop` VM, `./launcher` may fail its host disk-space check inside Ubuntu. If so, confirm 15+ GB free on your Windows drive and run:
> ```bash
> sudo ./launcher rebuild app --skip-prereqs
> ```

### 3.4 Verify Containers, Zero Host Ports & Shared-Host Integrity
Compare against your pre-install baseline:
```bash
docker ps -a --format 'table {{.Names}}\t{{.Image}}\t{{.Status}}\t{{.Ports}}'
docker network ls
docker inspect app --format '{{range $k, $v := .NetworkSettings.Networks}}{{$k}} {{end}}'
```
Confirm `app` and `biddestone_tunnel` show **empty `Ports`**, both are on `biddestone_net`, and zero unrelated homelab containers or networks changed.

### 3.5 Configure Discourse Admin Settings
Visit `https://community.biddestonewoods.us`, register your initial admin account, verify `/admin` prompts for Cloudflare Access One-Time PIN, and complete every section of [portal/settings.md](../portal/settings.md).

---

## Phase 4 — Pre-Launch R2 Restore Drill & Resident Onboarding

1. **Run the mandatory pre-launch R2 restore drill** in [backup-restore.md](./backup-restore.md) *before* inviting all 30 households.
2. **Bulk-invite residents**:
   ```powershell
   Copy-Item C:\Apps\BiddestoneWoods\portal\invites.csv.example C:\Apps\BiddestoneWoods\portal\invites.local.csv
   ```
   Edit `portal/invites.local.csv` (gitignored) with real resident emails (`residents;leadership;household_voters`, `residents;household_voters`, or `residents`) and upload at `https://community.biddestonewoods.us/admin/users` → **Invites → Bulk Invite**.
3. Complete all pass/fail acceptance checks in [portal/settings.md](../portal/settings.md).

---

## 24/7 Windows Reboot Recovery Setup

1. **Disable Sleep & Hibernation** (PowerShell Admin):
   ```powershell
   powercfg /change standby-timeout-ac 0
   powercfg /change hibernate-timeout-ac 0
   ```
2. **Windows Update Active Hours**: Under **Settings → Windows Update → Advanced options → Active hours**, restrict automatic reboots to overnight hours.
3. **Auto-Sign-In + Docker Desktop Auto-Start**:
   - Ensure **Start Docker Desktop when you sign in to your computer** is enabled.
   - Configure encrypted auto-sign-in for your host account (e.g., Microsoft Sysinternals **Autologon**) or a boot wake task so Windows signs back in after overnight updates, launching Docker Desktop and automatically restarting `biddestone_tunnel` (`restart: unless-stopped`) and Discourse `app` (`--restart=always`).
   - *(Even during brief Windows reboots, `https://biddestonewoods.us` on Cloudflare Pages stays online.)*

---

## Ongoing Updates & Maintenance

### 1. Public Website (`https://biddestonewoods.us`)
Board members edit via **Pages CMS** (`https://app.pagescms.org`) or Git PR branches → review `*.pages.dev` preview → merge to `main`. See [board-guide.md](./board-guide.md).

### 2. Routine Discourse Updates (Monthly) — Web UI
Open `https://community.biddestonewoods.us/admin/upgrade` (through Cloudflare Access OTP), upgrade `docker_manager` first if prompted, then upgrade Discourse.

### 3. Quarterly / Security CLI Rebuilds & `cloudflared` Updates (Off-Peak Evening)
Complete the **Mandatory Pre-Upgrade Checklist** in [backup-restore.md](./backup-restore.md) first (manual R2 backup + verify `.tar.gz` timestamp in R2 + `df -h /var/discourse` showing 10+ GB free).

**Update pinned `cloudflared` (PowerShell)**:
1. Bump the pinned version tag in `portal/tunnel/compose.yaml`.
2. Pull and recreate only `biddestone_tunnel`:
   ```powershell
   cd C:\Apps\BiddestoneWoods
   docker compose -f portal\tunnel\compose.yaml --env-file portal\.env pull
   docker compose -f portal\tunnel\compose.yaml --env-file portal\.env up -d
   docker logs --tail 20 biddestone_tunnel
   ```

**Rebuild Discourse (WSL 2 Ubuntu)**:
If `portal/.env` or `portal/app.yml.template` changed, re-run `bash portal/render-app-yml.sh` first, then:
```bash
cd /var/discourse
sudo git pull
sudo ./launcher rebuild app
```
*(Append `--skip-prereqs` if needed on Docker Desktop.)*

### 4. Resident Move-Out Offboarding
When a household sells or moves out:
1. Suspend or anonymize the departing resident account(s) in `/admin/users`.
2. Remove the departing account from `household_voters` (and `leadership` if applicable).
3. Invite the incoming homeowner(s) and assign exactly 1 account for that lot to `household_voters`.
