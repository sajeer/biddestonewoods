# Cloudflare Infrastructure as Code (`infra/cloudflare/`)

Reproducible **OpenTofu** (`>= 1.9`, Cloudflare Provider `~> 5.0`) configuration managing every Cloudflare resource for `biddestonewoods.us` and `community.biddestonewoods.us`, with **client-side AES-GCM encrypted remote state stored in Cloudflare R2 (`biddestone-tfstate`)**.

---

## Managed Resources

| File | Cloudflare Resources |
| :--- | :--- |
| `pages.tf` | Cloudflare Pages project (`biddestonewoods`, `hugo --minify --source site`, `site/public`, `HUGO_VERSION` for Production & Preview, PR previews) + custom domain `biddestonewoods.us` |
| `zone_rules.tf` | Zone SSL (`custom` + `strict`), `Always Use HTTPS`, `www` → apex `301` Redirect Ruleset, Discourse Configuration Ruleset (`rocket_loader = false`, `email_obfuscation = false`) |
| `tunnel_access.tf` | Dedicated Tunnel (`biddestone-portal`) + ingress config (`community.biddestonewoods.us` → `http://app:80`) + Cloudflare Access One-Time PIN app (`community.biddestonewoods.us/admin*`) |
| `dns_email.tf` | Proxied apex (`biddestonewoods.us` → Pages), `www`, and `community` DNS records + Cloudflare Email Routing rules (`board@`, `admin@`, `president@`, `secretary@`, `treasurer@biddestonewoods.us`) |
| `r2_alerts.tf` | Private R2 backup bucket (`biddestone-discourse-backups`) + Tunnel Health, `$1` Budget, and R2 free-tier (8 GB / 800K / 8M) alerts |

---

## Required Credentials (Store in Shared 2-Admin HOA Vault — Never Commit)

1. **`CLOUDFLARE_API_TOKEN`** — Scoped Cloudflare API Token (**My Profile → API Tokens → Create Custom Token**) with:
   - **Account**: `Cloudflare Pages: Edit`, `Cloudflare Tunnel: Edit`, `Access: Apps and Policies: Edit`, `Workers R2 Storage: Edit`, `Notifications: Edit`
   - **Zone (`biddestonewoods.us`)**: `DNS: Edit`, `Zone Settings: Edit`, `Dynamic URL Redirects: Edit`, `Config Rules: Edit`, `Email Routing Rules: Edit`
2. **`AWS_ACCESS_KEY_ID` & `AWS_SECRET_ACCESS_KEY`** — Cloudflare R2 S3 API Token scoped to **Object Read & Write** on **`biddestone-tfstate`** only.
3. **`TF_VAR_state_passphrase`** — Strong random passphrase (`>= 16` chars) used by OpenTofu's client-side AES-GCM state encryption.

---

## First-Time Initialization & Live Resource Adoption

1. **Prepare local gitignored files** (in `infra/cloudflare/`):
   ```powershell
   Copy-Item terraform.tfvars.example terraform.tfvars
   Copy-Item backend.hcl.example backend.hcl
   ```
   Fill in real IDs and emails in `terraform.tfvars` and `<CF_ACCOUNT_ID>` in `backend.hcl`.
2. **Export credentials in PowerShell** (session-only; never commit):
   ```powershell
   $env:CLOUDFLARE_API_TOKEN    = "<your-scoped-cloudflare-api-token>"
   $env:AWS_ACCESS_KEY_ID       = "<r2-tfstate-access-key-id>"
   $env:AWS_SECRET_ACCESS_KEY   = "<r2-tfstate-secret-access-key>"
   $env:TF_VAR_state_passphrase = "<your-16+-char-state-encryption-passphrase>"
   ```
3. **Initialize remote encrypted R2 backend**:
   ```powershell
   cd C:\Apps\BiddestoneWoods\infra\cloudflare
   tofu init -backend-config=backend.hcl
   ```
4. **Adopt existing live Cloudflare resources (zero recreation)**:
   - Keep `imports.override.tf` (gitignored) in `infra/cloudflare/`, then inspect the plan:
     ```powershell
     tofu plan
     ```
   - Confirm **0 to destroy** and **0 destructive replacements**, then apply to record the imported state into encrypted R2:
     ```powershell
     tofu apply
     ```
   - Delete `imports.override.tf` once imported; from then on, `tofu plan` shows live drift cleanly!

---

## Reproducing From Scratch on a New Account/Domain

On a brand-new Cloudflare account (with the zone added and `biddestone-tfstate` created):
```powershell
cd C:\Apps\BiddestoneWoods\infra\cloudflare
tofu init -backend-config=backend.hcl
tofu plan
tofu apply
```
*(Ensure `imports.override.tf` is absent when provisioning fresh.)*
