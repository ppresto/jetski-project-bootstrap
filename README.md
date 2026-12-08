# test

Minimal starter workspace template with branch-first Git automation, fast local validation (`<2s`), and clean 1–4 ship rollback. See [BOOTSTRAP_PLAN.md](BOOTSTRAP_PLAN.md) for the full portable setup guide.

## Use This Template (~10s)

```bash
gh repo create <your-repo> --template ppresto/test --private --clone
```

Or open a new folder in Jetski and ask it to read `BOOTSTRAP_PLAN.md` for a guided setup.

## Quick Commands

| Task | Command |
|---|---|
| Run fast checks (<2s) | `bash scripts/validate.sh` |
| Ship changes (branch -> PR -> merge -> tag) | `bash scripts/commit.sh "feat: <short description>"` |
| Push branch without merging | `bash scripts/commit.sh "wip: <short description>" --no-merge` |
| See recent ships | `bash scripts/rollback.sh --list` |
| Roll back last 1–4 ships | `bash scripts/rollback.sh 1` |

Status: verified live PR, merge-commit, tag, and rollback pipeline.
