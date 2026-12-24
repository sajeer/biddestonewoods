# Biddestone Woods Web Presence (`biddestonewoods.us`)

Two-tier open-source web presence for the ~30 households of Biddestone Woods:

1. **Public Static Website (`https://biddestonewoods.us`)** — **Hugo Extended (0.169+) + Pages CMS** in [`site/`](./site/), hosted for **$0/month** on Cloudflare Pages (private GitHub repo with automatic PR previews and live deploys on `main`).
2. **Private Resident Portal (`https://community.biddestonewoods.us`)** — Official self-hosted **Discourse** in [`portal/`](./portal/), running on Windows 10/11 Docker Desktop + WSL 2 (or Linux), exposed through a dedicated pinned `cloudflared` tunnel with zero open host ports, Cloudflare Access One-Time PIN on `/admin*`, Brevo Free SMTP, and daily Cloudflare R2 backups.

## Documentation & Runbooks

- **[SPEC.md](./SPEC.md)** — Authoritative technical & implementation specification
- **[CLAUDE.md](./CLAUDE.md)** & **[agents.md](./agents.md)** — Repository guardrails and maintenance rules
- **[docs/cloudflare-pages.md](./docs/cloudflare-pages.md)** — Cloudflare Pages deployment checklist for `biddestonewoods.us`
- **[docs/runbook-windows.md](./docs/runbook-windows.md)** — Primary deployment, reboot recovery, and update runbook (Windows 10/11 Docker Desktop + WSL 2)
- **[docs/runbook-linux.md](./docs/runbook-linux.md)** — Linux host deployment & future migration runbook
- **[docs/dns-email.md](./docs/dns-email.md)** — Cloudflare DNS, single combined SPF, DKIM, DMARC, Brevo Free SMTP, and Email Routing
- **[docs/cloudflare-access.md](./docs/cloudflare-access.md)** — Cloudflare Access One-Time PIN (`/admin*`), Configuration Rule, and Tunnel Health alerts
- **[docs/backup-restore.md](./docs/backup-restore.md)** — Daily R2 backups, pre-launch restore drill, CLI & cross-account restore, pre-upgrade checklist, and `< 15-minute` disaster recovery
- **[docs/owner-handoff.md](./docs/owner-handoff.md)** — Owner Exit & HOA Technical Handoff Playbook (Cloudflare Registrar/Account transfer, OpenTofu rebuild, GitHub Org transfer, Brevo swap, mini PC / Raspberry Pi 5 migration, \$0/mo static fallback, and printable Treasurer Emergency Recovery Sheet)
- **[docs/board-guide.md](./docs/board-guide.md)** — Board member guide for Pages CMS editing, PR previews, Discourse galleries, polls, and newsletters
- **[portal/settings.md](./portal/settings.md)** — Complete Discourse Admin settings, groups, and categories checklist
- **[infra/cloudflare/README.md](./infra/cloudflare/README.md)** — OpenTofu Infrastructure as Code for all Cloudflare resources (remote AES-GCM encrypted state in R2)
