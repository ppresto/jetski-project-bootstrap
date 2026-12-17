# Project Bootstrap Template

A clean starter workspace you can point your AI assistant at to set up any new project in seconds — with safe version control, fast checks, secret protection, and plain-English guardrails built in.

## What You Get Out of the Box

- **One-command safe save (`scripts/commit.sh`):** Saves your work in a clean checkpoint, verifies nothing is broken or leaked before uploading to GitHub, and cleans up after itself so your main version stays safe.
- **One-command undo (`scripts/rollback.sh`):** Undoes your last 1 to 4 saves cleanly if anything goes wrong, without losing your history.
- **Fast, high-value checks only (`scripts/validate.sh`):** Runs automatically before every save in under 2 seconds. We keep checks simple and high-value (broken scripts, accidentally leaked passwords or keys, broken rule files) — never slow or noisy test suites.
- **Built-in guardrails (`AGENTS.md`):** Keeps your AI assistant predictable and safe for non-developers and engineers alike:
  - Asks before creating any new file or folder.
  - Shares a short plan before big edits (more than 2 files).
  - Summarizes changes in plain English and waits for your OK before saving.
  - Confirms before any destructive command (deletes, cloud changes, overwrites).
  - Stops and explains errors in plain English instead of hacking workarounds.
  - Asks before installing new tools or packages, and never edits its own safety rules without your OK.
- **Secrets stay outside your repo (`.gitignore` + `~/.config/<project>/`):** Automatically blocks `.env` files, keys, and credentials from ever reaching GitHub. Store real credentials in a private folder in your home directory (`~/.config/<project-name>/.env`), completely outside the project folder.

---

## How to Use This Repo (Start Here)

Open a newly created empty folder in your workspace and tell your AI assistant:

```text
Set up my workspace using <paste-this-repo-URL>
```

---

## Setup Plan (For Your AI Assistant)

Follow these steps in order whenever a user points you at this repository to set up a workspace. Never hardcode personal usernames, emails, or environment-specific paths — detect everything dynamically.

### Step 0: Quick Pre-Flight Check (Stop If Auth Is Missing)

Check that Git and the GitHub CLI (`gh`) are ready on the user's machine:

```bash
export PATH="$HOME/.local/bin:$PATH"
git --version
git config user.name
git config user.email
command -v gh
gh auth status
gh api user --jq '{login, name}'
```

- If `git user.name`, `git user.email`, `gh`, or `gh auth status` fails, **stop** and walk the user through the one-time manual setup in [BOOTSTRAP_PLAN.md](BOOTSTRAP_PLAN.md#phase-0-pre-flight--manual-auth-setup-stop-and-check-gate). Never run browser logins or SSH key uploads on the user's behalf.
- Do not block if global `init.defaultBranch` is unset — `git init -b main` handles it.

### Step 1: Confirm Defaults (Keep It Fast)

- **Template source (`<template-owner>/<template-repo>`):** Read this from the GitHub URL the user gave you.
- **User's GitHub login (`GH_USER`):** Detect via `gh api user --jq .login`.
- **New repo name (`REPO`):** Default to the current open folder name (`basename "$PWD"`). Only ask if the user has not opened a project folder yet or wants a different name.
- **Visibility:** Default to `private` unless the user asks for `public`.

### Step 2: Pull Starter Files From This Template (~10 Seconds)

**If the user already opened an empty folder in their workspace (most common):**

```bash
export PATH="$HOME/.local/bin:$PATH"
GH_USER="$(gh api user --jq .login)"
REPO="$(basename "$PWD")"
TEMPLATE="<template-owner>/<template-repo>"

gh repo create "${GH_USER}/${REPO}" --template "${TEMPLATE}" --private
git init -b main
git remote add origin "https://github.com/${GH_USER}/${REPO}.git"
for i in 1 2 3 4 5; do git fetch -q origin main && break; sleep 1; done
git checkout -B main origin/main
printf '#!/usr/bin/env bash\nexec bash scripts/validate.sh\n' > .git/hooks/pre-commit
chmod +x .git/hooks/pre-commit
bash scripts/validate.sh
```

**If creating a brand-new folder from scratch:**

```bash
gh repo create "${GH_USER}/${REPO}" --template "<template-owner>/<template-repo>" --private --clone
```

*(Change `--private` to `--public` if requested. If working offline without GitHub template access, follow the standalone file-creation steps in [BOOTSTRAP_PLAN.md](BOOTSTRAP_PLAN.md).)*

### Step 3: Manage Credentials Outside the Repo (When Needed)

Never store passwords, API keys, tokens, or `.env` files inside the project folder. If the project needs credentials:

1. Create a private folder in the user's home directory, outside Git:
   ```bash
   mkdir -p "$HOME/.config/${REPO}"
   chmod 700 "$HOME/.config/${REPO}"
   touch "$HOME/.config/${REPO}/.env"
   chmod 600 "$HOME/.config/${REPO}/.env"
   ```
2. Load values in scripts from `$HOME/.config/${REPO}/.env` at runtime.
3. Optionally commit a placeholder-only `.env.example` inside the repo (variable names only, zero real values). `.gitignore` and `scripts/validate.sh` act as backup safety nets if a secret ever slips into the folder.

### Step 4: Verify & Hand Off

1. Confirm `bash scripts/validate.sh` passed in under 2 seconds.
2. Ask the user if they want to customize `README.md` for their new project and run one quick save (`bash scripts/commit.sh "docs: initialize project"`) to confirm everything works end-to-end.

---

## Everyday Commands

| What you want to do | Command |
|---|---|
| Run quick safety checks (<2s) | `bash scripts/validate.sh` |
| Install generic global Jetski configs (from this repo) | `bash scripts/install-global.sh` |
| Save your work safely to GitHub | `bash scripts/commit.sh "feat: short description of change"` |
| Back up work-in-progress without updating main | `bash scripts/commit.sh "wip: short description" --no-merge` |
| See your recent saves | `bash scripts/rollback.sh --list` |
| Undo the last 1–4 saves | `bash scripts/rollback.sh 1` |

For first-time Git/GitHub login help, SSH setup, optional writing-style rules, or offline setup, see [BOOTSTRAP_PLAN.md](BOOTSTRAP_PLAN.md).

---

## Global Jetski Configs & Machine Recovery

This template repo also stores generic, shareable global Jetski configs under `jetski-global/` (the weekly chat cleanup sidecar, the Google Chat sidecar template, and starter `write-like-me`, `shipping-workflow`, and `project-bootstrap` rules/skills). On a new or freshly wiped machine, run `bash scripts/install-global.sh` from your local `~/Projects/jetski-project-bootstrap` clone.

- **Symlink direction:** Real files always live inside this Git repository, and `~/.gemini/config/` holds symlinks pointing into the repo. The two templated `sidecar.json` files (`weekly-jetski-cleanup` and `google_chat`) are rendered locally from `sidecar.json.tmpl` because they require machine-specific paths or private IDs.
- **Install-if-missing default:** Running `bash scripts/install-global.sh` skips any file or symlink that already exists, so it never overwrites custom rules or skills. Pass `--force` to back up existing targets to `~/.gemini/config/.backup/<ts>/` (mode `700`) before replacing them.
- **Google Chat sidecar credentials:** To render `sidecars/google_chat/sidecar.json`, copy `jetski-global/.env.example` to `~/.config/jetski-project-bootstrap/.env` (mode `600`, outside Git) and set `JETSKI_GCHAT_PROJECT_NUMBER` and `JETSKI_GCHAT_PUBSUB_SUBSCRIPTION` (plus optional `JETSKI_GCHAT_COMMAND`). If either required variable is missing, the installer skips `google_chat` without replacing any existing file.
- **Newly templated project repos:** In Step 4 when initializing a new project from this template, delete `BOOTSTRAP_PLAN.md`, `jetski-global/`, and `scripts/install-global.sh` before your first commit so the new repo keeps the clean 6-file footprint.

---

## Optional Cloudtop Stability Helpers

If you work on a Google Cloudtop, [BOOTSTRAP_PLAN.md](BOOTSTRAP_PLAN.md#optional-cloudtop-shell-setup-gcert7--jetski) includes three optional `~/.bashrc` helpers that keep your session healthy after reboots:

- **SSH auto-recovery (runs automatically on login):** Checks your certificate status when you connect over SSH. If your cert expired or the machine rebooted, it refreshes your 7-day cert and starts Jetski Web for you—and if your cert is still good, it silently starts Jetski Web if it stopped.
- **`gcert7` (manual alias):** Lets you manually refresh your 7-day LOAS2 cert, start `jetski-hub.service`, and check Jetski Web status with one command anytime.
- **`jetski` (manual function):** A shortcut for managing Jetski Web (`jetski status`, `jetski restart`, `jetski logs`, `jetski update`) that also checks your cert first.
