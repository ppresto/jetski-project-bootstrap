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
