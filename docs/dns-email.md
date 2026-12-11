# Email and DNS

Operator checklist for email on `biddestonewoods.us` (SPEC.md Section 6). All values in `<angle brackets>` are placeholders until the operator supplies them. Do not commit real personal email addresses to this repository.

| Direction | Service | Purpose |
|---|---|---|
| Inbound | Cloudflare Email Routing | Forwards `board@biddestonewoods.us` to leadership mailboxes |
| Outbound | Brevo SMTP relay, port 587 | Portal invites, login emails, notifications, newsletters |
| Fallback outbound | Resend SMTP | Only if Brevo is unavailable. Check current Resend limits before switching. |

## 1. Inbound: Cloudflare Email Routing (Phase 3)
1. In the Cloudflare dashboard, open the `biddestonewoods.us` zone, then **Email**, then **Email Routing**, and choose **Get started** or **Enable**.
2. Let Cloudflare add its required records: three `MX` records and an SPF `TXT` record. Section 3 below merges the SPF record with Brevo's.
3. Under **Destination addresses**, add each leadership forwarding address: `<leadership-address-1>`, `<leadership-address-2>`, and so on. Each recipient must click the verification link Cloudflare sends.
4. Under **Routing rules**, create a custom address:
   - `board@biddestonewoods.us`: action **Send to an email**, destination: the verified leadership addresses. Email Routing sends each rule to one destination. To reach several people, either point the rule to a shared leadership mailbox or Google Group, or create one Email Worker rule that forwards to each address.
5. Optional: create `dmarc-reports@biddestonewoods.us`, forwarding to the maintainer, to receive DMARC reports (Section 4).
6. Leave the **Catch-all** rule set to **Drop**.
7. Test: send a message from an outside account to `board@biddestonewoods.us` and confirm that it arrives.

## 2. Outbound: Brevo (Phase 4b)
1. Create a free Brevo account for the HOA (300 emails per day).
2. Under **Senders, Domains & Dedicated IPs**, add the domain `biddestonewoods.us` and choose to authenticate it. Brevo shows the exact DNS records to add: a Brevo verification code `TXT`, DKIM records, and its DMARC recommendation.
3. Add the sender `noreply@biddestonewoods.us`.
4. Under **SMTP & API**, create an SMTP key. Store the SMTP login and key in the operator's password manager. They go only into `portal/.env` as `SMTP_USER` and `SMTP_PASSWORD`, never into the repository.

## 3. DNS records

| Type | Name | Value | Notes |
|---|---|---|---|
| `MX` (x3) | `@` | Added by Email Routing | Do not edit by hand |
| `TXT` (SPF) | `@` | `v=spf1 include:_spf.mx.cloudflare.net include:<brevo-spf-include> ~all` | **Exactly one** SPF record. Replace the record Email Routing created with this combined record. Use the include value shown by Brevo (currently `spf.brevo.com`). |
| `TXT` | `@` | `brevo-code:<brevo-verification-code>` | From Brevo domain authentication |
| `CNAME` or `TXT` (DKIM) | `<brevo-dkim-selector>._domainkey` | `<brevo-dkim-value>` | Copy exactly from Brevo. Set Proxy status to **DNS only**. |
| `TXT` (DMARC) | `_dmarc` | `v=DMARC1; p=none; rua=mailto:dmarc-reports@biddestonewoods.us` | Start at `p=none` |

Two SPF records on the same name cause SPF failures for all mail. Check with:

```powershell
Resolve-DnsName -Type TXT biddestonewoods.us | Where-Object { $_.Strings -match "v=spf1" }
```

The command must return exactly one record.

## 4. DMARC rollout
1. Start with `p=none` and collect reports for two weeks. Cloudflare's free **DMARC Management** (under **Email**) can receive and summarize reports instead of a mailbox.
2. If all legitimate mail (Brevo, forwarded `board@` mail) passes SPF or DKIM, change the policy to `p=quarantine`.
3. Record the date of each change in `docs/runbook.md`.

## 5. Capacity
Brevo Free allows 300 emails per day. One newsletter to 100 residents plus invites, login emails, and notifications must stay under this limit (SPEC.md 5.9). Avoid sending a newsletter on the same day as a bulk invite.
