# Discourse Admin Settings Checklist (`community.biddestonewoods.us`)

Apply these settings after bootstrapping Discourse (`https://community.biddestonewoods.us`) and verifying Cloudflare Access One-Time PIN protects `/admin*`.

> **Verify before guessing**: If any setting name differs slightly in your installed Discourse version, check the Admin Settings search box and record the exact name before proceeding.

---

## 1. Login, Privacy & Security (`/admin/site_settings/category/login` & `/security`)

| Setting | Target Value | Notes |
| :--- | :--- | :--- |
| `login_required` | `true` | Unauthenticated visitors see only the Biddestone Woods login page. |
| `invite_only` | `true` | Blocks all public sign-ups; only admin-invited addresses can join. |
| `allow_new_registrations` | **`true`** | **Must stay `true`** so pre-authorized email invites can be redeemed (`invite_only` blocks public registration). |
| `email_editable` | **`false`** | Prevents residents from swapping their account email to an unapproved email address. |
| `enable_local_logins_via_email` | `true` | Enables passwordless email login code / magic-link sign-in. Do **not** add Google/Apple/Facebook OIDC. |
| `must_approve_users` | `false` | Pre-authorized invited emails are pre-approved. |
| `invite_allowed_groups` | `1\|2\|<leadership_id>` | Restricts invite creation strictly to Admins, Moderators, and `@leadership` (removes Trust Level 2). |
| `max_invites_per_day` | `0` (for non-staff) | Prevents residents from inviting outsiders. |
| `invite_link_max_redemptions_limit` | `1` | Single-use defense-in-depth (`invite_link_max_redemptions_limit_users = 1`); always send email-bound invites. |
| `hide_user_profiles_from_public` | `true` | Extra privacy defense-in-depth. |
| `allow_index_in_robots_txt` | `false` | Prevents search engines from indexing the private portal. |
| `strip_image_metadata` | `true` | Strips EXIF GPS coordinates from uploaded photos. |

> **Passwordless verification**: Confirm whether password login can be hidden while email link/code login remains enabled in your installed Discourse release. If both appear, instruct residents in the welcome post to use **Log in with Email**.

---

## 2. Media, Galleries & Polls (`/admin/site_settings`)

| Setting | Target Value | Notes |
| :--- | :--- | :--- |
| `max_image_size_kb` | `10240` | Supports high-res phone photos up to 10 MB. |
| `authorized_extensions` | Include `jpg\|jpeg\|png\|gif\|heic\|webp\|pdf` | Allows neighborhood photos and newsletter PDF attachments. |
| `poll_enabled` | `true` | Supports Single Choice, Multiple Choice, Number Rating, and Ranked Choice polls. |
| Solved plugin (`solved_enabled`) | `true` | Bundled in Discourse core; enable Solved per category on **Community Q&A**. |

---

## 3. Daily Offsite Backups (`/admin/site_settings/category/backups`)

| Setting | Target Value | Notes |
| :--- | :--- | :--- |
| `backup_frequency` | `1` | Automated daily backup. |
| `maximum_backups` | `14` | Retains 14 rolling daily snapshots in Cloudflare R2 (~10 GB free tier). |
| `backup_with_uploads` | `true` | Includes both PostgreSQL dump and uploaded photos/PDFs in each `.tar.gz`. |
| `allow_restore` | `false` (enable only during restore drill/DR) | Keep disabled during normal operation. |

Confirm admin email notifications are enabled so admins receive an alert if a daily R2 backup ever fails.

---

## 4. Custom Groups (`/g`) & Required First-Login Profile Fields — Create BEFORE Bulk Invites

Create these custom groups before uploading `portal/invites.local.csv`:

| Group Name | Members | Visibility / Mention / Message | Notes |
| :--- | :--- | :--- | :--- |
| `leadership` | 3–7 HOA board members | Visible to logged-in users; mentionable & messageable by all signed-in residents | Also grant **Moderator** role; added to `accept_all_solutions_allowed_groups`; can authorize resident emails from `/my/invited`. |
| `household_voters` | **Exactly 1 designated adult per lot (~30 accounts)** | Group visible to logged-in users; roster & mentions/messages **staff-only** | Used in Poll Builder **"Limit voting to these groups"** for official 1-vote-per-household ballots. |
| `residents` | All verified resident accounts (~60–100 accounts) | Visible to members; mentions/messages **staff-only** (prevents mass-pinging all neighbors) | Grants read/reply/Q&A/Events/Alerts access cleanly across community categories. |

### Required First-Login Profile Fields (`/admin/customize/user_fields`)

Create these two native `UserField`s with `requirement = for_all_users`, `show_on_signup = true`, `editable = true`, and **Board/Staff-only privacy** (`show_on_profile = false`, `show_on_user_card = false`, `searchable = false`):

| Field Name | Type | Enforcement | Privacy |
| :--- | :--- | :--- | :--- |
| **Street Address** | Text | Required on invite redemption and on first login (`redirect_to_profile_if_required`) | Board/Staff only |
| **Contact Phone Number** | Text | Required on invite redemption and on first login (`redirect_to_profile_if_required`) | Board/Staff only |

---

## 5. Categories — Create & Lock Permissions

| Category | Create Topics | Reply | Special Configuration |
| :--- | :--- | :--- | :--- |
| **Leadership Updates** | `leadership` | `residents` (toggleable per post) | Official notices, maintenance schedules, event recaps with `[grid]` galleries. |
| **Newsletters** | `leadership` | `leadership` (or `residents` for feedback) | Dual-channel archive at `/c/newsletters` + automatic email broadcast. |
| **Community Q&A** | `residents` | `residents` & `leadership` | Enable **Allow topic owner and staff to mark a reply as the solution** (Solved). |
| **Neighborhood Polls** | `leadership` | `residents` | Official and informal community polls. |
| **Leadership Drafts** | `leadership` | `leadership` | **Private** — remove `everyone` and `residents` permissions so only `leadership` can see it. |

Hide or archive unused default categories (**Staff**, **Lounge**, **Uncategorized**) from resident view.

---

## 6. Dual-Channel Newsletters & Email Digests

Set these **before** sending bulk invites (if residents already exist, apply to existing users when prompted):

| Setting | Target Value | Notes |
| :--- | :--- | :--- |
| `default_categories_watching_first_post` | `Newsletters` *(optional: `Leadership Updates`)* | Auto-emails full HTML topic to every resident when published/moved from `Leadership Drafts`. |
| `default_email_digest_frequency` | `weekly` | Sends weekly Activity Summary to residents who haven't visited recently. |

> **Brevo Free Quota Caution (300 emails/day)**: Broadcasting to ~100 resident accounts uses ~100 emails per post. If you also enable `default_categories_watching_first_post` on **Leadership Updates**, avoid publishing both a Newsletter and a Leadership Update on the same day so daily login codes and Q&A replies stay comfortably under 300 emails/day.

---

## 7. Verification Checklist (Pass/Fail)

- [ ] `https://community.biddestonewoods.us` loads over HTTPS; logged-out visitors see only `/login`.
- [ ] `https://community.biddestonewoods.us/admin` prompts for Cloudflare Access One-Time PIN; non-admin email is blocked.
- [ ] Admin logs (`/admin/logs/staff_action_logs` or user IP) display real visitor IPs, not Cloudflare edge IPs.
- [ ] Test resident redeems invite without password, cannot view `Leadership Drafts`, and cannot create topics in `Leadership Updates`.
- [ ] Test newsletter moved from `Leadership Drafts` → `Newsletters` with 3 photos arrives by email within 5 minutes; downloaded photos have zero EXIF GPS.
- [ ] Poll restricted to `household_voters` blocks a non-voter resident from voting.
- [ ] Q&A reply can be marked as **Solved**.
- [ ] Manual backup succeeds, appears in Cloudflare R2, and passes the pre-launch restore drill.
