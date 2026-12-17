---
trigger: always_on
description: Standard shipping workflow using scripts/commit.sh with default review-before-merge, 4-part plain-English briefing, and no default feature flags.
---

# Standard Shipping Workflow (`shipping-workflow`)

- **Scope:** Applies to any repository containing `scripts/commit.sh`. Excludes google3 CitC/Cog workspaces.
- **Single entrypoint:** Always ship changes through `bash scripts/commit.sh "<msg>"`. Never run raw `git commit` or `git push` in repos that have `scripts/commit.sh`, never pass `--no-verify`, and never force-push to `main`.
- **Default vs. autonomous mode:**
  - **Default (review before merge):** Run `bash scripts/commit.sh "<msg>" --no-merge` to commit and push the branch without merging. If the repository's `commit.sh` does not open a PR automatically under `--no-merge`, run `gh pr create --base main --head <branch> --title "<msg>" --body "..."` to open one. Post the 4-part plain-English briefing and wait for the user to reply `merge`. Once approved, re-run `bash scripts/commit.sh "<msg>"` on the clean branch to merge, sync `main`, and run any repo post-merge checks.
  - **Autonomous (ship when green):** Only when a plan is locked in and the user explicitly says *"ship it"*, *"full autonomy"*, or *"merge when green"*, run `bash scripts/commit.sh "<msg>"` end-to-end without pausing, then post the same 4-part briefing.
- **4-part plain-English briefing:** Deliver this before merge (default mode) or right after merge (autonomous mode), following `write-like-me`:
  1. **What changed:** 2–3 plain sentences explaining what is new.
  2. **Why we built it:** What problem it removes from the user's workflow.
  3. **How it works:** Simple step-by-step of what happens when triggered, plus what it will *not* touch.
  4. **Undo line:** One line with the rollback or `git revert <sha>` command (or the PR link if not yet merged).
  - Keep raw commit SHAs, file lists, and test counts in `walkthrough.md` or the PR body and link to it instead of dumping them in chat.
- **Feature flags:** Do not add feature flags by default — ship changes turned on immediately and rely on logging, review, and `git revert <sha>` (or `scripts/rollback.sh`). Reserve flags strictly for special-case autonomous triggers (for example, background jobs that mutate external state, modify remote documents, or spin up cloud resources on their own). Any such flag must be temporary and removed once stable (~2 weeks).
- **Backups:** If a repository's `scripts/commit.sh` configures automatic pre-merge backups, they cover local repository data only — never external cloud services or remote accounts.
