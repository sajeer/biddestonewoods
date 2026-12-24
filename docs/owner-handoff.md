# Owner Exit & HOA Technical Handoff Playbook

Complete step-by-step playbook for transferring ownership of **Biddestone Woods (`biddestonewoods.us` and `community.biddestonewoods.us`)** off the founding volunteer's personal accounts and Windows homelab PC (`zz-desktop`) onto **HOA-owned accounts** and an incoming volunteer's **Linux mini PC / Raspberry Pi 5 / home PC** — or gracefully falling back to the **\$0/month static-only site** if no volunteer self-hosts Discourse.

> **Start 30–60 days before moving out.** Domain transfers (especially `.us` domains on Cloudflare Registrar) can take 5–7 days and are subject to ICANN's 60-day transfer lock rule.

---

## 1. Account Ownership Map (What Moves vs. What Stays)

| Service | Founding Setup | Target HOA-Owned Setup |
| :--- | :--- | :--- |
| **Domain Registrar** (`biddestonewoods.us`) | Founding maintainer's personal Cloudflare Registrar account | Dedicated HOA registrar account (paid by HOA Treasurer card; `.us` registrant = *Biddestone Woods Property Owners Association*) |
| **Cloudflare Infrastructure** (DNS, Pages, Tunnel, Access OTP, Email Routing, R2 Backups, R2 OpenTofu State) | Personal Cloudflare account | Dedicated HOA Cloudflare account provisioned reproducibly via `infra/cloudflare/` OpenTofu |
| **Git Repository & Pages CMS** | Personal GitHub account (`sajeer/biddestonewoods`) | Dedicated HOA GitHub Organization (e.g. `biddestone-woods-hoa/biddestonewoods`) |
| **Transactional Email (SMTP)** | Personal Brevo account | HOA-owned Brevo free-tier account |
| **Resident Portal Host** (Discourse + `cloudflared`) | Founding maintainer's Windows 11 PC (`zz-desktop`) | Incoming volunteer's Linux mini PC / Raspberry Pi 5 (with SSD) / Windows PC — **or** \$0/mo static-only fallback |
| **Secrets & Recovery** | Founding maintainer + shared vault | Shared HOA Password Manager Vault (e.g. Bitwarden Free Organization) **+** Sealed Emergency Sheet held by HOA Treasurer |

---

## 2. Phase A — Account Decoupling (30–60 Days Before Move-Out)

### Step A1 — Create Dedicated HOA Accounts
Have the **HOA Treasurer** and the **incoming volunteer Portal Admin** create HOA-owned accounts using a neutral HOA recovery email (or the Treasurer's email):
1. **GitHub Organization** (Free tier): e.g., `biddestone-woods-hoa` — add the incoming volunteer + 1 backup Board Officer as Organization Owners.
2. **Cloudflare Account** (Free tier): attach the HOA Treasurer's payment card (required to activate R2 even within the \$0 free tier).
3. **Brevo Account** (Free tier — 300 emails/day): for Discourse outbound SMTP.
4. **Shared HOA Password Manager Vault** (e.g. Bitwarden Free Organization): share with the incoming Portal Admin and 1 designated Board Officer (e.g. Treasurer).

### Step A2 — Transfer `biddestonewoods.us` Off Personal Cloudflare Registrar
> **Cloudflare Registrar Inter-Account Note:** Cloudflare Registrar does not support a simple one-click push between two Cloudflare accounts for `.us` domains. Plan for a 5–7 day registrar transfer window (and ensure the domain was not registered or transferred within the last 60 days per ICANN policy).

1. **Check current Cloudflare transfer options first:** In the personal Cloudflare Dashboard → **Domain Registration → Manage Domains → `biddestonewoods.us`**, check whether Cloudflare now supports direct inter-account domain transfer. If not, transfer out to a low-cost HOA-owned registrar (e.g. Porkbun or Namecheap):
   - Disable **Registrar Lock** and copy the **Authorization / EPP Code**.
   - Initiate transfer into the HOA registrar account using registrant organization **Biddestone Woods Property Owners Association** (`.us` domains require a U.S. nexus registrant and do not offer WHOIS privacy — use the Association's name and `board@biddestonewoods.us`).
   - Approve the transfer confirmation email from Cloudflare so it completes without waiting the full 5 days.
2. **Add `biddestonewoods.us` to the new HOA Cloudflare Account:**
   - Add the zone on the Free plan in the new HOA Cloudflare account.
   - Update nameservers at the HOA registrar to the two nameservers assigned by the new HOA Cloudflare account (do this right after Step A4 populates DNS & Pages so there is zero website downtime).
   - *(Optional)* After 60 days, the HOA may transfer registration back to Cloudflare Registrar inside the HOA Cloudflare account if desired.

### Step A3 — Transfer the GitHub Repository & Reconnect Pages CMS
1. In GitHub (`sajeer/biddestonewoods` → **Settings → Danger Zone → Transfer ownership**), transfer the private repository to the new HOA GitHub Organization (`biddestone-woods-hoa/biddestonewoods`).
2. Confirm the incoming volunteer and any opt-in board editors have repository access.
3. Have board editors sign into **Pages CMS** (`https://app.pagescms.org`) and select the transferred `biddestone-woods-hoa/biddestonewoods` repository (`.pages.yml` is auto-discovered at repo root).

### Step A4 — Reproduce All Cloudflare Resources in the New HOA Account via OpenTofu
Everything in Cloudflare is defined as code in [infra/cloudflare/](../infra/cloudflare/README.md):
1. In the new HOA Cloudflare account:
   - Create the private R2 state bucket **`biddestone-tfstate`** and an R2 S3 API token scoped to `biddestone-tfstate` (`Object Read & Write`).
   - Create a scoped Cloudflare API token per [infra/cloudflare/README.md](../infra/cloudflare/README.md).
   - Verify all board forwarding destination emails (`board`, `admin`, `president`, `secretary`, `treasurer`) in **Email Routing → Destination addresses**.
   - Verify the One-Time PIN IdP UUID (`cf zero-trust identity-providers list`) and set `admin_emails` to the **2 incoming HOA Portal Admins**.
2. Populate gitignored `infra/cloudflare/backend.hcl` and `infra/cloudflare/terraform.tfvars` with the new HOA Account ID, Zone ID, GitHub Org name, and verified emails; generate a fresh `TF_VAR_state_passphrase` (`>= 16` chars) and store all three in the shared HOA vault.
3. Run from `infra/cloudflare/` (without `imports.override.tf`):
   ```powershell
   tofu init -backend-config=backend.hcl
   tofu plan
   tofu apply
   ```
   This provisions the Pages project + custom domain, apex/`www`/`community` DNS, SSL + 301 redirect + Discourse config rules, dedicated `biddestone-portal` Tunnel, Cloudflare Access OTP on `/admin*`, Email Routing rules, `biddestone-discourse-backups` R2 bucket, and all 5 Tunnel/Budget/R2 alerts automatically.
4. Create a scoped R2 API token for `biddestone-discourse-backups` (`Object Read & Write`) and save it for `portal/.env`.

### Step A5 — Swap Brevo SMTP to the HOA Brevo Account
1. In the HOA Brevo account, add sender domain `biddestonewoods.us` and add the two DKIM CNAMEs, verification TXT, and DMARC record in the HOA Cloudflare DNS zone (`docs/dns-email.md`).
2. Confirm Brevo's **Authorized IPs for SMTP keys** is deactivated (residential ISPs use dynamic IPs).
3. Generate a fresh Brevo SMTP key and save `SMTP_USER` + `SMTP_PASSWORD` into the incoming host's `portal/.env` and the shared HOA vault.

---

## 3. Phase B — Host Migration (Windows PC → Incoming Volunteer Host)

### Option 1 — Migrate to Another Resident's Mini PC / Raspberry Pi 5 / Home PC (\$0/Month)
1. **Export a verified portable backup on the outgoing host (`zz-desktop`):**
   ```bash
   bash ~/biddestone-woods/portal/scripts/export-handoff-backup.sh
   ```
   This triggers a fresh Discourse backup, downloads the `.tar.gz` archive from R2, validates archive integrity (`tar -tzf`), writes `SHA256SUMS`, and generates `HANDOFF-MANIFEST.txt` inside `~/biddestone-handoff-YYYYMMDD/` (`mode 700`). Copy that folder onto an encrypted USB drive (or transfer securely directly to the incoming host — **never commit it to Git**).
2. **Bootstrap the incoming host:**
   - **Linux mini PC / Raspberry Pi 5 (4–8 GB RAM + NVMe/USB SSD, never microSD):** Follow [docs/runbook-linux.md](./runbook-linux.md) through `./launcher rebuild app` using the new HOA `portal/.env` (new tunnel token, HOA R2 keys, HOA Brevo SMTP, incoming `ADMIN_EMAILS`).
   - **Windows 10/11 Docker Desktop + WSL 2:** Follow [docs/runbook-windows.md](./runbook-windows.md) through `./launcher rebuild app`.
3. **Restore the `.tar.gz` archive via CLI (avoids browser/tunnel timeouts):**
   Follow **Cross-Account / Offline CLI Restore** in [docs/backup-restore.md](./backup-restore.md):
   ```bash
   sudo cp /path/to/biddestone-woods-*.tar.gz /var/discourse/shared/standalone/backups/default/
   docker exec app discourse enable_restore
   docker exec app discourse restore <filename.tar.gz>
   ```
4. **Verify & Cut Over:**
   - Run `bash ~/biddestone-woods/portal/scripts/health-check.sh`.
   - Confirm incoming Portal Admin can log into `/admin` via Cloudflare Access OTP, trigger a manual backup to the **new HOA R2 bucket** (`backup-now.sh`), and verify `check-duplicate-voters.rb` runs cleanly.
   - Install the daily duplicate-voter timer (Linux `systemd` timer in `runbook-linux.md` or Windows Task Scheduler via `windows/install-startup-tasks.ps1`).
   - Switch domain nameservers to the new HOA Cloudflare account (if not already switched) and confirm `https://biddestonewoods.us` and `https://community.biddestonewoods.us` resolve cleanly.
5. **Decommission Outgoing Host & Offboard Outgoing Maintainer:**
   - Stop `biddestone_tunnel` and `app` on `zz-desktop` (never pruning unrelated homelab containers!).
   - Have the incoming Portal Admin confirm **2+ active Portal Admins** exist in `DISCOURSE_DEVELOPER_EMAILS` and Cloudflare Access OTP, then remove the departing maintainer's admin & resident account (`offboard-resident.rb`).

### Option 2 — Zero-Server Fallback (\$0/Month Static Site + Board Emails Forever)
If no neighbor volunteers to host Discourse immediately when you move out:
- **Public website (`https://biddestonewoods.us`)** on Cloudflare Pages + Pages CMS continues running indefinitely at **\$0/month** with **zero server hardware** to maintain.
- **Official board emails** (`president@`, `secretary@`, `treasurer@`, `board@biddestonewoods.us`) via Cloudflare Email Routing continue forwarding indefinitely at **\$0/month**.
- Keep the verified Discourse `.tar.gz` backup (from `export-handoff-backup.sh`) archived in the HOA's R2 bucket / Treasurer's encrypted archive so any future volunteer (or a paid managed Discourse host) can restore the full community history intact at any time.

---

## 4. Phase C — Dual Secret Continuity (Shared Vault + Sealed Emergency Sheet)

To eliminate any single point of failure:
1. **Active Continuity — Shared HOA Password Manager Vault** (e.g. Bitwarden Free Organization):
   - Shared between the **Portal Admin** and **1 designated Board Officer** (recommended: HOA Treasurer).
   - Stores: `portal/.env`, `infra/cloudflare/terraform.tfvars`, `infra/cloudflare/backend.hcl`, `TF_VAR_state_passphrase`, domain registrar login, Cloudflare login/recovery codes, Brevo login, and GitHub Org recovery info.
2. **Physical Backup — Printable Sealed Emergency Recovery Sheet:**
   - Fill out the template below **offline** (never commit real values into Git), print it, seal it in an envelope labeled *"Biddestone Woods HOA — Digital Infrastructure Recovery (Open only if Portal Admin unavailable)"*, and store it with the HOA Treasurer's physical records. Refresh annually at the January board meeting.

---

### Printable Sealed Emergency Recovery Sheet (Template — Fill Offline Only)

```text
========================================================================
BIDDESTONE WOODS PROPERTY OWNERS ASSOCIATION
DIGITAL INFRASTRUCTURE EMERGENCY RECOVERY SHEET
Last Updated: ____ / ____ / 20____   Updated By: ______________________
========================================================================

1. DESIGNATED TECHNICAL CONTACTS (2-ADMIN RULE)
   Primary Portal Admin:   _______________________  Phone: _____________
   Backup Officer / Admin: _______________________  Phone: _____________

2. SHARED HOA PASSWORD MANAGER VAULT (Bitwarden / 1Password)
   Vault URL / Service:    _____________________________________________
   Shared Org / Vault Name:_____________________________________________
   Emergency Access / Master Recovery Note: ____________________________

3. DOMAIN REGISTRAR (biddestonewoods.us)
   Registrar Name:         _____________________________________________
   Account Email / Login:  _____________________________________________
   Renewal Cycle / Card:   Annual (Month: _______) / HOA Card ending ___

4. CLOUDFLARE ACCOUNT (DNS, Pages, Tunnel, Access, Email Routing, R2)
   Account Email:          _____________________________________________
   Cloudflare Account ID:  _____________________________________________
   Zone ID:                _____________________________________________
   R2 Backups Bucket:      biddestone-discourse-backups
   R2 OpenTofu Bucket:     biddestone-tfstate
   OpenTofu Passphrase:    (Stored in HOA Vault — Entry name: _________)

5. GITHUB REPOSITORY & PAGES CMS (Public Website biddestonewoods.us)
   GitHub Repo URL:        https://github.com/____________/biddestonewoods
   Org Owner Account(s):   _____________________________________________
   Pages CMS URL:          https://app.pagescms.org

6. BREVO TRANSACTIONAL EMAIL (SMTP for community.biddestonewoods.us)
   Account Email:          _____________________________________________
   SMTP Host / Port:       smtp-relay.brevo.com : 587
   SMTP Login:             _____________________________________________

7. PORTAL HOST MACHINE (Discourse + cloudflared)
   Host Location / Owner:  _____________________________________________
   OS / Hostname:          _____________________________________________
   Portal Folder Path:     _____________________________________________
   Latest Verified Backup: Check R2 bucket 'biddestone-discourse-backups'
   Recovery Runbook:       docs/backup-restore.md & docs/owner-handoff.md
========================================================================
```
