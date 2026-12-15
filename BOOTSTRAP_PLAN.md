# Jetski New-Project Bootstrap Plan (GitHub + Clean Dev Workflow)

A portable, step-by-step plan anyone on the team can hand to Jetski to spin up a new local folder, create a matching GitHub repository under their own account, and install a fast, minimal development workflow in under a minute.

> [!TIP]
> **Fastest way (~10s): Use This Repo as a GitHub Template**
> Point your AI assistant at this repository URL and say:
> ```text
> Set up my workspace using <paste-this-repo-URL>
> ```
> Or run directly from the template:
> - **Brand-new folder:** `gh repo create <repo-name> --template <template-owner>/<template-repo> --private --clone`
> - **Already-open empty folder:** Follow the Step 2 commands in `README.md` (creates the repo from `<template-owner>/<template-repo>`, initializes `main`, and pulls the starter files right into your open folder).
> *(For offline/standalone setup without GitHub template access, follow Phases 0–5 below.)*

---

## How Git Works in This Setup

Every project uses one simple, safe Git loop. You never commit directly to `main`, and you never need `git push --force`.

```mermaid
flowchart LR
  A["Edit files on work/ branch"] --> B["validate.sh (<2s critical checks)"]
  B --> C["git commit + git push"]
  C --> D["GitHub PR into main"]
  D --> E["Merge commit (never squash)"]
  E --> F["Tag main (ship-YYYYMMDD-HHMM)"]
  F --> G["Delete branch (local + remote)"]
```

Why this model works so well:

- **One command ships everything:** Running `bash scripts/commit.sh "<message>"` handles branching, validation, commit, push, PR, merge, tagging, and branch cleanup. If you forget to create a branch and edit on `main`, the script automatically moves your changes onto `work/YYYYMMDD-HHMM` first.
- **Merge commits, never squash:** Each ship creates exactly one merge commit on `main`. That makes `origin/main~1` = 1 ship ago, `origin/main~2` = 2 ships ago, up to 4 ships ago.
- **Zero-stress rollback:** Running `bash scripts/rollback.sh 1` (or `2`, `3`, `4`) restores `main` to that prior ship through a normal PR. Full history stays intact, and `rollback.sh 1` even undoes a rollback.
- **Safe pause mode:** Pass `--no-merge` (`bash scripts/commit.sh "wip: draft" --no-merge`) to commit and push your branch without opening or merging a PR yet.

---

## Agent Execution Instructions

> [!IMPORTANT]
> **Rules for the AI assistant running this plan:**
> 1. Never hardcode any personal username, email, org, machine path, or repo name. Detect the active GitHub user dynamically via `gh api user --jq .login`, and read `<template-owner>/<template-repo>` from the repository URL the user shared.
> 2. **Fast path first:** If the user pointed you at this template repository and GitHub CLI (`gh`) is authenticated, pull the starter files via `gh repo create --template <template-owner>/<template-repo>` (see `README.md` Step 2) instead of regenerating scripts by hand. Only fall back to Phase 3 manual file generation if working offline or without template access.
> 3. Never run manual setup steps on the user's behalf (SSH key upload, browser OAuth login, security keys). If any Phase 0 check fails, **stop**, print the exact manual steps for the user, and wait for them to say they are ready.
> 4. Confirm three inputs before creating anything (if the user already opened an empty folder in their workspace, default the local path to `$PWD` and repo name to the folder name so you only ask for missing values):
>    - **Local folder path** (e.g., `~/Projects/my-new-app`)
>    - **GitHub repo name** (defaults to the folder name)
>    - **Visibility** (`private` default, or `public`)
>    - **Optional:** Preferred Git transport (`https` recommended on Linux workstations, or `ssh`) and whether to install the global writing-style rule.

---

## Phase 0: Pre-Flight & Manual Auth Setup (Stop-and-Check Gate)

Run these read-only checks first. Put `$HOME/.local/bin` on `PATH` for every check (`export PATH="$HOME/.local/bin:$PATH"`), because `gh` often lives there on Linux workstations.

```bash
export PATH="$HOME/.local/bin:$PATH"
git --version
git config user.name
git config user.email
command -v gh
gh auth status
gh api user --jq '{login, name}'
```

*(Note: global `init.defaultBranch` is optional because Phase 4 runs `git init -b main` explicitly; do not block Phase 0 if it is unset.)*

If any check above fails, stop and have the user complete the matching manual setup below before moving to Phase 1.

### A. Git Identity (if `user.name` or `user.email` is empty)
Have the user run once in their terminal:
```bash
git config --global user.name "Your Name"
git config --global user.email "you@example.com"
git config --global init.defaultBranch main
```

### B. GitHub CLI `gh` Missing (if `command -v gh` fails)
`gh` is required for creating the repo, opening PRs, and merging PRs (even if you push over SSH).
- **Linux (no root needed):** Download the latest Linux binary from https://github.com/cli/cli/releases into `~/.local/bin/gh` (`chmod +x ~/.local/bin/gh`), or install via `apt`/`brew` if available.
- **macOS:** `brew install gh`

### C. GitHub Authentication (Pick One Transport)

#### Option 1: HTTPS via `gh auth login` (Recommended)
No SSH keys to manage, works reliably behind corporate proxies, and wires Git credentials automatically.

**Manual user step (run in terminal):**
```bash
export PATH="$HOME/.local/bin:$PATH"
gh auth login
# Choose: GitHub.com -> HTTPS -> Authenticate Git with your GitHub credentials (Yes) -> Login with a web browser
```
Verify required scopes include `repo` (`gh auth status`). If `repo` is missing, run `gh auth refresh -s repo`.

#### Option 2: Initial SSH Setup (If the User Prefers SSH)
Use this if the user wants `git@github.com:<user>/<repo>.git` remotes instead of HTTPS.

**Manual user steps (run in terminal):**
1. Check for an existing key (`ls ~/.ssh/id_ed25519.pub`). If none exists, generate one:
   ```bash
   ssh-keygen -t ed25519 -C "you@example.com"
   ```
2. Start the SSH agent and load the key:
   ```bash
   eval "$(ssh-agent -s)"
   ssh-add ~/.ssh/id_ed25519
   ```
3. Copy the public key (`cat ~/.ssh/id_ed25519.pub`) and add it in GitHub: **Settings → SSH and GPG keys → New SSH key**.
4. Test SSH authentication:
   ```bash
   ssh -T git@github.com
   # Expected: "Hi <username>! You've successfully authenticated, but GitHub does not provide shell access."
   ```
5. Authenticate `gh` for repo creation and PR automation (choose **SSH** when prompted):
   ```bash
   gh auth login
   # Choose: GitHub.com -> SSH -> select your key -> Login with a web browser
   ```

> [!NOTE]
> Once `gh auth status` succeeds and `gh api user --jq .login` returns the user's GitHub ID, Phase 0 is complete.

---

## Phase 1: Create the Folder & Connect a Jetski Workspace

Pasting a missing local path into Jetski Hub does not auto-create the folder (Hub shows a missing-folder notice). Pick whichever flow fits the user:

1. **Create inside Jetski Hub (cleanest):** Open **Create Project** or **Open Folder (Interactive)** in Jetski Hub, create the new folder inside the folder browser, and open it. Workspace permissions and root `AGENTS.md` discovery bind from turn 1.
2. **Let Jetski create it now:** Run `mkdir -p "<target_dir>"` (the user approves one write outside the current workspace), finish Phases 2–5, and then have the user open `<target_dir>` as their Jetski project.

---

## Phase 2: Global Writing Style Rule (Optional One-Time Setup)

Jetski automatically inherits rules placed in `~/.gemini/config/rules/*.md` across **every workspace on the machine**, as long as the file includes YAML frontmatter with `trigger: always_on` (files without frontmatter are silently ignored).

1. Check if `~/.gemini/config/rules/write-like-me.md` already exists.
   - If it exists, leave it untouched — the new workspace already inherits it automatically.
   - If it does not exist, offer to create it using the starter template below (and invite the user to tweak it to match their own voice).

### Template: `~/.gemini/config/rules/write-like-me.md`

```markdown
---
trigger: always_on
description: Apply a clear, plain-English writing style (short sentences, active voice, minimal bolding, brief first) to all terminal output, docs, reports, and messages.
---

# Writing Style

Follow these defaults for all terminal replies, markdown docs, summaries, and messages:

- **Plain English (15-year-old reading level):** Use short sentences and active voice. Cut corporate buzzwords and AI filler. Say the point clearly with less text.
- **Operational why, not plumbing:** Explain what changed and why it matters to the reader. Skip internal jargon and low-value implementation trivia unless asked.
- **Light, surgical bolding (<=5% of words):** Bold only headers and 1-2 anchor terms per block. Never bold full sentences, numbers, or every bullet lead-in.
- **Clean, scannable layout:** Prefer short paragraphs (1-3 sentences) or short lists (~3 items) over walls of bullets.
- **Brief first, detail on demand:** Start with the short answer or takeaway. Offer deeper tables, logs, or breakdowns only when asked.
- **Keep docs minimal:** Never generate extra summary files or duplicate docs when a clean terminal reply or README update is enough.
```

---

## Phase 3: Seed the Minimal Starter Repo (6 Files Total)

Keep the starting footprint intentionally tiny — zero boilerplate bloat, zero unused folders:

```text
<project>/
├── AGENTS.md            # Short workspace dev rules (~25 lines)
├── .gitignore           # Secrets, language caches, temp/OS ignores
├── README.md            # 1-screen project overview
└── scripts/
    ├── commit.sh        # Branch -> validate -> commit -> PR -> merge -> tag -> cleanup
    ├── rollback.sh      # Safely undo 1-4 ships via normal PR (no force-push)
    └── validate.sh      # Fast <1-2s critical-checks-only gate
```

### 3.1 Workspace Dev Rules (`AGENTS.md`)

Jetski loads `AGENTS.md` at the workspace root automatically on every turn (no frontmatter required). Keep it under ~30 lines so it stays sharp and easy to obey.

```markdown
# Workspace Rules (LOCKED: edits require explicit user approval)

## Git & Shipping
- Never edit or commit directly on `main`. Work on short-lived branches and ship only through `bash scripts/commit.sh "<conventional message>"`.
- Before shipping, show a plain-English summary of changes (`git status --short`) and the proposed commit message, then wait for approval.
- Never run raw `git commit` or `git push` by hand, and roll back mistakes with `bash scripts/rollback.sh <1-4>` (never `git push --force`).

## Safe Guardrails (Built for Non-Developers & Engineers Alike)
- **Ask before creating new files or folders:** Propose the path and a 1-line reason before adding any new tracked file or directory. Prefer editing existing files; put temporary scratch files in `tmp/` (gitignored).
- **Plan before big edits:** Outline a short 3–5 bullet plan before editing more than 2 files or changing architecture.
- **Confirm destructive actions:** Never run destructive commands (`rm -rf`, cloud destroy/apply, database drops, force-overwrites) without explicit confirmation.
- **Stop on errors:** When a command or check fails, stop and explain what broke in plain English before rewriting scripts or trying workarounds.
- **Keep dependencies lean:** Ask before installing new tools or packages, and document any new prerequisite in `README.md`.

## Hygiene & Validation
- Never put secrets, tokens, private keys, `.env` files, or hardcoded personal usernames/account IDs in tracked files or chat output.
- Update `README.md` whenever build steps, commands, or project state change.
- Keep `scripts/validate.sh` under 1–2 seconds, 100% local, and critical-checks-only (syntax, leak guards, broken config invariants). Never bypass a failing check — fix the root cause first.
- Never edit `AGENTS.md` or `scripts/validate.sh` without explicit user approval.
```

> [!TIP]
> **Optional hard guardrail:** `AGENTS.md` instructs the agent; if you want a deterministic lock that physically blocks raw `git commit` commands, add a `PreToolUse` hook in `.agents/hooks.json` matching `run_command` to reject direct `git commit` invocations and direct the agent to `scripts/commit.sh`.

---

### 3.2 Credentials Management (Outside the Repo) & Generic `.gitignore`

**Keep real secrets outside your project folder completely:**
- Store passwords, API keys, tokens, and real `.env` files in a private folder under your home directory — never inside the Git repository:
  ```bash
  mkdir -p "$HOME/.config/<project-name>"
  chmod 700 "$HOME/.config/<project-name>"
  touch "$HOME/.config/<project-name>/.env"
  chmod 600 "$HOME/.config/<project-name>/.env"
  ```
- Load credentials in your scripts from `$HOME/.config/<project-name>/.env` at runtime.
- If teammates need to know which environment variables are expected, commit a safe `.env.example` containing variable names and dummy placeholders only (never real values).
- `.gitignore` and `scripts/validate.sh` act as defense-in-depth safety nets so accidental secret files or leaked tokens are blocked before anything can be committed.

Generic `.gitignore`:

```gitignore
# --- Secrets & Credentials (never commit) ---
.env
.env.*
*.env
!*.env.example
!.env.example
*.pem
*.key
*.p12
*.pfx
*.jks
*.creds
*credentials*
*accessKeys*.csv
secrets/
.secrets/
kubeconfig
*.kubeconfig

# --- Python ---
.venv/
venv/
__pycache__/
*.py[cod]
.pytest_cache/
.mypy_cache/
.ruff_cache/
dist/
build/
*.egg-info/

# --- Node / JS ---
node_modules/
.next/
.vite/
coverage/

# --- Terraform / Cloud State ---
*.tfstate
*.tfstate.*
.terraform/
*.tfplan
tfplan

# --- Scratch, Logs & OS ---
tmp/
logs/
*.log
*.swp
*.local
.DS_Store

# --- Agent Scratch Metadata ---
/.agents/teamwork/
```

---

### 3.3 Minimal `README.md`

```markdown
# <project-name>

<1-2 sentence plain-English description of what this project does.>

## Quick Commands

| Task | Command |
|---|---|
| Run fast checks (<2s) | `bash scripts/validate.sh` |
| Ship changes (branch -> PR -> merge -> tag) | `bash scripts/commit.sh "feat: <short description>"` |
| Push branch without merging | `bash scripts/commit.sh "wip: <short description>" --no-merge` |
| See recent ships | `bash scripts/rollback.sh --list` |
| Roll back last 1-4 ships | `bash scripts/rollback.sh 1` |
```

---

### 3.4 `scripts/commit.sh` (Requirements + Portable Script)

**Core requirements built into `commit.sh`:**
1. Adds `$HOME/.local/bin` to `PATH` so `gh` works in non-interactive shells.
2. Refuses to run without a commit message or in detached `HEAD`.
3. Auto-branches off `main` (`work/YYYYMMDD-HHMM`) if changes were made on `main`.
4. Stages all changes (`git add -A`), then runs `bash scripts/validate.sh` — **stops immediately on any failure** before committing.
5. Commits, pushes the branch, and opens (or reuses) a GitHub PR into `main`.
6. Supports `--no-merge` to stop after pushing the branch (for review or WIP saves).
7. Merges using a **merge commit (`--merge`, never `--squash`)** so `origin/main~N` always equals N ships ago.
8. Pulls updated `main`, tags it (`${TAG_PREFIX:-ship}-YYYYMMDD-HHMM`), pushes the tag, and deletes the merged branch locally and remotely.
9. Traps errors (`on_err`) and prints the exact resume command for the step that failed.

Create `scripts/commit.sh` and run `chmod +x scripts/commit.sh`:

```bash
#!/usr/bin/env bash
# One-command ship from the current branch:
#   validate -> commit -> push -> PR <branch>->main -> merge commit -> tag main -> delete branch.
# Usage:
#   bash scripts/commit.sh "<message>"              # full ship to main
#   bash scripts/commit.sh "<message>" --no-merge   # commit + push branch only
# Roll back 1-4 ships: bash scripts/rollback.sh <N>
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$REPO_ROOT"

case ":$PATH:" in *":$HOME/.local/bin:"*) ;; *) export PATH="$HOME/.local/bin:$PATH" ;; esac
command -v gh >/dev/null || { echo "❌ gh not found. Install GitHub CLI and run: gh auth login" >&2; exit 1; }
git remote get-url origin >/dev/null 2>&1 || { echo "❌ no 'origin' remote configured. Create/connect your GitHub repo first." >&2; exit 1; }

TAG_PREFIX="${TAG_PREFIX:-ship}"
MSG="${1:-}"
MODE="${2:-}"
if [ -z "$MSG" ] || [[ "$MSG" == --* ]]; then
  echo "❌ commit message required: bash scripts/commit.sh \"<message>\" [--no-merge]" >&2
  exit 2
fi
if [ -n "$MODE" ] && [ "$MODE" != "--no-merge" ]; then
  echo "❌ unknown option: $MODE (only --no-merge is supported)" >&2
  exit 2
fi

BRANCH="$(git branch --show-current)"
if [ -z "$BRANCH" ]; then
  echo "❌ detached HEAD. Run: git switch main" >&2
  exit 1
fi
CREATED_BRANCH=0
if [ "$BRANCH" = "main" ]; then
  BRANCH="work/$(date +%Y%m%d-%H%M%S)"
  git switch -q -c "$BRANCH"
  CREATED_BRANCH=1
  echo "ℹ️  on main: created branch $BRANCH"
fi

STEP="start"
on_err() {
  echo "" >&2
  echo "❌ stopped at: $STEP (branch $BRANCH)" >&2
  case "$STEP" in
    push)       echo "   resume: git push -u origin $BRANCH && bash scripts/commit.sh \"$MSG\"" >&2 ;;
    pr|merge)   echo "   resume: bash scripts/commit.sh \"$MSG\"   (commit is pushed; it will reuse/create the PR)" >&2 ;;
    pull-main)  echo "   resume: git switch main && git pull --ff-only origin main, then tag + delete $BRANCH" >&2 ;;
    tag)        echo "   resume: git switch main && git tag <name> && git push origin <name>; then delete $BRANCH" >&2 ;;
    cleanup)    echo "   merged + tagged; finish with: git branch -D $BRANCH; git push origin --delete $BRANCH" >&2 ;;
    *)          echo "   nothing was committed; fix the issue and rerun" >&2 ;;
  esac
}
trap on_err ERR

# 1. Stage everything (.gitignore keeps secrets/temp out; validate double-checks).
STEP="stage"
git add -A

# 2. Run fast local validation (<2s). Stop before committing on failure.
STEP="validate"
if ! bash scripts/validate.sh; then
  trap - ERR
  echo "❌ validate failed: nothing committed. Fix the issues above and rerun." >&2
  exit 1
fi

# 3. Commit and push the branch.
STEP="commit"
git fetch -q origin main || true
if ! git diff --cached --quiet; then
  git commit -q -m "$MSG"
  echo "✅ committed $(git rev-parse --short HEAD) on $BRANCH"
elif [ "$(git rev-list --count origin/main..HEAD)" -eq 0 ]; then
  trap - ERR
  if [ "$CREATED_BRANCH" -eq 1 ]; then
    git switch -q main
    git branch -D "$BRANCH" >/dev/null 2>&1 || true
    echo "✅ nothing to commit; back on clean main. Done."
  else
    echo "✅ nothing to commit and $BRANCH == main. Done."
  fi
  exit 0
else
  echo "ℹ️  nothing new to commit; $BRANCH is ahead of main, continuing"
fi

STEP="push"
git push -q -u origin "$BRANCH"
echo "✅ pushed $BRANCH"

if [ "$MODE" = "--no-merge" ]; then
  trap - ERR
  echo "✅ committed + pushed $BRANCH only (--no-merge). Run without --no-merge to ship to main."
  exit 0
fi

# 4. Reuse or open the PR into main.
STEP="pr"
PR="$(gh pr list --base main --head "$BRANCH" --state open --json number --jq '.[0].number // empty')"
if [ -z "$PR" ]; then
  BODY="$(git log --oneline "origin/main..$BRANCH")"
  URL="$(gh pr create --base main --head "$BRANCH" --title "$MSG" --body "$BODY")"
  PR="${URL##*/}"
  echo "✅ opened PR #$PR"
else
  echo "✅ reusing PR #$PR"
fi

# 5. Merge commit (never squash) so main~N always equals N ships ago.
STEP="merge"
HEAD_SHA="$(git rev-parse HEAD)"
gh pr merge "$PR" --merge
echo "✅ merged PR #$PR"

# 6. Update main and tag the merge.
STEP="pull-main"
git switch -q main
git pull -q --ff-only origin main
if ! git merge-base --is-ancestor "$HEAD_SHA" main; then
  echo "❌ main does not contain $BRANCH after merge (PR #$PR not merged?)" >&2
  false
fi
SHA="$(git rev-parse --short HEAD)"

STEP="tag"
BASE="${TAG_PREFIX}-$(date +%Y%m%d-%H%M)"
git fetch -q --tags origin || true
TAG="$BASE"
i=2
while git rev-parse -q --verify "refs/tags/$TAG" >/dev/null; do
  TAG="$BASE-$i"
  i=$((i + 1))
done
git tag "$TAG"
git push -q origin "$TAG"

# 7. Delete the shipped branch (local + remote; safe if GitHub auto-deletes on merge).
STEP="cleanup"
git branch -D "$BRANCH" >/dev/null 2>&1 || true
git push -q origin --delete "$BRANCH" 2>/dev/null || true
echo "✅ deleted branch $BRANCH"

trap - ERR
echo ""
echo "✅ merged $SHA · tag $TAG · rollback: bash scripts/rollback.sh 1"
```

---

### 3.5 `scripts/rollback.sh` (Clean 1–4 Ship Rollback)

Create `scripts/rollback.sh` and run `chmod +x scripts/rollback.sh`:

```bash
#!/usr/bin/env bash
# Roll main back N ships (1-4) by restoring the exact tree from origin/main~N (including
# removing files added in later ships) and shipping that restore as a normal PR through commit.sh.
# Usage:
#   bash scripts/rollback.sh --list   # show recent ships (read-only)
#   bash scripts/rollback.sh <1-4>    # roll back N ships (undo a rollback with: rollback.sh 1)
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$REPO_ROOT"

TAG_PREFIX="${TAG_PREFIX:-ship}"
ARG="${1:-}"
git fetch -q origin main --tags

list_ships() {
  echo "N  merge    tag                     subject"
  local n=0
  while read -r sha subject; do
    tag="$(git tag --points-at "$sha" "${TAG_PREFIX}-*" | head -1)"
    printf '%-2s %-8s %-23s %s\n' "$([ $n -eq 0 ] && echo now || echo $n)" "$sha" "${tag:--}" "$subject"
    n=$((n + 1))
  done < <(git log --first-parent --format='%h %s' -n 6 origin/main)
  echo ""
  echo "rollback.sh N restores the row labelled N (N ships ago)."
}

if [ "$ARG" = "--list" ] || [ -z "$ARG" ]; then
  list_ships
  [ -z "$ARG" ] && { echo "❌ usage: bash scripts/rollback.sh <1-4> | --list" >&2; exit 2; }
  exit 0
fi
if ! [[ "$ARG" =~ ^[1-4]$ ]]; then
  echo "❌ N must be 1-4 (got '$ARG'). Use --list to see recent ships." >&2
  exit 2
fi
N="$ARG"
if [ -n "$(git status --porcelain)" ]; then
  echo "❌ working tree has uncommitted changes. Ship or stash them first." >&2
  exit 1
fi

if ! git rev-parse --verify --quiet "origin/main~$N" >/dev/null; then
  echo "❌ repo has fewer than $N ship(s) to roll back. Run: bash scripts/rollback.sh --list" >&2
  exit 1
fi
TARGET="$(git rev-parse --short "origin/main~$N")"
TTAG="$(git tag --points-at "$TARGET" "${TAG_PREFIX}-*" | head -1)"
LABEL="${TTAG:-$TARGET}"

echo "== Rolling back $N ship(s): main -> $LABEL =="
echo "Undoing:"
git log --first-parent --format='  %h %s' "origin/main~$N..origin/main"

BR="rollback/to-${LABEL}-$(date +%H%M%S)"
git switch -q -c "$BR" origin/main
git read-tree --reset -u "$TARGET"
if git diff --cached --quiet && git diff --quiet; then
  git switch -q main && git branch -D "$BR" >/dev/null
  echo "✅ files already match $LABEL; nothing to roll back."
  exit 0
fi

git diff --stat HEAD
bash scripts/commit.sh "revert: roll back $N ship(s) to $LABEL"
```

---

### 3.6 `scripts/validate.sh` (Minimal, High-Value `<1–2s` Validation)

**Our validation philosophy (why this stays fast and quiet):**
Earlier setups piled on too many tests and linters, creating slow commits and noisy false positives. Today we follow four strict rules for `validate.sh`:

1. **Speed ceiling: 1–2 seconds max, 100% local.** Zero network calls, zero container builds, zero heavy test runners at commit time.
2. **Critical, stable checks only.** Every check must prevent a real failure mode (broken script syntax, missing `+x` bit, leaked secret/state file, or malformed Jetski rule/skill frontmatter that would be silently ignored).
3. **Single-pass execution.** One parallel `bash -n` pass for shell files + one `python3` pass for everything else.
4. **High bar for new checks.** As your project grows, add only deterministic invariant tests for high-risk logic (e.g., schema or safety invariants that run in milliseconds). Never add style nitpicks or brittle mocks.

Create `scripts/validate.sh` and run `chmod +x scripts/validate.sh`:

```bash
#!/usr/bin/env bash
# Fast commit-time validation (<1-2s, local-only, high-value critical checks only).
# Checks:
#   1. Shell syntax (bash -n) + executable (+x) bits on scripts/*.sh
#   2. Python syntax (py_compile) across tracked/untracked .py files
#   3. Secret & credential file/content guard (staged, unstaged, untracked)
#   4. Jetski skill/agent/rule frontmatter check (prevents silently ignored files)
set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$REPO_ROOT"

FAIL=0
ok()  { printf '✅ %s\n' "$*"; }
bad() { printf '❌ %s\n' "$*"; FAIL=1; }

# 1. Shell syntax & +x bits on scripts/*.sh ------------------------------------
sh_files=()
while IFS= read -r -d '' f; do
  [ -f "$f" ] || continue
  sh_files+=("$f")
done < <(git -c core.quotepath=false ls-files -z -co --exclude-standard '*.sh')

errs=0
perm_errs=0
if [ "${#sh_files[@]}" -gt 0 ]; then
  if ! printf '%s\0' "${sh_files[@]}" | xargs -0 -P4 -n1 bash -n 2>/dev/null; then
    for f in "${sh_files[@]}"; do
      if ! out="$(bash -n -- "$f" 2>&1)"; then
        errs=$((errs + 1))
        bad "bash -n $f"
        printf '%s\n' "$out" | sed 's/^/     /'
      fi
    done
  fi
  for f in "${sh_files[@]}"; do
    case "$f" in
      scripts/*.sh)
        if [ ! -x "$f" ]; then
          perm_errs=$((perm_errs + 1))
          bad "missing +x bit on $f (run: chmod +x $f)"
        fi
        ;;
    esac
  done
fi
[ "$errs" -eq 0 ] && [ "$perm_errs" -eq 0 ] && ok "shell syntax & +x (${#sh_files[@]} files)"

# 2. Single Python 3 pass: py_compile, secret/file guard, Jetski frontmatter ---
if ! PYTHONDONTWRITEBYTECODE=1 python3 - <<'PY'
import codecs
import fnmatch
import glob
import os
import py_compile
import re
import subprocess
import sys
import tempfile

sys.dont_write_bytecode = True
fail = 0

def ok(msg):
    print(f"✅ {msg}")

def bad(msg):
    global fail
    print(f"❌ {msg}")
    fail = 1

def git_z(*args):
    res = subprocess.run(["git", "-c", "core.quotepath=false", *args], capture_output=True, check=False)
    return [p.decode("utf-8", "replace") for p in res.stdout.split(b"\0") if p]

def is_ignored_dir(p):
    norm = f"/{p}/"
    return any(d in norm for d in ("/.venv/", "/venv/", "/__pycache__/", "/node_modules/", "/.terraform/", "/.tools/"))

# 2a. Python syntax
py_files = [
    f for f in git_z("ls-files", "-z", "-co", "--exclude-standard", "*.py")
    if os.path.isfile(f) and not os.path.islink(f) and not is_ignored_dir(f)
]
if not py_files:
    ok("python syntax (no .py files)")
else:
    py_errs = []
    with tempfile.TemporaryDirectory() as td:
        for i, f in enumerate(py_files):
            try:
                py_compile.compile(f, cfile=os.path.join(td, f"_{i}.pyc"), doraise=True)
            except py_compile.PyCompileError as e:
                py_errs.append(str(e))
    if not py_errs:
        ok(f"python syntax ({len(py_files)} files)")
    else:
        bad("python syntax")
        for err in py_errs:
            for ln in err.splitlines():
                print(f"     {ln}")

# 2b. Secret / credential file & content guard
staged = git_z("diff", "--cached", "-z", "--name-only", "--diff-filter=ACMR")
unstaged = git_z("diff", "-z", "--name-only", "--diff-filter=ACMR")
untracked = git_z("ls-files", "-z", "-o", "--exclude-standard")

def is_forbidden_path(p):
    if is_ignored_dir(p):
        return True
    b = os.path.basename(p)
    if b == ".env.example" or b.endswith(".env.example"):
        return False
    patterns = (
        ".env", ".env.*", "*.env",
        "*.tfstate", "*.tfstate.*", "tfplan", "*.tfplan",
        "kubeconfig", "*.kubeconfig",
        "credentials", "*credentials*.json", "*credentials*.csv",
        "*accessKeys*.csv", "rootkey.csv", "*.creds", "*.pem", "*.key",
    )
    return any(fnmatch.fnmatchcase(b, pat) for pat in patterns)

path_hits = [p for p in sorted(set(staged + unstaged + untracked)) if is_forbidden_path(p)]

# Split-quoted patterns keep this script clean of git-secrets and self-scans.
P_AWS_ID = r"(?:A3T[A-Z0-9]|" r"AK" r"IA|" r"AG" r"PA|" r"AI" r"DA|" r"AR" r"OA|" r"AI" r"PA|" r"AN" r"PA|" r"AN" r"VA|" r"AS" r"IA)[A-Z0-9]{16}"
P_AWS_SEC = r"AWS_SECRET_ACC" r"ESS_KEY=\S"
P_AWS_TOK = r"AWS_SESSION_TOK" r"EN=\S"
P_GH_TOK = r"\b(?:gh" r"p_|gh" r"o_|gh" r"u_|gh" r"s_|github_p" r"at_)[A-Za-z0-9_]{20,}"
P_KEY = r"-----BEG" r"IN [A-Z ]*PRIVATE KEY-----"
P_G_TOK = r"(?:ya2" r"9\.|AI" r"za)[0-9A-Za-z_-]+"
P_EX_KEY = "AK" "IAIOSFODNN7EXAMPLE"
SECRET_RE = re.compile("|".join((P_AWS_ID, P_AWS_SEC, P_AWS_TOK, P_GH_TOK, P_KEY, P_G_TOK)))

seen_hits = set()
content_hits = []

def check_line(path, ln, text):
    clean = text.replace(P_EX_KEY, "<EXAMPLE>")
    if SECRET_RE.search(clean):
        key = (path, ln)
        if key not in seen_hits:
            seen_hits.add(key)
            content_hits.append(f"{path}:{ln}")

def scan_diff(cached):
    cmd = ["git", "-c", "core.quotepath=false", "-c", "diff.noprefix=false", "-c", "diff.mnemonicPrefix=false", "diff"]
    if cached:
        cmd.append("--cached")
    cmd.extend(["-U0", "--no-color", "--no-ext-diff"])
    proc = subprocess.run(cmd, capture_output=True, text=False, check=False)
    cur_file = None
    in_hunk = False
    ln = 0
    for raw_line in proc.stdout.split(b"\n"):
        if raw_line.endswith(b"\r"):
            raw_line = raw_line[:-1]
        if raw_line.startswith(b"diff --git "):
            cur_file = None
            in_hunk = False
            continue
        if not in_hunk:
            if raw_line.startswith(b"--- "):
                continue
            if raw_line.startswith(b"+++ "):
                raw_p = raw_line[4:].rstrip(b"\t")
                if len(raw_p) >= 2 and raw_p.startswith(b'"') and raw_p.endswith(b'"'):
                    try:
                        raw_p = codecs.escape_decode(raw_p[1:-1])[0]
                    except Exception:
                        raw_p = raw_p[1:-1]
                p = raw_p.decode("utf-8", "replace")
                cur_file = p[2:] if p.startswith("b/") else None
                continue
        line = raw_line.decode("utf-8", "replace")
        if line.startswith("@@ "):
            in_hunk = True
            parts = line.split(" ", 3)
            if len(parts) >= 3 and parts[2].startswith("+"):
                ln = int(parts[2][1:].split(",")[0])
            continue
        if in_hunk and cur_file and line.startswith("+"):
            check_line(cur_file, ln, line[1:])
            ln += 1

scan_diff(True)
scan_diff(False)

for f in untracked:
    if not os.path.isfile(f) or os.path.islink(f):
        continue
    try:
        with open(f, "rb") as fp:
            head = fp.read(8192)
            if b"\x00" in head:
                continue
            rest = fp.read()
        txt = (head + rest).decode("utf-8", "replace")
    except OSError:
        continue
    for idx, line in enumerate(txt.splitlines(), 1):
        check_line(f, idx, line)

if not path_hits and not content_hits:
    ok(f"secret/file guard ({len(staged)} staged, {len(unstaged)} unstaged, {len(untracked)} untracked)")
else:
    for p in path_hits:
        bad(f"forbidden path: {p} (keep secrets/state outside git)")
    for h in content_hits:
        bad(f"possible secret at {h} (value hidden)")

# 2c. Jetski skill / agent / rule frontmatter check
skill_agent_md = sorted(
    glob.glob(".agents/skills/*/SKILL.md")
    + glob.glob(".agents/agents/*.md")
    + glob.glob(".gemini/skills/*/SKILL.md")
    + glob.glob(".gemini/agents/*.md")
)
rule_md = sorted(glob.glob(".agents/rules/*.md"))

def check_fm(path, required_keys):
    try:
        lines = open(path, encoding="utf-8", errors="replace").read().splitlines()
    except OSError:
        return False
    if not lines or lines[0] != "---":
        return False
    found = set()
    for ln in lines[1:]:
        if re.match(r"^---\s*$", ln):
            return required_keys.issubset(found)
        for k in required_keys:
            if re.match(rf"^{k}:\s*\S", ln):
                found.add(k)
    return False

fm_errs = 0
for f in skill_agent_md:
    if not check_fm(f, {"name", "description"}):
        fm_errs += 1
        bad(f"frontmatter missing name:/description: in {f}")
for f in rule_md:
    if not check_fm(f, {"trigger"}):
        fm_errs += 1
        bad(f"frontmatter missing trigger: in {f}")

total_fm = len(skill_agent_md) + len(rule_md)
if fm_errs == 0:
    ok(f"jetski frontmatter ({total_fm} files)" if total_fm else "jetski frontmatter (none yet)")

sys.exit(1 if fail else 0)
PY
then
  FAIL=1
fi

echo
if [ "$FAIL" -ne 0 ]; then
  echo "❌ validate failed"
  exit 1
fi
echo "✅ validate passed"
```

---

## Phase 4: Initialize Git, Create the GitHub Repo & Push Commit #0

`commit.sh` opens a PR against `origin/main`, so Commit #0 (one-time bootstrap only) creates `main` and pushes it directly when creating the GitHub repo:

```bash
export PATH="$HOME/.local/bin:$PATH"
cd "<target_dir>"

git init -b main
chmod +x scripts/commit.sh scripts/rollback.sh scripts/validate.sh
printf '#!/usr/bin/env bash\nexec bash scripts/validate.sh\n' > .git/hooks/pre-commit
chmod +x .git/hooks/pre-commit

# Run validation BEFORE Commit #0 (must pass in <2s)
bash scripts/validate.sh

git add -A
git commit -m "chore: bootstrap repo with commit, rollback, and fast validation"

# Create the GitHub repo under the active user's account and push main
# Change --private to --public if requested
GH_USER="$(gh api user --jq .login)"
gh repo create "${GH_USER}/<repo-name>" --private --source=. --remote=origin --push

# Optional: turn a shared public starter repo into a GitHub Template Repository
# gh repo edit "${GH_USER}/<repo-name>" --template
```

---

## Phase 5: Live Demo Verification (Confirm the Full Loop Works)

Run a quick real ship right after bootstrap to prove validation, PR creation, merge commits, tags, and rollback listing all work end-to-end:

1. Add one line to `README.md` (for example, the project status or owner).
2. Run the commit pipeline:
   ```bash
   bash scripts/commit.sh "docs: verify commit and PR pipeline"
   ```
   Expected output:
   - Auto-creates `work/YYYYMMDD-HHMM` off `main`
   - Passes `scripts/validate.sh` in `<1-2s`
   - Commits, pushes, opens PR #1, merges via merge commit, tags `ship-YYYYMMDD-HHMM`, deletes the branch, and returns to clean `main`
3. Verify rollback visibility (read-only):
   ```bash
   bash scripts/rollback.sh --list
   ```
   Confirm `now` (PR #1 merge) and `1` (initial bootstrap commit) appear cleanly.

---

## Optional: Cloudtop Shell Setup (`gcert7` + `jetski`)

If you are setting up a fresh Google Cloudtop, you can add `gcert7`, the `jetski` wrapper, and interactive SSH LOAS2 auto-recovery to `~/.bashrc` to keep `jetski-hub.service` and BinFS healthy across reboots.

### 1. Validate Dependencies First
Confirm the required Cloudtop tools are installed, on `PATH`, and working before adding the snippet:

```bash
command -v gcert gcertstatus systemctl
test -x /google/bin/releases/jetski-devs/tools/cli
systemctl --user status jetski-hub.service --no-pager || true
```

### 2. Add to `~/.bashrc`

```bash
# 7-day LOAS2 + 20h SSH cert + Jetski Hub start
alias gcert7='gcert --lifetime=168h --nocorpssh --noprodssh && (gcert --reuse_sso_cookie --noloas2 2>/dev/null || true) && systemctl --user start jetski-hub.service && /google/bin/releases/jetski-devs/tools/cli web status'

# jetski wrapper: auto-runs gcert7 if LOAS2 expired, then routes to cli web / cli
jetski() {
  if ! gcertstatus -check_loas2=true -check_ssh=false -quiet=true 2>/dev/null; then
    echo "LOAS2 expired — running gcert7..."
    gcert --lifetime=168h --nocorpssh --noprodssh && (gcert --reuse_sso_cookie --noloas2 2>/dev/null || true)
  fi
  if [ $# -eq 0 ]; then
    /google/bin/releases/jetski-devs/tools/cli web start
  elif [[ "$1" =~ ^(start|stop|restart|status|logs|update)$ ]]; then
    /google/bin/releases/jetski-devs/tools/cli web "$@"
  else
    /google/bin/releases/jetski-devs/tools/cli "$@"
  fi
}

# Interactive SSH auto-recovery after reboot or expired LOAS2
if [[ -t 0 && -t 1 && -z "${JETSKI_SSH_CHECKED:-}" ]]; then
  export JETSKI_SSH_CHECKED=1
  if ! gcertstatus -check_loas2=true -check_ssh=false -quiet=true 2>/dev/null; then
    if [[ -n "${SSH_TTY:-}" ]]; then
      gcert7
    else
      echo "LOAS2 expired. Run 'gcert7' for 7-day auth + Jetski Web start."
    fi
  elif ! systemctl --user is-active --quiet jetski-hub.service 2>/dev/null; then
    systemctl --user start jetski-hub.service 2>/dev/null || true
  fi
fi
```

---

## Troubleshooting Quick Reference

| Symptom | Cause | Fix |
|---|---|---|
| `gh: command not found` | `~/.local/bin` not on shell `PATH` | Run `export PATH="$HOME/.local/bin:$PATH"` (`commit.sh` does this automatically) |
| `Permission denied (publickey)` | Remote uses SSH without an uploaded key | Either follow Phase 0 Option 2 (SSH setup) or switch remote to HTTPS: `git remote set-url origin https://github.com/<user>/<repo>.git` |
| `HTTP 403` / missing `repo` scope | `gh` token lacks repo permissions | Run `gh auth refresh -s repo` |
| `validate.sh` blocks a commit | Real syntax error, missing `+x`, or secret hit | Fix the reported file/line and re-run `commit.sh` (never skip validation) |
| Global writing style didn't apply | Missing `trigger: always_on` frontmatter | Confirm lines 1–4 of `~/.gemini/config/rules/write-like-me.md` have YAML frontmatter with `trigger: always_on` |
