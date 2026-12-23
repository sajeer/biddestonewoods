# Cloudflare Edge Security, Access OTP & Monitoring (`community.biddestonewoods.us`)

This guide configures edge protection for `/admin*`, Discourse-compatible Cloudflare settings, and **$0/month** downtime alerting.

---

## 1. Cloudflare Compatibility Configuration Rule

Discourse's Ember.js frontend breaks if Cloudflare rewrites its JavaScript or obfuscates email strings inside JSON responses.

> **Note**: Cloudflare retired **Auto Minify** in August 2024; you do not need to look for or configure Auto Minify.

Create a **Configuration Rule** scoped strictly to the Discourse subdomain:
1. Open **Cloudflare Dashboard → `biddestonewoods.us` → Rules → Configuration Rules → Create rule**.
2. **Rule name**: `Discourse Compatibility (community.biddestonewoods.us)`
3. **When incoming requests match**: Custom filter → `Hostname` `equals` `community.biddestonewoods.us`
4. **Settings**:
   - **Rocket Loader**: **Off**
   - **Email Obfuscation**: **Off**
5. Deploy the rule.

---

## 2. Protect `/admin*` with Cloudflare Access One-Time PIN

Block all unauthorized requests to Discourse's admin area at the Cloudflare edge before they ever reach your tunnel or home server:

1. Open **Cloudflare Zero Trust → Access → Applications → Add an application → Self-hosted**.
2. **Application name**: `Biddestone Woods Portal Admin`
3. **Application domain**:
   - **Subdomain**: `community`
   - **Domain**: `biddestonewoods.us`
   - **Path**: `admin*` (covers `/admin`, `/admin/users`, `/admin/backups`, `/admin/upgrade`, and `/admin/...` JSON endpoints)
   - > **Do NOT protect any other path.** Residents must reach `https://community.biddestonewoods.us/login` directly without passing through Cloudflare Access.
4. **Policy**:
   - **Policy name**: `HOA Portal Admins`
   - **Action**: `Allow`
   - **Include → Emails**: list **at least 2 HOA admin email addresses** (primary + backup maintainer; free plan covers up to 50 users).
5. **Authentication**: Enable **One-Time PIN** (Cloudflare emails admin login codes from `noreply@notify.cloudflare.com` at $0/month; zero OIDC apps required).
6. Save the application.

### Access Acceptance Tests
- [ ] Opening `https://community.biddestonewoods.us/admin` in an incognito window prompts for Cloudflare Access OTP.
- [ ] Entering a non-admin email does **not** grant access.
- [ ] Entering an authorized admin email + emailed PIN loads `/admin` and all `/admin/...` JSON tabs (Settings, Users, Backups, Upgrade) cleanly.
- [ ] A regular resident session loads `/`, `/c/newsletters`, Q&A, and polls without ever seeing a Cloudflare Access screen.

---

## 3. Monitoring & Downtime Alerts ($0/Month)

### 3.1 Cloudflare Tunnel Health Alerts (Built-In, Free)
1. Open **Cloudflare Dashboard → Notifications → Add**.
2. Select **Tunnel Health** (under Cloudflare Zero Trust / Tunnels).
3. Select your `biddestone-portal` tunnel and add **both** HOA admin email addresses as recipients.
4. Cloudflare will immediately email admins if the Windows host reboots without reconnecting or if `biddestone_tunnel` goes offline.

### 3.2 External HTTP Uptime Monitor (Optional, Free)
Configure a free external uptime monitor (e.g., [UptimeRobot](https://uptimerobot.com/)) polling every 5 minutes on both tiers:
- **Public Site**: `https://biddestonewoods.us` (expects HTTP `200`).
- **Private Portal**: `https://community.biddestonewoods.us/login` (expects HTTP `200` even with `login_required: true`, avoiding false alerts from `/` redirecting `302` → `/login`).
