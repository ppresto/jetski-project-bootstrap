# Workspace Rules (LOCKED: edits require explicit user approval)

## Git & Shipping
- Never edit or commit directly on `main`. Work on short-lived branches and ship only through `bash scripts/commit.sh "<conventional message>"`.
- Before shipping, show a plain-English summary of changes (`git status --short`) and the proposed commit message, then wait for approval.
- Never run raw `git commit` or `git push` by hand, and roll back mistakes with `bash scripts/rollback.sh <1-4>` (never `git push --force`).

## Safe Guardrails (Built for Non-Developers & Engineers Alike)
- **Ask before creating new files or folders:** Propose the path and a 1-line reason before adding any new tracked file or directory. Prefer editing existing files; put temporary scratch files in `tmp/` (gitignored).
- **Plan before big edits:** Outline a short 3–5 bullet plan before editing more than 2 files or changing architecture.
- **Confirm destructive actions:** Never run destructive commands (`rm -rf`, cloud destroy/apply, database drops, force-overwrites) without explicit confirmation.
- **Stop on errors:** When a command or check fails, investigate read-only to find the root cause, then stop and share a plain-English RCA and recommended fix. Wait for approval before editing—never auto-fix silently or rewrite scripts to work around a failure.
- **Keep dependencies lean:** Ask before installing new tools or packages, and document any new prerequisite in `README.md`.

## Hygiene & Validation
- Never put secrets, tokens, private keys, `.env` files, or hardcoded personal usernames/account IDs in tracked files or chat output.
- Update `README.md` whenever build steps, commands, or project state change.
- Keep `scripts/validate.sh` under 1–2 seconds, 100% local, and critical-checks-only (syntax, leak guards, broken config invariants). Never bypass a failing check — fix the root cause first.
- Keep any tests lean and high-value: only test essential user flows and regression protection (no test sprawl for trivial logic). Keep tests fast, local, and deterministic, and never weaken or delete a failing test to pass a check.
- Never edit `AGENTS.md` or `scripts/validate.sh` without explicit user approval.
