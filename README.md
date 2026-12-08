# jetski-project-bootstrap

Minimal GitHub Template repository with branch-first Git automation, fast local validation (`<2s`), clean 1–4 ship rollback, and safe default workspace rules (`AGENTS.md`). See [BOOTSTRAP_PLAN.md](BOOTSTRAP_PLAN.md) for the full portable setup guide.

## Fast Bootstrap (~10s)

### Option A: Into an Already-Open Empty Folder (Jetski UI)

Open a newly created empty folder in Jetski and paste:

```text
Bootstrap this empty workspace from the GitHub template ppresto/jetski-project-bootstrap. Use the folder name as the repo name (visibility: private), pull the starter files directly into this folder, run bash scripts/validate.sh, and confirm when ready.
```

Or run directly in the empty folder:

```bash
export PATH="$HOME/.local/bin:$PATH"
GH_USER="$(gh api user --jq .login)"
REPO="$(basename "$PWD")"
gh repo create "${GH_USER}/${REPO}" --template ppresto/jetski-project-bootstrap --private
git init -b main
git remote add origin "https://github.com/${GH_USER}/${REPO}.git"
for i in 1 2 3 4 5; do git fetch -q origin main && break; sleep 1; done
git checkout -B main origin/main
bash scripts/validate.sh
```

### Option B: Create & Clone a Brand-New Folder

```bash
gh repo create <your-repo> --template ppresto/jetski-project-bootstrap --private --clone
```

## Quick Commands

| Task | Command |
|---|---|
| Run fast checks (<2s) | `bash scripts/validate.sh` |
| Ship changes (branch -> PR -> merge -> tag) | `bash scripts/commit.sh "feat: <short description>"` |
| Push branch without merging | `bash scripts/commit.sh "wip: <short description>" --no-merge` |
| See recent ships | `bash scripts/rollback.sh --list` |
| Roll back last 1–4 ships | `bash scripts/rollback.sh 1` |
