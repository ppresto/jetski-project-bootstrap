---
name: project-bootstrap
description: >-
  Bootstrap any new local workspace or project from the GitHub template
  jetski-project-bootstrap using one consistent project name for the
  local folder, GitHub repository, README title, and external secrets folder.
  Use whenever the user creates, starts, initializes, or opens a brand-new empty
  workspace or project.
---

# Project Bootstrap (`<template-owner>/jetski-project-bootstrap`)

Standard workflow for bootstrapping every new workspace or project from `<template-owner>/jetski-project-bootstrap` (resolved from the local `~/Projects/jetski-project-bootstrap` `origin` remote or the URL the user provides).

## Core Invariant: One Consistent `name`

Every new project must get a single `name` used consistently everywhere:

- **Project name (`README.md` title):** `<name>`
- **Local folder:** `~/Projects/<name>` (or the already-open empty folder when its name matches `<name>`)
- **GitHub repository:** `<gh-user>/<name>` (created from template `<template-owner>/jetski-project-bootstrap`)
- **External secrets folder (only if needed):** `~/.config/<name>/.env`

## When to Trigger (and When Not To)

- **Trigger:** Anytime the user asks to create, start, or set up a new workspace/project, OR opens a brand-new empty folder (no `.git`, no files) outside `/google/src/` and `/google/cog/`.
- **Do not trigger:** Existing populated repositories, google3 CitC/Cog workspaces, or `jetski-project-bootstrap` itself.

## Step 1: Confirm `name` and Defaults

1. **Resolve `<name>`:**
   - If the user already gave a name, validate it as a clean repo/folder slug (`lowercase`, letters, numbers, `-`, `_`). If it contains spaces or uppercase letters, propose a kebab-case slug and confirm.
   - If the user already opened an empty folder and did not state a name, propose `basename "$PWD"` as `<name>` and confirm.
   - If the user is in another workspace and did not state a name, ask them for `<name>` first.
   - If an already-open empty folder has a different name than `<name>`, ask whether to create `~/Projects/<name>` instead or use the current folder name so folder, project, and repo names stay aligned.
2. **Confirm defaults in one short question (only ask for missing values):**
   - **Name:** `<name>`
   - **Visibility:** `private` (default) or `public`
   - **Optional 1-sentence description** for `README.md` and the GitHub repo description
3. **Collision check (read-only):**
   - Check that `<gh-user>/<name>` does not already exist (`gh repo view "${GH_USER}/${NAME}"`).
   - If creating `~/Projects/<name>`, check that the folder does not already contain files.
   - If either exists, stop and ask the user whether to pick another name or connect to the existing repo.

## Step 2: Pre-Flight Auth Check (Stop If Missing)

Put `$HOME/.local/bin` on `PATH` because `gh` often lives there on Linux workstations:

```bash
export PATH="$HOME/.local/bin:$PATH"
git config --get user.name
git config --get user.email
gh auth status
gh api user --jq .login
```

If any check fails, **stop**, explain what is missing in plain English, and give the manual setup command (`gh auth login` or `git config --global ...`). Never run browser logins or SSH key uploads on the user's behalf.

## Step 3: Create Repo From Template & Connect Git

Resolve the template slug dynamically from `~/Projects/jetski-project-bootstrap` `origin` (falling back to the `<template-owner>/jetski-project-bootstrap` slug from the user's URL). Use the retry loop so GitHub has time to finish generating the initial template commit before checkout.

**Case A — Already inside the empty target folder (`basename "$PWD"` == `<name>`):**

```bash
export PATH="$HOME/.local/bin:$PATH"
GH_USER="$(gh api user --jq .login)"
NAME="<name>"
TEMPLATE="$(git -C "$HOME/Projects/jetski-project-bootstrap" remote get-url origin 2>/dev/null | sed -E 's#^(https?://github\.com/|git@github\.com:)##; s#\.git$##' || true)"
# If empty, use the <template-owner>/jetski-project-bootstrap slug from the user's URL.

gh repo create "${GH_USER}/${NAME}" --template "${TEMPLATE}" --private --description "<short description>"
git init -b main
git remote add origin "https://github.com/${GH_USER}/${NAME}.git"
for i in $(seq 1 15); do
  git fetch -q origin main && break
  sleep 1
done
git rev-parse --verify origin/main >/dev/null
git checkout -B main origin/main
git branch --set-upstream-to=origin/main main
bash scripts/validate.sh
```

*(Swap `--private` for `--public` only if the user requested public; omit `--description` if none was provided.)*

**Case B — Creating a new folder `~/Projects/<name>` from another workspace:**

1. Create `mkdir -p "$HOME/Projects/${NAME}"`.
2. Run the exact Case A commands inside `"$HOME/Projects/${NAME}"`.
3. Note in the handoff for the user to open `~/Projects/<name>` in Jetski Hub so its root `AGENTS.md` binds automatically.

## Step 4: Personalize the New Project for `<name>`

Never edit directly on `main` — follow the template's branch-first workflow:

1. Switch to a short-lived branch: `git switch -c "chore/init-${NAME}"`
2. Replace `README.md` with a clean 1-screen starter README for `<name>`:
   - Heading: `# <name>`
   - 1–2 sentence plain-English description of what `<name>` does
   - The `Everyday Commands` table (`validate.sh`, `commit.sh`, `commit.sh ... --no-merge`, `rollback.sh --list`, `rollback.sh 1`)
3. Remove template-only `BOOTSTRAP_PLAN.md`, `jetski-global/`, and `scripts/install-global.sh` from the newly templated project repo (`rm -rf BOOTSTRAP_PLAN.md jetski-global scripts/install-global.sh`) before the first commit so the new project starts with the clean 6-file footprint (`AGENTS.md`, `.gitignore`, `README.md`, `scripts/commit.sh`, `scripts/rollback.sh`, `scripts/validate.sh`).
4. Check if `~/.gemini/config/sidecars/weekly-jetski-cleanup` exists. If it is missing, instruct the user to run `bash scripts/install-global.sh` from `~/Projects/jetski-project-bootstrap` (not from inside the new project repo).
5. Run `bash scripts/validate.sh` (must pass in `<2s`).
6. Show `git status --short`, a plain-English summary, and the proposed commit message (`docs: initialize <name> from bootstrap template`), then wait for the user's OK before shipping via `bash scripts/commit.sh "docs: initialize <name> from bootstrap template"`.

## Step 5: External Secrets (Only When Needed)

Never store `.env`, keys, or credentials inside the repository. If `<name>` needs secrets:

```bash
mkdir -p "$HOME/.config/${NAME}"
chmod 700 "$HOME/.config/${NAME}"
touch "$HOME/.config/${NAME}/.env"
chmod 600 "$HOME/.config/${NAME}/.env"
```

Load credentials from `$HOME/.config/${NAME}/.env` at runtime, and optionally commit a placeholder-only `.env.example`.

## Step 6: Verify & Hand Off

After shipping the initialization PR, confirm:

- `git status -sb` is clean on `main...origin/main`
- `bash scripts/validate.sh` passed
- `bash scripts/rollback.sh --list` shows the initial ship and tag
- Share the local folder path (`~/Projects/<name>`) and GitHub repo URL (`https://github.com/<gh-user>/<name>`).
