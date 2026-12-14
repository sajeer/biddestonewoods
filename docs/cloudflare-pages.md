# Public Site Deployment (Cloudflare Pages)

Operator checklist for publishing `https://biddestonewoods.us` (SPEC.md Section 4.5). Everything here is free-tier. Values in `<angle brackets>` are placeholders.

## Prerequisites
- [ ] The domain `biddestonewoods.us` is added to the Cloudflare account and uses Cloudflare nameservers.
- [ ] The repository is pushed to GitHub at `<github-repository-url>`, with the site on branch `main`.
- [ ] A local build passes: `hugo --minify --source site` reports no warnings or errors.

## 1. Create the Pages project
1. In the Cloudflare dashboard, open **Workers & Pages**, choose **Create**, then the **Pages** tab, then **Connect to Git**.
2. Authorize the Cloudflare Pages GitHub app for `<github-repository-url>` only, not for all repositories.
3. Select the repository and set:

   | Setting | Value |
   |---|---|
   | Project name | `biddestonewoods` |
   | Production branch | `main` |
   | Framework preset | `None` |
   | Build command | `hugo --minify --source site` |
   | Build output directory | `site/public` |
   | Root directory | *(leave empty)* |

4. Under **Environment variables** (after creation: **Settings**, then **Variables and Secrets**), add a plain-text variable `HUGO_VERSION` = `0.171.2` for **both** Production and Preview. Without it, Cloudflare uses its default Hugo (0.147.7 in build image v3), which cannot build this site. Keep the value in step with the Hugo version used locally (`hugo version`). The Hugo version can only be set here, not in a repository file.
5. Choose **Save and Deploy**. The first build should finish in under a minute. Open the `*.pages.dev` preview URL and check every page.

## 2. Custom domain and `www` redirect
1. In the Pages project, open **Custom domains**, choose **Set up a custom domain**, and enter `biddestonewoods.us`. Cloudflare creates the DNS record and certificate.
2. In **DNS**, add a proxied record for `www` (for example `AAAA www 100::`, Proxy status: Proxied). It only needs to exist so the redirect rule can match.
3. In **Rules**, create a **Redirect Rule** using the **Redirect from WWW to root** template:
   - When incoming requests match: hostname equals `www.biddestonewoods.us`
   - Then: dynamic redirect to `concat("https://biddestonewoods.us", http.request.uri.path)`, status `301`, preserve query string.
4. Under **SSL/TLS**, set the encryption mode to **Full (strict)** and enable **Always Use HTTPS**.

## 3. Verify security headers
`site/static/_headers` is published to the site root and applied by Pages. Check with PowerShell:

```powershell
curl.exe -sI https://biddestonewoods.us/ | Select-String "strict-transport|content-security|nosniff|referrer-policy"
```

All four headers must appear. If Cloudflare Web Analytics is added later, its script domain must be added to `script-src` and `connect-src` in `_headers`.

## 4. Pages CMS (browser editing for board members)
1. A maintainer opens `https://app.pagescms.org`, signs in with GitHub, and installs the Pages CMS GitHub app on `<github-repository-url>` only.
2. Pages CMS reads `.pages.yml` from the repository root on `main`.
3. Add each board editor as a GitHub collaborator with **Write** access, or invite them by email from Pages CMS settings.
4. Test: create a draft news post, publish it (`Draft` unchecked), and confirm that it appears on the live site after the automatic build (SPEC.md 4.6).

## 5. Limits to watch
- Pages Free: 20,000 files per deployment and 25 MiB per file. The build warns when a PDF is over 10 MB.
- 500 builds per month on the Free plan. Each Pages CMS save is one commit and one build.

## Troubleshooting
| Symptom | Cause and fix |
|---|---|
| Build fails with "Photo privacy check failed" | A JPEG was added to `site/static` or `site/content`. Move it to `site/assets/gallery`. |
| Build fails with "Missing alt text" | A gallery photo or news image has no description. Add it in Pages CMS. |
| Build fails with "Document file not found" | `site/data/documents.yaml` lists a PDF that is not in `site/static/docs`. |
| Build log shows `hugo v0.147.7` and errors such as `can't evaluate field RawSummary` or "not compatible with this Hugo version" | `HUGO_VERSION` is missing, misspelled, or set only for the other environment (Production or Preview). Set it to `0.171.2` under **Settings**, **Variables and Secrets**, then open **Deployments** and choose **Retry deployment**. A new variable applies only to new builds. |
