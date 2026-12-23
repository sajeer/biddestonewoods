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

## 5. Disaster Recovery / Host Migration Procedure (< 15-Minute RTO)

If your Windows PC fails — or when migrating to a dedicated Linux mini PC / VPS:

1. **Public site (`https://biddestonewoods.us`)**: Already hosted on Cloudflare Pages from Git; requires zero recovery action and stays online throughout the outage.
2. **Retrieve secrets**: Pull `portal/.env` from your shared **2-admin HOA password manager vault**.
3. **Bootstrap tunnel & Discourse on replacement host**:
   - On Windows (Docker Desktop + WSL 2): follow [runbook-windows.md](./runbook-windows.md) through **Section 3.3**.
   - On Linux: follow [runbook-linux.md](./runbook-linux.md) through **Step 5**.
4. **Restore from Cloudflare R2**:
   - Log into `https://community.biddestonewoods.us/admin/backups` (through Cloudflare Access One-Time PIN).
   - Temporarily enable `allow_restore` in **Admin → Settings → Backups**.
   - Click **Restore** on the latest daily `.tar.gz` snapshot pulled directly from R2.
   - Once restored, disable `allow_restore` again.
5. **Verify**: Confirm resident accounts, groups (`residents`, `leadership`, `household_voters`), Leadership Updates, photos, Q&A solved answers, polls, and newsletters are all intact.
