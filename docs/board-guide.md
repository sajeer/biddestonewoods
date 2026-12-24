# HOA Board Member Guide

Plain-English guide for Biddestone Woods board members (`@leadership`) managing both the **public website (`biddestonewoods.us`)** and the **private Resident Portal (`community.biddestonewoods.us`)** — no coding required.

---

## Part 1 — Editing the Public Website (`biddestonewoods.us`) with Pages CMS

The public website is visible to everyone (visitors, prospective buyers, realtors). **Never publish resident names, phone numbers, email directories, or private HOA financials here.**

### 1. Sign In to Pages CMS
1. Open **[https://app.pagescms.org](https://app.pagescms.org)** and sign in with your GitHub account.
2. Select the private **Biddestone Woods** repository.
3. Choose a working branch (recommended: create/select a preview branch so other board members can review the Cloudflare Pages `*.pages.dev` preview link before merging to `main`, or edit directly on `main` for urgent fixes).

### 2. Common Public Site Tasks
- **Publish a Public News Notice**: Select **Public News & Notices → Add entry**, enter Title, Date, Summary, optional photo, and body text, then Save.
- **Add or Replace Neighborhood Photos**: Open **Media → Gallery Photos** (`site/assets/gallery/`). Upload your `.jpg` or `.png` photos — our build system automatically converts them to WebP and **strips all camera GPS location data** before publishing. Avoid recognizable license plates or house numbers.
- **Update Bylaws / CC&Rs / Guidelines PDFs**:
  1. Upload the new PDF under **Media → Public HOA PDFs** (`site/static/docs/`), keeping each file under **10 MB**.
  2. Update its entry (title, filename, description, updated date) under **Documents & Bylaws List**.
- **Update Buyer & Realtor FAQs**: Edit **Buyer & Realtor FAQ** and save.

### 3. Preview & Publish
- Every Pull Request branch automatically gets a private **Cloudflare Pages preview URL** (`*.pages.dev`) posted in the GitHub Pull Request.
- Once another board member approves the preview, merge the PR into **`main`** — `https://biddestonewoods.us` updates automatically within ~1 minute.

---

## Part 2 — Using the Private Resident Portal (`community.biddestonewoods.us`)

### 1. Publishing a Dual-Channel Newsletter (Web Archive + Email Broadcast)
Every resident is automatically subscribed to **Watching First Post** on the **Newsletters** category:
1. Create a new topic inside **Leadership Drafts** (hidden from residents) so board members can review, edit, and attach photos or PDFs privately.
2. When finalized, click the **pencil icon** next to the topic title and change its category from **Leadership Drafts** → **Newsletters**.
3. Moving the topic into **Newsletters** publishes it permanently at `https://community.biddestonewoods.us/c/newsletters` **and** automatically emails the formatted HTML newsletter to every resident.

> **Brevo Free Email Quota Tip (300 emails/day)**: A full newsletter to ~100 residents sends ~100 emails. Avoid publishing multiple full-neighborhood broadcasts on the same day so resident login codes and Q&A replies always stay well under the 300/day free limit.

### 2. Creating Multi-Photo Galleries (`[grid]`)
In **Leadership Updates** or **Newsletters**, upload multiple photos in the composer and wrap them in `[grid]` tags (or click the **Grid** icon in the composer preview):

```markdown
[grid]
![Spring cleanup 1](upload://...)
![Spring cleanup 2](upload://...)
![Spring cleanup 3](upload://...)
[/grid]
```
Discourse automatically compresses photos, strips EXIF GPS data, and renders a click-to-expand lightbox gallery.

### 3. Running Community Polls
Click the **`+` (Gear / Options) → Build Poll** icon in the post composer:
- **Official 1-Vote-Per-Household Polls**: Under **"Limit voting to these groups"**, select **`household_voters`**. Only the 1 designated voter per lot can cast a ballot; all other residents can still read the poll and join the discussion.
- **Informal Resident Polls** (e.g., social event dates): Leave **"Limit voting to these groups"** blank so every registered adult resident can vote.
- **Best Practices**:
  - Choose **Single Choice**, **Multiple Choice**, **Number Rating**, or **Ranked Choice**.
  - Set **"Show results"** to **When the poll is closed** for sensitive votes so early tallies don't bias later voters.
  - Toggle **Show who voted** off for anonymous ballots, and set an automatic closing date/time.
- **Annual Board Elections (Hybrid Voting)**:
  - Create an anonymous poll in **Neighborhood Polls** restricted to **`household_voters`**, with **Show results → When the poll is closed** and an automatic closing date.
  - Residents who prefer paper or email ballots can submit them to the designated election coordinator. Check off each lot against the 1-vote-per-lot roster so every lot casts at most one ballot (online **or** offline, never both).
- **Automatic Duplicate Voter Alert (`@leadership` Inbox)**:
  - A daily automated check verifies that no Biddestone Lane **Street Number** has more than one active account in `@household_voters`.
  - If a duplicate lot is detected, **Biddestone Woods** sends a private message to **`@leadership`** (and emails board officers) listing the conflicting street number and accounts with a direct link to `/g/household_voters`. Once a voting `@leadership` member (Group Owner of `@household_voters`) or a Portal Admin removes the extra account from `@household_voters`, the alert closes automatically on the next run.

### 4. Answering & Solving Community Q&A
In **Community Q&A**, once an official or helpful answer is posted, click the **Solution (checkmark)** button beneath that reply so future neighbors immediately see the **Accepted Solution** badge at the top of the thread.

### 5. Pre-Authorizing a New Resident's Email (Self-Service — No `/admin` Needed)
Only pre-authorized email addresses can create an account or sign in to `community.biddestonewoods.us`. As a board member in **`@leadership` (Moderator)**, you can authorize a new homeowner or household adult directly from your own profile:

1. Click your profile avatar (top right) → **Profile** → **Invites** (or go directly to `https://community.biddestonewoods.us/my/invited`).
2. Click **Invite**.
3. Under **Restrict to** (Email address), **always enter the resident's exact email address** so the invite is locked strictly to that email (never send an unrestricted link).
4. Under **Add to groups**, select **`residents`** — and also select **`household_voters`** **only** if this person is the single designated voter for their lot.
5. Click **Save and Send Email Invite**.

When the resident clicks their invite link (or signs in for the first time), Discourse automatically requires them to enter their **Street Number** (on Biddestone Lane) and **Contact Phone Number** before accessing the portal. Those two fields are visible **only to HOA board members and admins** — never to other neighbors.

### 6. Resident Move-Out, Rentals & Lot Transfers
All board members (`@leadership`) are **Group Owners** of `@residents` so you can revoke neighborhood access immediately in the Web UI without needing `/admin`. *(To preserve 1-vote-per-lot, Group Ownership on `@household_voters` is granted only to `@leadership` members who are themselves their lot's designated voter; if you do not see a **Remove** button on `/g/household_voters`, ask another voting board member or a Portal Admin.)*

1. **Immediate Board Cutoff (Web UI):**
   - Go to **Groups → Residents** (`https://community.biddestonewoods.us/g/residents`) and click **Remove** next to each departing resident's account (check for spouses/partners at the same address).
   - If the home was **sold**, a voting board member (or Portal Admin) also goes to **Groups → Household Voters** (`https://community.biddestonewoods.us/g/household_voters`) and removes the departing owner.
   - **Rental Properties:** Keep the **property owner** in `household_voters` (voting rights belong to the lot owner; they may optionally remain in `residents`). Assign **tenants** to `residents` only, and remove tenants from `residents` when their lease ends.
2. **Silent Final Account Lock & PII Cleanup (Portal Admin):**
   - Let a Portal Admin know the departing street number/email (or simply that you removed them from `@residents`). The admin runs `portal/scripts/offboard-resident.rb` (`STREET_NUMBER=...`, `EMAIL=...`, or `SYNC_REMOVED=1`) to silently hard-lock the account (no harsh "suspended" email sent, past Q&A posts preserved under their name, private Street Number & Phone cleared, pending invites canceled, and passwordless email-code re-login blocked).
3. **Invite the Incoming Household:**
   - Use **Profile → Invites** (`/my/invited`) to send email-bound invites to the new homeowner(s), assigning `residents` to each adult and `household_voters` to **exactly 1 account per lot**. *(After the initial neighborhood launch, Discourse is the sole authoritative resident roster — do not keep reusing old CSV files.)*

### 7. Annual Board Leadership Transition (After Elections)
Technical **Portal Admins** (2 maintainers on Cloudflare Access `/admin*`, R2/OpenTofu secrets, and the shared HOA vault) are separate from elected Board Officers, so annual elections never require rotating server secrets unless an Admin steps down.

Follow this checklist for a smooth **1–2 week overlap** after each annual election:

1. **Step 1 — Add Incoming Officers (Right After Election):**
   - Ensure each newly elected officer already has a Discourse account (invite them first if needed).
   - Ask a Portal Admin to run `portal/scripts/rotate-leadership.rb` with `ADD_EMAILS="..."` — this grants `@leadership`, Group Owner on `@residents`/`@household_voters`, and Discourse Moderator status so incoming officers can access **Leadership Drafts** and collaborate with outgoing officers during the handoff window.
2. **Step 2 — Update Official Role-Based Emails (`president@`, `secretary@`, `treasurer@`, `board@`):**
   - Portal Admin adds the incoming officer's personal email to Cloudflare Email Routing; the incoming officer clicks **Verify email address** in Cloudflare's confirmation email.
   - Portal Admin updates `infra/cloudflare/terraform.tfvars` and runs `tofu apply` to switch `president@`, `secretary@`, `treasurer@`, and `board@biddestonewoods.us` (forwarded to the designated officer).
   - Keep important board records, minutes, and templates in **Leadership Drafts** / **Leadership Updates** so institutional memory never leaves with a personal inbox.
3. **Step 3 — Public Website Editing Access (Opt-In Only):**
   - If an outgoing officer had GitHub / Pages CMS (`app.pagescms.org`) collaborator access to edit `biddestonewoods.us`, revoke their repository collaborator invite.
   - Invite any incoming officer who wants to edit the public website.
4. **Step 4 — Complete Handoff (After 1–2 Week Overlap):**
   - Portal Admin runs `portal/scripts/rotate-leadership.rb` with `REMOVE_EMAILS="..."` — this removes outgoing officers from `@leadership`, revokes Group Ownership and Moderator status, and **keeps them in `@residents` / `@household_voters`** as regular neighbors.
   - Publish a brief transition post in **Leadership Updates** introducing the new board officers.
