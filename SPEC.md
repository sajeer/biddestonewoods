# Biddestone Woods Web Presence: Implementation Spec (v3.4, Windows Host, Docker Desktop)

**Audience:** Claude Code
**Goal:** Build and document a two-tier web presence for 30 households (about 60 to 100 users) with minimal resources, minimal maintenance, and open-source tools only.

1. **Public site (`https://biddestonewoods.us`):** Hugo static site on Cloudflare Pages at $0 per month. It serves visitors, realtors, and prospective buyers, and it stays online when the homelab is down.
2. **Resident portal (`https://community.biddestonewoods.us`):** Discourse on the existing Windows homelab host, running in Docker through WSL2 and published through Cloudflare Tunnel with no open router ports. It provides Leadership Updates with photo galleries, resident Q&A, built-in polls, dual-channel newsletters, invite-only passwordless email login, an edge-protected admin area, and daily offsite backups.

---

## 1. Architecture

| Layer | Stack | Notes |
|---|---|---|
| Public site | Hugo + Pages CMS on Cloudflare Pages | Auto-deploys on push to `main`. Board members edit in a browser. |
| Host platform | Windows 10/11 or Windows Server with WSL2, Docker Desktop (WSL2 backend) | The existing Docker installation is reused. Discourse tooling runs inside a WSL2 Ubuntu distro. |
| Resident portal | Discourse via official `discourse_docker` launcher, run from WSL2 Ubuntu | The only supported install method. The launcher is a Bash script, so it runs in WSL2, not PowerShell. Bitnami images and custom Compose builds are not supported. |
| Database and cache | Discourse-bundled PostgreSQL and Redis | Isolated inside the Discourse container. Never shared with other homelab services. |
| Ingress | Cloudflare Tunnel (`cloudflared`) | Outbound-only. Reuse the existing tunnel where possible (Section 5.3). |
| Admin protection | Cloudflare Access, One-Time PIN, on `/admin*` | Free plan. Limited to 1 to 5 admin emails. |
| Resident login | Invite-only, email link or email code | No passwords to manage and no OAuth apps to maintain. |
| Outbound email | Brevo SMTP relay, port 587 | Free tier is 300 emails per day. Resend is the fallback. |
| Inbound email | Cloudflare Email Routing | Forwards `board@biddestonewoods.us` to leadership. |
| Backups | Discourse built-in daily S3 backup to Cloudflare R2 | Database plus uploads, 14-day retention, within the R2 free tier. |

```
[Visitor / Realtor]          [Resident]                         [Admin]
        |                         |                                 |
        v                         v                                 v
[Cloudflare Pages]     [Cloudflare edge: community.*]      [Cloudflare Access /admin*]
 biddestonewoods.us     TLS, WAF, DDoS                              |
 (Hugo output)                    |_________________________________|
                                               |  outbound tunnel
                                               v
                       [cloudflared] ----> [Discourse app container]
                       (Windows host: Docker via WSL2)    |
                                                         v daily backup
                                                [Cloudflare R2 bucket]
```

---

## 2. Ground Rules for Claude Code

1. Work phase by phase (Section 10). Stop at the end of each phase, report results, and wait for approval.
1a. **Two machines.** Phases 0 to 3 run on the development machine, which does not have Docker. On the development machine, the working copy is the Windows folder `C:\Projects\Biddestone`, and work uses native Windows tools (Git for Windows, Hugo extended for Windows, PowerShell). WSL2 is not required there. Do not run any `docker`, `launcher`, or Docker Desktop command, and do not check for Docker, during these phases. The repository moves to the deployment host (Windows with Docker Desktop) through GitHub, and Phases 4 to 8 run there.
2. Never commit secrets. Credentials go in git-ignored `.env` files or Discourse admin settings. Provide `.env.example` files with placeholders only.
3. Do not install, upgrade, or reconfigure Docker Desktop. Docker already runs other services on this host. The operator changes the Docker Desktop settings listed in Section 5.1; Claude Code only verifies them. Do not install `docker.io` or `docker-ce` inside the WSL2 distro.
4. Never run `./launcher cleanup`, `docker system prune`, `docker container prune`, `docker image prune`, or `docker network prune`. These affect other services on the shared host.
5. Never modify, restart, or remove containers, networks, or volumes that are not part of this project. Capture `docker ps -a` and `docker network ls` in Phase 4a and compare after every later phase.
6. Before binding any host port, confirm it is free on Windows with PowerShell `Get-NetTCPConnection -LocalPort <port> -State Listen` (a WSL `ss -tlnp` check does not show Windows listeners). Bind only to `127.0.0.1`.
7. Ask before any `sudo` command that this spec does not list.
8. If a Discourse setting or environment variable named in this spec does not exist in the installed version, stop and report it. Do not guess substitutes.
9. Use placeholders for all personal data. Do not add resident names, addresses, emails, or phone numbers to the repository.
10. The launcher does not expand shell variables in `app.yml`. Secrets reach `app.yml` only through the render script in Section 5.2.
11. On the deployment host, run every Discourse, launcher, and render-script command inside the WSL2 Ubuntu distro. Never place `/var/discourse` or the deployment host working copy under `/mnt/c` or any Windows drive. PostgreSQL data on NTFS mounts is slow and can corrupt. This rule does not apply to the development machine working copy at `C:\Projects\Biddestone`, because Discourse never runs from it.
12. Never run `wsl --shutdown`, `wsl --terminate`, restart Docker Desktop, or change `.wslconfig` without explicit approval. Each of these stops every container on the host.
13. All scripts and YAML files use LF line endings. Windows CRLF line endings break Bash scripts and the launcher. Because the development machine works in a Windows folder, set `git config core.autocrlf` to `false` or `input` for the repository there (Git for Windows defaults to `true`), and rely on `.gitattributes` to force LF. PowerShell scripts (`*.ps1`) are exempt and may use CRLF.

---

## 3. Repository Layout

Repository root: `C:\Projects\Biddestone` on the development machine, and `~/biddestone-woods` inside WSL2 on the deployment host.

```
biddestone-woods/
├── CLAUDE.md                   # Pointer to SPEC.md plus the ground rules
├── SPEC.md
├── README.md                   # Operator guide (Phase 7)
├── .gitignore                  # Includes .env*, site/public/, rendered app.yml
├── .gitattributes              # Forces LF for *.sh, *.yml, *.yaml, *.md, *.toml
├── .pages.yml                  # Pages CMS configuration (Pages CMS reads it only from the repository root)
├── site/                       # Hugo public site
│   ├── hugo.toml
│   ├── content/
│   │   ├── _index.md           # Hero and neighborhood overview
│   │   ├── gallery.md
│   │   ├── documents.md
│   │   ├── faq.md
│   │   ├── services.md         # Local Services page
│   │   ├── contact.md
│   │   └── news/
│   ├── data/
│   │   ├── documents.yaml      # PDF titles, files, descriptions
│   │   ├── faq.yaml            # FAQ questions and answers
│   │   └── services.yaml       # Local Services groups, links, and public phone numbers
│   ├── assets/
│   │   ├── css/main.css
│   │   └── gallery/            # Source photos (processed by Hugo)
│   ├── layouts/                # Custom minimal theme, no external theme
│   └── static/
│       ├── docs/               # Public HOA PDFs
│       └── _headers            # Cloudflare Pages security headers
├── portal/
│   ├── .env.example
│   ├── app.yml.template        # Discourse container definition with ${PLACEHOLDERS}
│   ├── render-app-yml.sh       # Renders template into /var/discourse/containers/app.yml
│   ├── settings.md             # Discourse admin settings checklist
│   ├── invites.csv.example     # Header row and fake example rows only
│   └── tunnel/
│       ├── compose.yaml        # Option C only (dedicated tunnel)
│       └── config.yml.example  # Option A only (host cloudflared)
├── docs/
│   ├── cloudflare-pages.md     # Public site deployment and Pages CMS setup (Phase 3)
│   ├── dns-email.md
│   ├── cloudflare-access.md
│   ├── backup-restore.md
│   ├── owner-handoff.md        # Owner exit, account transfers, mini PC/Pi 5 migration, & Treasurer emergency sheet
│   ├── runbook.md
│   ├── windows-host.md         # WSL2, Docker Desktop, autostart, Windows Update
│   └── board-guide.md          # How board members post, run polls, send newsletters
├── scripts/
│   └── check-dev.ps1           # Phase 0 read-only development machine checks (Windows PowerShell, no Docker)
└── windows/
    ├── wslconfig.example       # Suggested %UserProfile%\.wslconfig values (not applied automatically)
    ├── install-startup-tasks.ps1 # Registers the logon task in Section 5.1 (operator runs it as admin)
    ├── check-host.ps1          # Phase 4a read-only deployment host checks (operator runs in PowerShell)
    └── start-portal.ps1        # Logon task: waits for Docker, checks containers, locks the screen, writes a log
```

---

## 4. Public Site (`biddestonewoods.us`)

### 4.1 Pages and Content
- **Header and navigation:** Biddestone Woods branding with links to About, Gallery, Documents and Bylaws, FAQ, and Contact. A high-visibility **Resident Portal Login** button links to `https://community.biddestonewoods.us`.
- **Neighborhood overview:** A short introduction to the wooded 30-household community for visitors and prospective buyers.
- **News:** Public notices only. Board members may republish non-sensitive summaries of portal updates here.
- **Photo gallery:** Responsive grid of the entrance, streetscape, and common areas.
- **Documents and Bylaws:** Download links generated from `data/documents.yaml`. Initial placeholders:
  - `biddestone-woods-bylaws.pdf`
  - `ccrs-and-deed-restrictions.pdf`
  - `architectural-review-guidelines.pdf`
  - `new-homeowner-welcome-packet.pdf`
- **Buyer and realtor FAQ:** Collapsible items using native `<details>` elements, covering dues schedule, architectural review, closing and status letter requests, and trash and snow removal.
- **Local Services:** Official links and public phone numbers in three groups, generated from `data/services.yaml`:
  - City, Schools, and County: City of Farmington Hills (City Hall, Police, Trash and Recycling, City Clerk and Elections), Farmington Public Schools, Oakland County.
  - Utilities: DTE Energy, Consumers Energy, Oakland County Water Resources Commissioner.
  - Internet Providers: Spectrum, AT&T, Farmington Area FiberCity.
  - Links must use https. Phone numbers become tap-to-call links. The page shows a "last checked" date, and the board rechecks links at least once a year. Public organizations only, no personal contacts.
- **Contact:** `board@biddestonewoods.us` as a mailto link. No contact form.

### 4.2 Technical Requirements
- Hugo with WebP encoding (the extended edition on older releases; every edition from v0.153 onward bundles WebP), static output only, and no JavaScript framework. The only JavaScript allowed is optional gallery lightbox code under 5 KB.
- Custom minimal theme in `site/layouts/`. No git submodule themes.
- Mobile-first and accessible, with semantic HTML, alt text on every image, and sufficient contrast. Light and dark mode through `prefers-color-scheme`.
- **Photo privacy:** Gallery photos live in `assets/gallery/`, not `static/`, so only Hugo-processed versions are published. Hugo re-encoding to WebP removes EXIF data, including GPS. Add a build check that fails if any published JPEG contains EXIF GPS tags.
- Page weight under 200 KB, excluding photos and PDFs.
- No analytics or third-party scripts. Cloudflare Web Analytics may be added later.

### 4.3 Content Model
- `news/*.md`: `title`, `date`, `summary`, `image` (optional), `image_alt` (required when `image` is set), `draft`.
- `data/documents.yaml`: `title`, `file`, `description`, `updated`.
- `data/faq.yaml`: `question`, `answer`.
- `data/services.yaml`: list of `group`, `intro`, `items` (`name`, `url`, `description`, `phones` (`label`, `number`)).

### 4.4 Editing with Pages CMS
- `.pages.yml` at the repository root (Pages CMS does not read it from a subfolder) defines a `news` collection, single-file editors for the overview, contact, gallery, FAQ, and documents data, and media folders `site/assets/gallery` and `site/static/docs`.
- Editors sign in at `https://app.pagescms.org` with GitHub. Document this in `docs/board-guide.md`.

### 4.5 Deployment (Cloudflare Pages)
- Build command: `hugo --minify --source site`
- Output directory: `site/public`
- Environment variable: `HUGO_VERSION`, pinned to a current release.
- Custom domain `biddestonewoods.us`, with `www` redirecting to the apex.
- `static/_headers` sets `Strict-Transport-Security`, `X-Content-Type-Options: nosniff`, `Referrer-Policy: strict-origin-when-cross-origin`, and a restrictive `Content-Security-Policy`.
- Stay within Pages Free plan limits (20,000 files, 25 MiB per file). Warn if any PDF exceeds 10 MB.

### 4.6 Acceptance Criteria
- `hugo --minify --source site` builds with zero warnings.
- Lighthouse scores of 95 or higher for Performance, Accessibility, Best Practices, and SEO.
- No published image contains EXIF GPS data.
- A news post created in Pages CMS appears on the live site after the automatic build.

---

## 5. Resident Portal (`community.biddestonewoods.us`)

### 5.1 Windows Host Requirements (`docs/windows-host.md`)

**Platform**
- Windows 10 22H2 or later, Windows 11, or Windows Server 2022 or later, with virtualization enabled in firmware.
- WSL2 with an Ubuntu 24.04 LTS distro. Confirm with `wsl -l -v` that the distro shows `VERSION 2`.
- Docker: **Docker Desktop with the WSL2 backend** (confirmed). Enable WSL integration for the Ubuntu distro under Settings, Resources, WSL Integration. The `docker` command inside Ubuntu then talks to Docker Desktop.
- Docker Desktop data, containers, and settings belong to the Windows account that runs it. All work uses the account that already runs the existing containers. Never switch accounts, because the existing containers would not appear under another account.
- Docker Desktop licensing: free for personal use and small organizations. Confirm the HOA qualifies under current Docker terms.

**Resources**
- WSL2 memory and swap are set in `%UserProfile%\.wslconfig`, not in Docker Desktop. Discourse needs about 2 GB on top of existing services, and rebuilds need 4 GB headroom.
- Suggested values for `windows/wslconfig.example` (operator applies them manually):
  ```ini
  [wsl2]
  memory=8GB      # Existing services plus at least 4 GB for Discourse
  processors=4
  swap=4GB
  ```
- Applying `.wslconfig` requires `wsl --shutdown`, which stops all containers. Schedule it in a maintenance window.
- Free disk: 40 GB on the drive that holds the WSL virtual disk (`ext4.vhdx`). The virtual disk grows and does not shrink automatically.

**Paths**
- Discourse install: `/var/discourse` inside the Ubuntu distro, cloned from `https://github.com/discourse/discourse_docker`.
- Repository working copy: `~/biddestone-woods` inside the distro. Windows editors can open it through `\\wsl$\Ubuntu\home\<user>\biddestone-woods`.

**Availability after reboot (Docker Desktop autostart)**

Docker Desktop is a desktop application. It starts only inside a signed-in user session, and Docker does not support running it as a Windows service before sign-in. Unattended recovery therefore uses automatic sign-in, an immediate screen lock, and container restart policies.

Required chain after any restart:
`Windows boots` → `automatic sign-in` → `Docker Desktop starts` → `containers with restart policies start` → `logon task verifies health and locks the screen`

1. **Docker Desktop settings** (Settings, General):
   - "Start Docker Desktop when you sign in to your computer": on.
   - "Open Docker Dashboard when Docker Desktop starts": off.
   - Automatic update download: off. Updates are applied manually (Section 8).
2. **Automatic sign-in:** Use Sysinternals Autologon for the Windows account that runs Docker Desktop. Autologon stores the password as an encrypted LSA secret, not in plain text in the registry. The operator runs Autologon. Claude Code must never handle or store the Windows password.
3. **Physical security compensations:** Because automatic sign-in weakens physical security, require all of the following:
   - BitLocker enabled on the system drive.
   - The screen locks immediately after sign-in (step 4).
   - The account is a standard user in the `docker-users` group, if Docker Desktop allows it on this host. Phase 4a reports the current account type.
4. **Logon task (`windows/start-portal.ps1`)**, registered by `windows/install-startup-tasks.ps1` in Task Scheduler:
   - Trigger: at logon of the Docker Desktop account, with a 60-second delay.
   - Waits up to 10 minutes for `docker info` to succeed.
   - Confirms the Discourse container `app` and the existing service containers are running. If `app` is stopped, runs `docker start app` once. Never starts, stops, or recreates other containers.
   - Locks the workstation with `rundll32.exe user32.dll,LockWorkStation`. The lock does not stop Docker Desktop or containers.
   - Writes a timestamped result to `%ProgramData%\Biddestone\startup.log`, keeping the last 30 entries.
   - Never signs the user out. Signing out stops Docker Desktop and all containers.
5. **Restart policies:** The launcher creates `app` with `--restart=always`. Phase 4a lists the restart policy of each existing container and reports any set to `no`, so the operator can decide whether to change them. Claude Code does not change them.
6. **Power and updates:** Sleep and hibernate disabled. Windows Update active hours and the scheduled restart time set outside peak use. "Turn off the display" may stay enabled, because it does not affect containers.

**Time sync**
- Clock drift inside WSL2 after host sleep can break email login codes and TLS. Phase 4a compares `date -u` in WSL with Windows time on the deployment host. If they differ by more than 30 seconds, document the fix in `docs/windows-host.md`.

### 5.2 Container Definition (`portal/app.yml.template`)

```yaml
templates:
  - "templates/postgres.template.yml"
  - "templates/redis.template.yml"
  - "templates/web.template.yml"
  - "templates/web.ratelimited.template.yml"
  - "templates/cloudflare.template.yml"   # Restores real visitor IPs
  # No web.ssl or web.letsencrypt templates. Cloudflare terminates TLS.

## Networking: keep exactly one block, based on the tunnel option (5.3)
## Option A (cloudflared on host):
# expose:
#   - "127.0.0.1:${DISCOURSE_PORT}:80"
## Options B and C (cloudflared in a container):
# docker_args: "--network=${TUNNEL_NETWORK}"

params:
  db_default_text_search_config: "pg_catalog.english"
  db_shared_buffers: "256MB"

env:
  LC_ALL: en_US.UTF-8
  LANG: en_US.UTF-8
  LANGUAGE: en_US.UTF-8
  UNICORN_WORKERS: 2
  DISCOURSE_HOSTNAME: community.biddestonewoods.us
  DISCOURSE_FORCE_HTTPS: true
  DISCOURSE_DEVELOPER_EMAILS: "${ADMIN_EMAILS}"

  # Outbound SMTP (Brevo)
  DISCOURSE_SMTP_ADDRESS: smtp-relay.brevo.com
  DISCOURSE_SMTP_PORT: 587
  DISCOURSE_SMTP_USER_NAME: "${SMTP_USER}"
  DISCOURSE_SMTP_PASSWORD: "${SMTP_PASSWORD}"
  DISCOURSE_SMTP_ENABLE_START_TLS: true
  DISCOURSE_NOTIFICATION_EMAIL: noreply@biddestonewoods.us

  # Daily backups to Cloudflare R2
  DISCOURSE_BACKUP_LOCATION: s3
  DISCOURSE_S3_BACKUP_BUCKET: "${R2_BUCKET}"
  DISCOURSE_S3_ENDPOINT: "https://${CF_ACCOUNT_ID}.r2.cloudflarestorage.com"
  DISCOURSE_S3_REGION: auto
  DISCOURSE_S3_ACCESS_KEY_ID: "${R2_ACCESS_KEY_ID}"
  DISCOURSE_S3_SECRET_ACCESS_KEY: "${R2_SECRET_ACCESS_KEY}"
  DISCOURSE_S3_INSTALL_CORS_RULE: false   # R2 compatibility; verify

volumes:
  - volume:
      host: /var/discourse/shared/standalone
      guest: /shared
  - volume:
      host: /var/discourse/shared/standalone/log/var-log
      guest: /var/log
```

- `render-app-yml.sh` reads `portal/.env`, substitutes values with `envsubst` using an explicit variable list, writes `/var/discourse/containers/app.yml` with mode `600`, and refuses to run if any placeholder remains.
- `docker_args` must be a single string, not a YAML list.
- **Solved plugin:** Confirm whether Solved is bundled in the installed Discourse version. If it is, do not add a plugin hook, because cloning a bundled plugin breaks rebuilds. Add the `discourse-solved` clone hook under `hooks.after_code` only if it is absent.

### 5.3 Cloudflare Tunnel
Claude Code must ask which option applies before Phase 4b. Option B is the default, because the host already runs services.

| Option | When | Configuration |
|---|---|---|
| A | `cloudflared` runs as a Windows service, or as a process inside WSL2 | Bind Discourse to `127.0.0.1:${DISCOURSE_PORT}`. Docker Desktop forwards that port to Windows `localhost`, so route the hostname to `http://localhost:${DISCOURSE_PORT}`. Confirm the forward with `curl.exe -I http://localhost:${DISCOURSE_PORT}` from PowerShell. |
| B | Existing `cloudflared` container | Attach Discourse to the existing tunnel network with `docker_args`. Route the hostname to `http://app:80`. Do not change the existing tunnel container. |
| C | Dedicated tunnel for this project | From inside WSL2, use `portal/tunnel/compose.yaml` to create the `biddestone_net` network and a `cloudflared` service with `TUNNEL_TOKEN` from `.env`. Pin the image to a specific version tag rather than `latest`. Start it before bootstrapping Discourse. |

Cloudflare dashboard settings for the `community` subdomain: Rocket Loader off and Email Obfuscation off (use a Configuration Rule scoped to the hostname).

### 5.4 Admin Protection with Cloudflare Access (`docs/cloudflare-access.md`)
- Create a self-hosted Access application for `community.biddestonewoods.us/admin*`.
- Policy: Include, Emails, listing only the 1 to 5 admin addresses. Identity provider: One-Time PIN.
- Do not protect any other path. Residents must reach the login page without Access.
- Acceptance test: a non-admin email cannot pass the Access screen for `/admin`. A resident session still loads all non-admin pages. Admin pages that load data through `/admin/...` JSON requests work after Access sign-in.

### 5.5 Groups and Roles

| Group | Members | Permissions |
|---|---|---|
| Admins (Portal Admins) | 2 technical maintainers (separate from elected board terms) | Full Discourse admin + Cloudflare Access OTP on `/admin*`, OpenTofu state passphrase, and shared HOA vault. Kept separate from annual board elections so routine officer turnover never requires rotating R2/OpenTofu/Brevo secrets. |
| `leadership` (plus Moderator & Group Owner) | 3 to 7 elected board members | Create and pin topics in Leadership Updates, Newsletters, and Neighborhood Polls. Mark solutions in Q&A (`accept_all_solutions_allowed_groups`). Access to the private Leadership Drafts category. Authorize new resident email addresses via **Profile → Invites** (`/my/invited`). Group Owners of `residents` (and `household_voters` if a lot voter) so officers can immediately remove departed residents/tenants in the Web UI without `/admin*`. Visible, mentionable, and messageable by all signed-in residents. |
| `household_voters` | Exactly 1 designated adult per lot (30 accounts; belongs to the lot owner for rentals) | Eligible for official one-vote-per-household polls. Mentionable/messageable by staff only; roster visible to staff only. |
| `residents` | All verified residents (owners and, where leased, current tenants) | Read everything, post in Community Q&A / Events / Alerts / Site Feedback, reply where allowed, upload photos, vote in general polls. For rental properties, the lot owner retains `household_voters` (and optional `residents`), while tenants hold `residents` only and are offboarded when their lease ends. Mentionable/messageable by staff only so residents cannot mass-ping the entire neighborhood. |

### 5.6 Categories

| Category | Create topics | Reply | Purpose |
|---|---|---|---|
| Leadership Updates | `leadership` | `residents` | Notices, maintenance schedules, event recaps with photo galleries. |
| Newsletters | `leadership` | `leadership` | Formal newsletters, archived and emailed (Section 5.9). |
| Community Q&A | `residents` | `residents` | Questions, vendor recommendations, lost and found. Solved enabled. |
| Neighborhood Polls | `leadership` | `residents` | Community votes. Polls may also appear inside updates or newsletters. |
| Leadership Drafts | `leadership` | `leadership` | Private drafting space, hidden from residents. |

Remove or hide the default Staff, Lounge, and Uncategorized categories from resident view if unused.

### 5.7 Pre-Authorized Email Access, Login & Required First-Login Profile Fields

| Setting | Value |
|---|---|
| `login_required` | true |
| `invite_only` | true |
| `allow_new_registrations` | true (required for pre-authorized email invites to be redeemed; `invite_only` blocks public sign-up) |
| `email_editable` | false (prevents residents from changing their account email to an unapproved address) |
| `enable_local_logins_via_email` | true |
| `must_approve_users` | false |
| `invite_allowed_groups` | Admins, Moderators, and `leadership` only (removes Trust Level 2 so residents cannot invite outsiders) |
| `max_invites_per_day` | 0 for non-staff |
| `invite_link_max_redemptions_limit` | 1 (single-use defense-in-depth; leadership always sends email-bound invites) |
| `hide_user_profiles_from_public` | true |
| `allow_index_in_robots_txt` | false |
| `strip_image_metadata` | true (removes EXIF GPS from uploads) |

- **Pre-authorized email access only:** Public self-signup is blocked. Only email addresses explicitly pre-authorized via an **email-bound Discourse invite** (locked to that exact email address) can create an account or sign in. Cloudflare Access stays scoped to `/admin*` (keeping well within Cloudflare Zero Trust's 50-seat free tier).
- **Leadership self-service authorization:** Board members in `leadership` (with Moderator role) add new resident emails directly from **Profile → Invites (`/my/invited`)** without needing `/admin` or Cloudflare Access, assigning `residents` (and `household_voters` for the designated lot voter). Admins can also bulk-authorize emails from a local CSV at `/admin/users` → Invites or via `portal/scripts/authorize-emails.rb`. `portal/invites.csv.example` contains only the header and fake rows.
- **Required first-login profile fields (`UserField`):** Two native Discourse custom user fields are configured with `requirement: for_all_users`, `show_on_signup: true`, `editable: true`, and **Board/Staff-only privacy** (`show_on_profile: false`, `show_on_user_card: false`, `searchable: false`):
  1. **Street Number** — resident's Biddestone Lane house/street number (every home in the subdivision is on Biddestone Lane).
  2. **Contact Phone Number** — resident's primary phone number for HOA contact.
  Discourse requires both fields on the invite redemption form and natively redirects any existing user missing either field to their profile (`redirect_to_profile_if_required`) before they can browse the portal.
- **Passwordless login:** Enable the email login method that the installed version provides (email link or email code). Verify whether password login can be hidden while email login remains. If it cannot, document email login as the primary method and report the limitation.

### 5.8 Photo Galleries and Polls
- `max_image_size_kb`: 10240. `authorized_extensions` includes `jpg|jpeg|png|gif|heic|webp`.
- Board members use the composer `[grid]` syntax for multi-photo galleries. Discourse compresses images and opens them in a lightbox.
- `poll_enabled`: true. Supported types include single choice, multiple choice, number rating, and ranked choice.
- **One vote per household:** In the poll builder, limit voting to the `household_voters` group. Other residents can still see the poll and discuss it.
- **Hybrid annual board elections:** Formal board elections may run as an anonymous `household_voters` poll (results hidden until close, scheduled close date) paired with a paper/email ballot option for residents who prefer offline voting, verified against the 1-vote-per-lot roster before tallying so no household double-votes.
- **Informal polls:** Leave group limits empty so every resident can vote.
- Document results visibility, anonymous voting, and automatic close dates in `docs/board-guide.md`.

### 5.9 Dual-Channel Newsletters
- **Channel 1, web archive:** Newsletters are published as topics in the Newsletters category at `/c/newsletters`.
- **Channel 2, email:** Set `default_categories_watching_first_post` to Newsletters (optionally also Leadership Updates if daily volume stays under Brevo's 300/day free limit). Configure this before sending invites. If residents already exist, apply the setting to existing users when prompted.
- **Workflow:** Draft in Leadership Drafts, then move the topic to Newsletters to publish. Moving the topic triggers the email to all residents.
- **Digest:** `default_email_digest_frequency` set to weekly for activity in other categories.
- **Capacity check:** One newsletter to 100 residents plus login emails and notifications must stay under the Brevo limit of 300 emails per day. Document this limit for the board.

### 5.10 Acceptance Criteria
- `https://community.biddestonewoods.us` loads over HTTPS with no warnings. Logged-out visitors see only the login page.
- An invited test resident receives an email-bound invite, must provide their Street Number and Contact Phone Number before proceeding into the portal (visible only to staff/board, not other residents), signs in without a password, cannot change their email address, cannot invite others, and cannot see Leadership Drafts or post in Leadership Updates.
- A `@leadership` board member (Moderator) can pre-authorize a new neighbor's email from `/my/invited` without needing `/admin`.
- A leadership test account publishes an update with three photos. The test resident receives it by email within five minutes. The downloaded photos contain no GPS data.
- A household-limited poll rejects a vote from a resident not in `household_voters`.
- A Q&A answer can be marked as solved.
- Admin logs show real client IPs, not Cloudflare IPs.
- Cloudflare Access blocks `/admin` for a non-admin email.
- A manual backup appears in the R2 bucket.
- Containers, networks, and volumes outside this project are unchanged.
- After a full Windows restart, the host signs in automatically, the screen locks, and both the portal and the existing services return without manual action within 10 minutes. `startup.log` records a successful run (operator-approved test window).

---

## 6. Email and DNS (`docs/dns-email.md`)
- **Outbound:** Brevo SMTP relay on port 587. Residential port 25 is assumed blocked. Fallback: Resend SMTP (lower daily limit; verify current limits before switching).
- **Inbound:** Cloudflare Email Routing forwards `board@biddestonewoods.us` to leadership addresses. No reply-by-email for the portal.
- **SPF:** Publish exactly one SPF record that includes both Brevo and Cloudflare Email Routing. Two SPF records cause failures.
- **DKIM:** Add the Brevo DKIM records.
- **DMARC:** Start at `p=none` with a reporting address. Move to `p=quarantine` after two clean weeks.
- All values in the document are placeholders until the operator supplies them.

---

## 7. Backups and Disaster Recovery (`docs/backup-restore.md`)

### 7.1 Settings
- `backup_frequency`: 1 (daily)
- `maximum_backups`: 14
- `backup_with_uploads`: true
- Expected size for 30 households keeps 14 backups within the R2 10 GB free tier. Add an R2 lifecycle rule as a safety net only if it does not conflict with Discourse pruning.
- The public site is backed up by Git.

### 7.2 Restore Procedure (target under 30 minutes)
1. On any Docker host (Linux, or Windows prepared per Section 5.1), clone `discourse_docker` inside the Linux filesystem and restore `portal/.env` from the operator's password manager.
2. Start the tunnel (Option A, B, or C), then render `app.yml` and run `./launcher rebuild app`.
3. Enable restores in admin settings, open `/admin/backups`, and restore the latest R2 backup.
4. Test this procedure once on a scratch container before launch, then remove only the scratch container by name.

---

## 8. Operations (`docs/runbook.md`)
- **Discourse updates:** Monthly through `/admin/upgrade`. Run `./launcher rebuild app` only when the admin page requires it. Rebuilds take 5 to 15 minutes with heavy CPU use.
- **Windows Update:** Keep the scheduled restart outside peak hours. After each restart, confirm both URLs load.
- **Docker Desktop updates:** Apply manually, not automatically, and in a maintenance window, because an update restarts all containers.
- **WSL updates:** Run `wsl --update` quarterly in a maintenance window. Patch the Ubuntu distro monthly with `sudo apt update && sudo apt upgrade`.
- **Virtual disk growth:** Check the size of `ext4.vhdx` quarterly. Compacting it requires `wsl --shutdown` and is an operator-approved task.
- **Monitoring:** A free external uptime check for both URLs.
- **Disk:** Remove old Discourse images only with targeted commands such as `docker image rm <id>` after confirming they belong to Discourse.
- **Owner exit, host migration & dual secret continuity (`docs/owner-handoff.md`):** Keep non-database secrets (`portal/.env`, `infra/cloudflare/terraform.tfvars`, `backend.hcl`, `TF_VAR_state_passphrase`, registrar/Cloudflare/GitHub/Brevo logins) in **both** a shared HOA password manager vault (shared with a designated Board Officer such as the Treasurer) and a sealed printed emergency recovery sheet stored with the Treasurer's physical records. Use `portal/scripts/export-handoff-backup.sh` + CLI `discourse restore` when migrating to another resident's Linux mini PC / Raspberry Pi 5 (ARM64 + SSD, never microSD) / Windows PC, or fall back to the \$0/month static-only site (`biddestonewoods.us` + board email forwarding) if no volunteer hosts Discourse.
- **Duplicate household voter audit (`portal/scripts/check-duplicate-voters.rb`):** Runs daily via Windows Task Scheduler (`\Biddestone\CheckDuplicateVoters`) and on demand before official HOA polls. Checks active `@household_voters` grouped by normalized `Street Number`; if any lot has >1 voter, sends a deduplicated Discourse Private Message to `@leadership` (also emailing board officers) with a direct link to `/g/household_voters`, and auto-closes the PM once resolved.
- **Resident move-out & rental offboarding:**
  1. **Immediate board cutoff (Web UI, zero `/admin*` needed):** Any `@leadership` member (Group Owner of `@residents`) removes the departing resident or tenant from `/g/residents`. On a home sale, a `@leadership` member who is also a `@household_voters` Group Owner (or a Portal Admin) removes the departing owner from `/g/household_voters` *(lot owners keep `household_voters` on tenant lease turnover; only `@leadership` members who are already lot voters own `@household_voters` to preserve 1-vote-per-lot)*.
  2. **Silent full cleanup (`portal/scripts/offboard-resident.rb`):** Portal Admin runs `offboard-resident.rb` by `EMAIL`, `STREET_NUMBER` (catches entire multi-adult household at once), or `SYNC_REMOVED=1`. The script strips groups/Moderator, invalidates pending invites, wipes private `Street Number` and `Contact Phone Number` fields, preserves helpful past posts under their name, revokes sessions/API keys, and silently hard-locks the account (`active = false` + long-term `suspended_till`) with **zero automated suspension email** (blocking passwordless email-code self-reactivation).
  3. **Post-launch roster:** Retire `portal/invites.local.csv` after the initial neighborhood launch wave so Discourse is the single source of truth (preventing stale CSV re-invites).
- **Annual board leadership transition (`portal/scripts/rotate-leadership.rb`):**
  1. **1–2 week overlap:** Run `rotate-leadership.rb` with `ADD_EMAILS` after election results to grant incoming officers `@leadership`, Group Owner on `@residents`/`@household_voters`, and Moderator status while outgoing officers hand off context in `Leadership Drafts`.
  2. **Cutover:** Run `rotate-leadership.rb` with `REMOVE_EMAILS` after handoff to revoke `@leadership`, Group Ownership, and Moderator status while keeping outgoing officers in `@residents` / `@household_voters` (and never modifying Portal Admin `admin=true` automatically).
  3. **External accounts:** Verify new officer email(s) in Cloudflare Email Routing and update `president@`, `secretary@`, `treasurer@`, and `board@` (single designated officer) via `infra/cloudflare/terraform.tfvars` + `tofu apply`; update opt-in GitHub / Pages CMS collaborator access on `sajeer/biddestonewoods`.

---

## 9. Out of Scope
- Dues collection, payments, and document signing.
- Native mobile apps. Discourse works as an installable PWA.
- External OAuth or SSO providers.
- Reply-by-email for the portal.

---

## 10. Phases

| Phase | Deliverable | Stop and report |
|---|---|---|
| 0 | Development machine checks with `scripts/check-dev.ps1` (read-only, Windows PowerShell): working copy is `C:\Projects\Biddestone`, Git for Windows and Hugo extended installed and on `PATH`, `git config core.autocrlf` is `false` or `input`, GitHub access. No WSL or Docker checks. | Check report and any missing tools to install |
| 1 | Repository scaffold in `C:\Projects\Biddestone`, `.gitignore`, `.gitattributes`, `CLAUDE.md`, `.env.example` | File tree and `git ls-files --eol` showing LF |
| 2 | Hugo site, theme, placeholder content, `.pages.yml`, `_headers`, EXIF check | Local build output and screenshots |
| 3 | Cloudflare Pages deployment instructions and Email Routing steps | Operator checklist |
| 4a | On the deployment host: clone the repository inside WSL2, then the operator runs `windows/check-host.ps1` (read-only) and pastes the output. Checks cover WSL version and distro, Docker Desktop version, WSL integration and autostart setting, account type, BitLocker status, existing container restart policies, free memory and disk, power settings, and time sync. Capture the `docker ps -a` and `docker network ls` baseline. | Check report and the operator decisions needed from Section 5.1 |
| 4b | Tunnel option confirmed, port check, render script, Discourse bootstrap | `./launcher logs app` tail and before-and-after `docker ps -a` comparison |
| 5 | Settings, groups, categories, SMTP, R2 backups, Cloudflare Access | Completed `portal/settings.md` checklist |
| 6 | Startup task installation (operator runs Autologon and the installer), full restart test, backup and restore test, pilot invite of 2 or 3 test accounts | Test results and `startup.log` |
| 7 | `README.md` and all files in `docs/` | Docs for review |
| 8 | All acceptance criteria in 4.6 and 5.10 | Pass or fail list |

---

## 11. Operator Inputs Required
Claude Code requests each input before the phase that needs it. Values go only into `.env` files or admin settings.
- Deployment host WSL distro name, and confirmation that the repository is cloned there (Phase 4a)
- Confirmation that Autologon is configured and BitLocker is on (Phase 6)
- Approved maintenance window for the full restart test (Phase 6)
- GitHub repository URL (Phase 1)
- Tunnel option A, B, or C, plus the tunnel network name (B) or tunnel token (C) (Phase 4b)
- Free host port, Option A only (Phase 4b)
- Admin email addresses (Phase 4b)
- Brevo SMTP login and key (Phase 4b)
- Cloudflare account ID, R2 bucket name, and R2 access keys (Phase 5)
- Leadership forwarding addresses for Email Routing (Phase 3)

---

## 12. Change Log

### From v3.3 to v3.4 (Local Services page)
- Added a Local Services page (`content/services.md`, `data/services.yaml`, Pages CMS editor) with city, school, county, utility, and internet provider links, and a "Local Services" menu item.

### From v3.2 to v3.3 (Windows folder on the development machine)
- The development machine working copy is the Windows folder `C:\Projects\Biddestone`, using native Windows tools. WSL2 is no longer required on the development machine.
- Phase 0 check script changed from `scripts/check-dev.sh` (WSL2) to `scripts/check-dev.ps1` (PowerShell). The WSL and `/mnt/` checks were removed.
- Rule 11 (Linux filesystem only) now applies to the deployment host only. Rule 13 adds the `core.autocrlf` requirement for the Windows working copy.
- Removed the development machine WSL distro name from operator inputs.
- Moved `scripts/` and `windows/` inside the repository root in Section 3.
- `.gitattributes` also sets CRLF for `*.ps1` and marks images and PDFs as binary.
- `.pages.yml` moved from `site/` to the repository root, because Pages CMS reads it only from there.
- Added the `image_alt` news field so every image has alt text.
- Hugo requirement restated as WebP-capable Hugo. Recent releases no longer print "+extended".
- Added `docs/cloudflare-pages.md` for the Phase 3 deployment steps.

### From v3.1 to v3.2 (separate development machine)
- Phase 0 now checks only the development machine, with no Docker checks. It runs as a Bash script inside WSL2.
- Docker Desktop, account, BitLocker, restart policy, and time sync checks moved to new Phase 4a on the deployment host.
- Added a rule that Phases 0 to 3 never run Docker commands, and that the repository moves to the deployment host through GitHub.

### From v3 to v3.1 (Docker Desktop autostart)
- Docker setup fixed to Docker Desktop with the WSL2 backend. The Docker Engine in WSL path was removed.
- Added the unattended restart chain: Docker Desktop starts at sign-in, Sysinternals Autologon signs in, and a logon task verifies containers, locks the screen, and logs the result.
- Added BitLocker and immediate lock as compensations for automatic sign-in.
- Added a rule to stay on the account that owns the existing Docker Desktop data.

### From v2 to v3 (Windows host)
- Host changed from Linux to Windows. Discourse tooling runs inside a WSL2 Ubuntu distro and uses the existing Docker Desktop or WSL Docker Engine.
- Added Phase 0 with read-only Windows host checks.
- Added rules to keep Discourse data off Windows drives, to force LF line endings, and to require approval for any action that restarts WSL or Docker Desktop.
- Port checks use PowerShell, because WSL cannot see Windows listeners.
- Added memory settings through `.wslconfig`, reboot recovery options, Windows Update handling, time sync checks, and virtual disk monitoring.
- Tunnel Option A now covers `cloudflared` as a Windows service.

### From v1 to v2
- Public site moved from hand-written static HTML to Hugo with Pages CMS so board members can edit without code.
- Discourse runs on the existing shared homelab Docker host, with safeguards against affecting other services.
- Tunnel supports three options instead of always creating a new `cloudflared` container.
- Secrets are rendered into `app.yml` by a script, because the launcher does not expand `${VARIABLES}`.
- `allow_new_registrations` stays enabled so invites can be redeemed.
- The Solved plugin hook is added only if Solved is not already bundled.
- `docker_args` is a string, not a list. Auto Minify is removed from Cloudflare steps because Cloudflare retired it.
- Added a Leadership Drafts category, a single combined SPF record, and a pinned `cloudflared` image version.