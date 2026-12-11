# Biddestone Woods Web Presence

The full specification is in [SPEC.md](SPEC.md). Read it before making changes. If this file and SPEC.md disagree, SPEC.md wins.

## Machines
- **Development machine (Phases 0 to 3):** Windows folder `C:\Projects\Biddestone`, native Windows tools (Git for Windows, Hugo extended, PowerShell). No Docker. Never run `docker`, `launcher`, or Docker Desktop commands here.
- **Deployment host (Phases 4a to 8):** Windows with Docker Desktop (WSL2 backend). Working copy at `~/biddestone-woods` inside WSL2 Ubuntu. Discourse at `/var/discourse` inside WSL2.

## Ground rules (summary of SPEC.md Section 2)
1. Work phase by phase (SPEC.md Section 10). Stop at the end of each phase, report results, and wait for approval.
2. Never commit secrets. Use git-ignored `.env` files and placeholder `.env.example` files.
3. Do not install, upgrade, or reconfigure Docker Desktop, and do not install Docker inside WSL2.
4. Never run `./launcher cleanup` or any `docker ... prune` command.
5. Never touch containers, networks, or volumes outside this project. Compare `docker ps -a` and `docker network ls` against the Phase 4a baseline after each later phase.
6. Check ports on Windows with `Get-NetTCPConnection -LocalPort <port> -State Listen`. Bind only to `127.0.0.1`.
7. Ask before any `sudo` command that SPEC.md does not list.
8. If a Discourse setting or variable named in SPEC.md does not exist, stop and report it. Do not guess.
9. Use placeholders for all personal data. No resident names, addresses, emails, or phone numbers in the repository.
10. Secrets reach `app.yml` only through `portal/render-app-yml.sh`.
11. On the deployment host, keep `/var/discourse` and the working copy in the Linux filesystem, never under `/mnt/c`.
12. Never run `wsl --shutdown`, `wsl --terminate`, restart Docker Desktop, or change `.wslconfig` without explicit approval.
13. LF line endings for scripts, YAML, Markdown, and TOML (`.gitattributes` enforces this). This repository sets `core.autocrlf=input`. PowerShell scripts use CRLF.

## Common commands (development machine)
- Build the public site: `hugo --minify --source site`
- Preview locally: `hugo server --source site`
- Check line endings: `git ls-files --eol`
