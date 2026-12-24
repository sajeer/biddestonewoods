# Backups, Pre-Launch Restore Drill & Disaster Recovery

Discourse includes a native daily S3 backup engine that atomically dumps **PostgreSQL 18**, bundles all uploaded neighborhood photos and newsletter PDFs into a single `.tar.gz` archive, and uploads it directly to **Cloudflare R2** ($0/month within R2's 10 GB free tier). The public Hugo website (`site/`) is backed up automatically in Git.

---

## 1. Cloudflare R2 Setup

1. In **Cloudflare Dashboard → R2 Object Storage**, create a **private** bucket named `biddestone-discourse-backups`.
2. Note your **Cloudflare Account ID** from the R2 Overview page.
3. Click **Manage R2 API Tokens → Create API Token**:
   - **Permissions**: `Object Read & Write`
   - **Specify bucket(s)**: `Apply to specific buckets only` → `biddestone-discourse-backups`
4. Save `CF_ACCOUNT_ID`, `R2_BUCKET`, `R2_ACCESS_KEY_ID`, and `R2_SECRET_ACCESS_KEY` into `portal/.env` and into your shared **2-admin HOA password manager vault**.
5. Note: `portal/app.yml.template` sets `DISCOURSE_S3_INSTALL_CORS_RULE: false` for Cloudflare R2 compatibility.

---

## 2. Discourse Backup Settings (`/admin/site_settings/category/backups`)

- `backup_frequency`: **`1`** (daily)
- `maximum_backups`: **`14`** (retains 14 rolling daily snapshots and prunes older ones automatically)
- `backup_with_uploads`: **`true`** (bundles PostgreSQL dump + all photos & PDF attachments)
- `allow_restore`: **`false`** during normal operation (enable only during restore drills or disaster recovery)
- Confirm admin email alerts are active so admins are notified if a daily R2 backup ever fails.
- *(Optional)*: Only add an R2 bucket lifecycle rule if you confirm it will not conflict with Discourse's `maximum_backups: 14` pruning.

---

## 3. Mandatory Pre-Launch End-to-End Restore Drill

Complete this drill **before** sending bulk invites to all 30 households so you have proven end-to-end recovery:

1. Create a temporary test topic in **Leadership Updates** (e.g., `"R2 Restore Drill Verification"`).
2. Open `https://community.biddestonewoods.us/admin/backups` and click **Backup**.
3. Wait for completion and verify the `.tar.gz` archive appears in your `biddestone-discourse-backups` bucket in the Cloudflare R2 Dashboard.
4. Delete the temporary test topic in Discourse.
5. In **Admin → Settings → Backups**, temporarily set `allow_restore` to **`true`**.
6. Return to `https://community.biddestonewoods.us/admin/backups` and click **Restore** on the R2 snapshot you just created.
7. Confirm the temporary test topic returns intact.
8. Set `allow_restore` back to **`false`**, then delete the temporary test topic cleanly.

---

## 4. Mandatory Pre-Upgrade Checklist (Before Every CLI Rebuild)

Before running `sudo ./launcher rebuild app` during quarterly or security maintenance:

- [ ] Trigger a manual backup at `https://community.biddestonewoods.us/admin/backups`.
- [ ] Verify the fresh `.tar.gz` archive and today's timestamp appear in Cloudflare R2 (`biddestone-discourse-backups`).
- [ ] Check free disk space in WSL 2 / Linux (`df -h /var/discourse`) and confirm at least **10 GB+** free.

---

## 5. Disaster Recovery & Host Migration (< 15-Minute RTO)

> Moving the portal off personal accounts (Cloudflare Registrar/Account, GitHub, Brevo) to HOA-owned accounts and another resident's host? Follow the full **[Owner Exit & HOA Technical Handoff Playbook](./owner-handoff.md)** first.

### What Is Inside vs. Outside the `.tar.gz` Backup
- **Inside Discourse's `.tar.gz`:** Full PostgreSQL database (all resident accounts, groups, categories, topics, polls, site settings, `Street Number` / `Contact Phone Number` fields), all uploaded photos/PDFs, SVG brand logos, and the custom Biddestone Woods theme.
- **Outside the `.tar.gz` (stored in the shared HOA Password Manager Vault + sealed Treasurer Emergency Sheet):** `portal/.env` (tunnel token, Brevo SMTP creds, R2 keys, `ADMIN_EMAILS`), `infra/cloudflare/terraform.tfvars`, `backend.hcl`, `TF_VAR_state_passphrase`, and account logins.

### Option A — Same Cloudflare Account (Direct R2 Restore)
If your Windows PC fails — or when migrating to a Linux mini PC / Raspberry Pi 5 on the **same** Cloudflare R2 bucket:

1. **Public site (`https://biddestonewoods.us`)**: Hosted on Cloudflare Pages from Git; stays online throughout any portal outage.
2. **Retrieve secrets**: Pull `portal/.env` from your shared **2-admin HOA password manager vault**.
3. **Bootstrap tunnel & Discourse on replacement host**:
   - On Windows (Docker Desktop + WSL 2): follow [runbook-windows.md](./runbook-windows.md) through **Section 3.3**.
   - On Linux / Raspberry Pi 5: follow [runbook-linux.md](./runbook-linux.md) through **Step 5**.
4. **Restore via CLI (recommended — faster and avoids Cloudflare Tunnel HTTP timeouts on large archives):**
   ```bash
   # List available R2 backup archives from inside Discourse:
   docker exec app rails runner 'puts BackupRestore::BackupStore.create.files.map(&:filename)'

   # Enable restore and restore the chosen archive directly from R2:
   docker exec app discourse enable_restore
   docker exec app discourse restore <biddestone-woods-YYYY-MM-DD-HHMMSS-v....tar.gz>

   # Re-lock allow_restore after restore completes:
   docker exec app rails runner 'SiteSetting.allow_restore = false'
   ```
   *(Alternatively, for small backups you can restore via the Web UI at `https://community.biddestonewoods.us/admin/backups` after temporarily setting `allow_restore = true`.)*
5. **Verify**: Confirm resident accounts, groups (`residents`, `leadership`, `household_voters`), Leadership Updates, photos, Q&A solved answers, polls, newsletters, and a fresh manual R2 backup (`backup-now.sh`).

### Option B — Cross-Account / Offline `.tar.gz` Restore (Owner Exit / New Cloudflare Account)
When migrating into a **new HOA-owned Cloudflare account** (new R2 bucket):

1. On the outgoing host, export a verified portable backup bundle (`mode 700`):
   ```bash
   bash ~/biddestone-woods/portal/scripts/export-handoff-backup.sh
   ```
   Verify `SHA256SUMS` and transfer the `.tar.gz` archive securely (e.g., encrypted USB drive — never commit to Git).
2. On the replacement host (after bootstrapping Discourse with the new HOA `portal/.env`), verify the checksum and place the archive in Discourse's local backup directory:
   ```bash
   sha256sum -c SHA256SUMS
   sudo mkdir -p /var/discourse/shared/standalone/backups/default
   sudo cp <biddestone-woods-....tar.gz> /var/discourse/shared/standalone/backups/default/
   ```
3. Temporarily enable restore and restore from the local archive:
   ```bash
   docker exec app discourse enable_restore
   docker exec app discourse restore <biddestone-woods-....tar.gz>
   docker exec app rails runner 'SiteSetting.allow_restore = false'
   ```
4. Immediately trigger a fresh backup (`bash ~/biddestone-woods/portal/scripts/backup-now.sh`) to verify daily uploads land cleanly in the **new HOA R2 bucket**, then remove the local copy from `/var/discourse/shared/standalone/backups/default/`.
