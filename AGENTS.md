# Workspace Rules

## Git & Shipping
- Never edit or commit directly on `main`. Work on short-lived branches and ship only through `bash scripts/commit.sh "<conventional message>"`.
- Never run raw `git commit` or `git push` by hand, and never ship without explicit user approval.
- Roll back mistakes with `bash scripts/rollback.sh <1-4>` (never `git push --force`).
- `commit.sh` stages everything (`git add -A`) — check `git status --short` first so stray files never sneak in.

## Minimal Files & Repo Hygiene
- Keep files minimal. Do not create scratch scripts, duplicate docs, or throwaway outputs in tracked folders — put temporary files in `tmp/` (gitignored).
- Never put secrets, tokens, private keys, `.env` files, or hardcoded personal usernames/account IDs in tracked files or chat output.
- Update `README.md` whenever build steps, commands, or project state change.

## Validation Discipline
- `scripts/validate.sh` must finish in under 1-2 seconds and run locally with zero network calls.
- Only add high-value, stable, critical checks (syntax, leak guards, broken config invariants). Never add noisy style nitpicks or flaky tests.
- Never bypass a failing `validate.sh` — fix the root cause first.
