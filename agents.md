# AGENTS.md — Biddestone Woods Web Presence (`biddestonewoods.us` & `community.biddestonewoods.us`)

## Project Overview & Source of Truth

This repository manages the two-tier web presence for the ~30 households of Biddestone Woods:
1. **Public Static Website (`https://biddestonewoods.us`)**: **Hugo Extended + Pages CMS** static site in `site/`, deployed for $0/month on **Cloudflare Pages** from a private GitHub repo (PR preview URLs on branches; live deploy on `main`).
2. **Private Resident Portal (`https://community.biddestonewoods.us`)**: Self-hosted official **Discourse** (`discourse_docker` single-container `app.yml`) running on the **Windows 10/11 Docker Desktop + WSL 2** homelab host (with a Linux migration runbook), exposed via a dedicated pinned `cloudflared` tunnel.

- Treat `SPEC.md` in the workspace root as the authoritative architectural source of truth.
- Prioritize operational simplicity, zero-trust ingress via Cloudflare Tunnel, shared-host Docker safety, and official Discourse upgrade compatibility.

## Non-Negotiable Architecture & Security Guardrails

1. **Zero Public Host Ports**: Never expose ports `80`, `443`, `5432`, or `6379` on the host's public network interface. All external Discourse traffic enters strictly through the outbound `cloudflared` container over the internal Docker bridge network (`biddestone_net`).
2. **Official Discourse Build Only**: Never use the deprecated `bitnami/discourse` container image. Keep `portal/tunnel/compose.yaml` for the dedicated pinned `cloudflared` container and use official `discourse_docker` (`app.yml` with string `docker_args: "--network=biddestone_net"`) on native Linux `ext4` (`/var/discourse` inside WSL 2 or Linux — never `/mnt/c/`).
3. **Shared Homelab Docker Safety**:
   - Never install, upgrade, or reconfigure Docker Engine or install `docker.io`.
   - Never run `./launcher cleanup`, `docker system prune`, `docker container prune`, `docker image prune`, `docker network prune`, `docker compose down -v`, or `rm -rf /var/discourse/shared`.
   - Never modify, restart, or remove unrelated containers, networks, or volumes. Capture `docker ps -a` and `docker network ls` before & after changes.
   - Clean old Discourse images only via targeted `docker image rm <id>` after confirming ownership.
4. **Secrets & Resident Privacy**:
   - Never hardcode or commit real tokens, SMTP credentials, R2 keys, rendered `app.yml`, or real resident email/address CSVs.
   - Ensure `.env*`, `portal/app.yml`, `site/public/`, all `*.csv` except `portal/invites.csv.example`, and all OpenTofu state/secret files (`*.tfstate*`, `terraform.tfvars`, `backend.hcl`, `imports.override.tf`) are gitignored.
   - Never put private resident data or unstripped EXIF GPS photos in `site/`. Keep gallery source images in `site/assets/gallery/` so Hugo WebP builds strip EXIF automatically.
   - Use `portal/render-app-yml.sh` (CRLF-safe allowlisted `envsubst`) to render `/var/discourse/containers/app.yml` (mode `600`).
5. **Authentication, Plugins & Admin Protection**:
   - Do not add Google, Apple, or Facebook OIDC configurations unless explicitly requested.
   - Keep `login_required: true`, `invite_only: true`, **`allow_new_registrations: true`** (required for invite redemption), and passwordless email login (`enable_local_logins_via_email: true`).
   - Do **not** add a `git clone` hook for `discourse-solved` unless verified absent (Solved is bundled in current Discourse core and cloning it breaks rebuilds).
   - Keep `community.biddestonewoods.us/admin*` protected at the edge by Cloudflare Access One-Time PIN for **2+ HOA admins**.
6. **Backups & Data Safety**:
   - Preserve Discourse daily automated S3 backups (`DISCOURSE_BACKUP_LOCATION: s3`, `DISCOURSE_S3_INSTALL_CORS_RULE: false`, `backup_frequency: 1`, `maximum_backups: 14`, `backup_with_uploads: true`) targeting Cloudflare R2.
   - Preserve 2-admin continuity (shared HOA password manager vault for `.env` and account recovery).
7. **Cloudflare Compatibility**:
   - Disable **Rocket Loader** and **Email Obfuscation** via a Configuration Rule scoped to `community.biddestonewoods.us`. (Do not reference retired Auto Minify.)

## Expected Repository Structure

```text
BiddestoneWoods/
├── agents.md                       # Agent rules and project conventions (this file)
├── SPEC.md                         # Full unified technical specification (v3)
├── README.md                       # Operator quick-start overview
├── .gitignore                      # Ignores .env*, rendered app.yml, site/public/, real CSVs
├── .pages.yml                      # Pages CMS config (repo root for auto-discovery)
├── site/                           # Hugo Extended + Pages CMS public website (biddestonewoods.us)
│   ├── hugo.toml
│   ├── content/                    # _index, gallery, documents, faq, contact, news/
│   ├── data/                       # documents.yaml, faq.yaml
│   ├── assets/                     # css/main.css, gallery/ (Hugo WebP strips EXIF)
│   ├── layouts/                    # Custom minimal theme (no git submodules)
│   └── static/                     # docs/ (public HOA PDFs), _headers
├── portal/                         # Private Discourse portal (community.biddestonewoods.us)
│   ├── .env.example                # Tunnel, 2-admin, Brevo SMTP, and R2 placeholders
│   ├── app.yml.template            # Official Discourse config (string docker_args, R2 CORS=false)
│   ├── render-app-yml.sh           # CRLF-safe allowlisted envsubst renderer -> mode 600
│   ├── settings.md                 # Discourse admin settings, groups, & categories checklist
│   ├── invites.csv.example         # Sanitized bulk-invite CSV sample
│   └── tunnel/
│       └── compose.yaml            # Dedicated pinned cloudflared container + biddestone_net
└── docs/
    ├── runbook-windows.md          # Primary: Windows 10/11 Docker Desktop + WSL 2 runbook
    ├── runbook-linux.md            # Secondary/Migration: Linux host runbook
    ├── dns-email.md                # Combined SPF, DKIM, DMARC, Brevo SMTP, Email Routing
    ├── cloudflare-access.md        # Cloudflare Access OTP, Config Rule, Tunnel Health alerts
    ├── backup-restore.md           # Daily R2 backups, pre-launch drill, pre-upgrade checklist, DR
    └── board-guide.md              # Board guide: Pages CMS, PR previews, Discourse workflows
```

## Agent Workflow & Execution Guidelines

- **Plan Before Editing**: For any multi-file scaffold, upgrade, or infrastructure change, produce an Implementation Plan first and wait for approval before modifying files or running shell commands.
- **Ask Before Executing Host Commands**: Do not auto-execute `docker`, `./launcher`, `sudo`, or firewall commands; present the exact command for review.
- **Verify Unknown Settings**: If a Discourse setting or environment variable does not exist in the installed version, stop and report it instead of guessing substitutes.

## Verification Checklist Before Completing a Task

- [ ] `portal/tunnel/compose.yaml` passes `docker compose -f portal/tunnel/compose.yaml --env-file portal/.env.example config` with pinned `cloudflared` tag and zero host ports.
- [ ] `portal/app.yml.template` uses string `docker_args: "--network=biddestone_net"`, sets `DISCOURSE_S3_INSTALL_CORS_RULE: false`, binds zero host ports, and does not clone bundled `discourse-solved`.
- [ ] `.gitignore` excludes `.env*`, rendered `app.yml`, `site/public/`, and all real CSV files.
- [ ] All secret placeholders in `portal/.env.example` match variables referenced in `portal/tunnel/compose.yaml`, `portal/app.yml.template`, and `portal/render-app-yml.sh`.
- [ ] Any architectural change is reflected back in `SPEC.md` and `docs/`.
