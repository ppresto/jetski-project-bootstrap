#!/usr/bin/env bash
# Roll main back N ships (1-4) by restoring the exact tree from origin/main~N and shipping
# that restore as a normal PR through commit.sh. No force-push; history stays intact.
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
