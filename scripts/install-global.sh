#!/usr/bin/env bash
# Install generic global Jetski configs from jetski-global/ into $HOME/.gemini/config/.
# Usage:
#   bash scripts/install-global.sh           # install-if-missing (never overwrites existing)
#   bash scripts/install-global.sh --force   # back up existing targets to .backup/<ts>/ and replace
set -euo pipefail

FORCE=0
while [[ $# -gt 0 ]]; do
  case "$1" in
    --force)
      FORCE=1
      shift
      ;;
    *)
      echo "usage: bash scripts/install-global.sh [--force]" >&2
      exit 2
      ;;
  esac
done

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
REPO_NAME="$(basename "$REPO_ROOT")"
if [[ "$REPO_NAME" != "jetski-project-bootstrap" ]] && [[ "$FORCE" -ne 1 ]]; then
  echo "error: refusing to run from '$REPO_NAME' (expected 'jetski-project-bootstrap'). Run from ~/Projects/jetski-project-bootstrap or pass --force." >&2
  exit 1
fi

GLOBAL_SRC="$REPO_ROOT/jetski-global"
CONFIG_DIR="$HOME/.gemini/config"
BACKUP_DIR="$CONFIG_DIR/.backup/$(date +%Y%m%d-%H%M%S)"
BACKUP_CREATED=0

LINKED=0
RENDERED=0
SKIPPED=0
OK=0

ensure_backup_dir() {
  if [[ "$BACKUP_CREATED" -eq 0 ]]; then
    mkdir -p "$BACKUP_DIR" && chmod 700 "$BACKUP_DIR" || return 1
    BACKUP_CREATED=1
    echo "backup: $BACKUP_DIR"
  fi
}

link_item() {
  local src="$1" dst="$2" rel="$3"
  mkdir -p "$(dirname "$dst")"
  if [[ -L "$dst" && "$(readlink "$dst")" == "$src" ]]; then
    echo "ok: $rel (already linked)"
    OK=$((OK + 1))
    return 0
  fi
  if [[ -e "$dst" || -L "$dst" ]]; then
    if [[ "$FORCE" -eq 0 ]]; then
      echo "skip: $rel (exists)"
      SKIPPED=$((SKIPPED + 1))
      return 0
    fi
    ensure_backup_dir
    mkdir -p "$(dirname "$BACKUP_DIR/$rel")"
    mv "$dst" "$BACKUP_DIR/$rel"
  fi
  ln -s "$src" "$dst"
  echo "linked: $rel"
  LINKED=$((LINKED + 1))
}

render_template() {
  local tmpl="$1" dst="$2" rel="$3" mode="$4"
  shift 4
  if [[ -e "$dst" || -L "$dst" ]] && [[ "$FORCE" -eq 0 ]]; then
    echo "skip: $rel (exists)"
    SKIPPED=$((SKIPPED + 1))
    return 0
  fi

  local dst_dir tmp_file
  dst_dir="$(dirname "$dst")"
  mkdir -p "$dst_dir"

  if ! tmp_file="$(PYTHONDONTWRITEBYTECODE=1 python3 - "$tmpl" "$dst_dir" "$@" <<'PY'
import json
import os
import sys
import tempfile

tmpl_path, dst_dir, *pairs = sys.argv[1:]
with open(tmpl_path, "r", encoding="utf-8") as fp:
    content = fp.read()

for pair in pairs:
    placeholder, env_key = pair.split("=", 1)
    val = os.environ.get(env_key, "")
    encoded = json.dumps(val)[1:-1]
    content = content.replace(placeholder, encoded)

try:
    json.loads(content)
except json.JSONDecodeError as exc:
    sys.stderr.write(f"error: rendered JSON is invalid (line {exc.lineno}, col {exc.colno})\n")
    sys.exit(1)

fd, tmp_path = tempfile.mkstemp(prefix=".sidecar-tmp-", dir=dst_dir)
try:
    os.fchmod(fd, 0o600)
    with os.fdopen(fd, "w", encoding="utf-8") as tf:
        tf.write(content)
except BaseException:
    try:
        os.unlink(tmp_path)
    except OSError:
        pass
    raise

print(tmp_path)
PY
  )"; then
    echo "error: failed to render $rel" >&2
    return 1
  fi

  if [[ -e "$dst" || -L "$dst" ]]; then
    if ! ensure_backup_dir || ! mkdir -p "$(dirname "$BACKUP_DIR/$rel")" || ! mv "$dst" "$BACKUP_DIR/$rel"; then
      rm -f "$tmp_file"
      return 1
    fi
    if [[ "$mode" == "600" && -f "$BACKUP_DIR/$rel" && ! -L "$BACKUP_DIR/$rel" ]]; then
      if ! chmod 600 "$BACKUP_DIR/$rel"; then
        rm -f "$tmp_file"
        return 1
      fi
    fi
  fi

  if ! mv "$tmp_file" "$dst"; then
    rm -f "$tmp_file"
    return 1
  fi
  chmod "$mode" "$dst"
  echo "rendered: $rel"
  RENDERED=$((RENDERED + 1))
}

# 1. Symlink weekly cleanup script
link_item \
  "$GLOBAL_SRC/sidecars/weekly-jetski-cleanup/jetski_cleanup.py" \
  "$CONFIG_DIR/sidecars/weekly-jetski-cleanup/jetski_cleanup.py" \
  "sidecars/weekly-jetski-cleanup/jetski_cleanup.py"

# 2. Symlink global rules
for rule in "$GLOBAL_SRC"/rules/*.md; do
  [[ -f "$rule" ]] || continue
  base="$(basename "$rule")"
  link_item "$rule" "$CONFIG_DIR/rules/$base" "rules/$base"
done

# 3. Symlink global skill directories
for skill in "$GLOBAL_SRC"/skills/*; do
  [[ -d "$skill" ]] || continue
  base="$(basename "$skill")"
  link_item "$skill" "$CONFIG_DIR/skills/$base" "skills/$base"
done

# 4. Render weekly-jetski-cleanup/sidecar.json (mode 644)
RENDER_HOME="$HOME" \
render_template \
  "$GLOBAL_SRC/sidecars/weekly-jetski-cleanup/sidecar.json.tmpl" \
  "$CONFIG_DIR/sidecars/weekly-jetski-cleanup/sidecar.json" \
  "sidecars/weekly-jetski-cleanup/sidecar.json" \
  "644" \
  "__HOME__=RENDER_HOME"

# 5. Parse $HOME/.config/jetski-project-bootstrap/.env safely (no source/eval)
ENV_FILE="$HOME/.config/jetski-project-bootstrap/.env"
GCHAT_PROJECT_NUMBER=""
GCHAT_PUBSUB_SUBSCRIPTION=""
GCHAT_COMMAND=""

if [[ -f "$ENV_FILE" ]]; then
  while IFS= read -r line || [[ -n "$line" ]]; do
    line="${line%$'\r'}"
    [[ -z "${line//[[:space:]]/}" ]] && continue
    [[ "$line" =~ ^[[:space:]]*# ]] && continue
    [[ "$line" != *=* ]] && continue

    key="${line%%=*}"
    val="${line#*=}"

    key="${key#"${key%%[![:space:]]*}"}"
    key="${key%"${key##*[![:space:]]}"}"
    key="${key#export }"
    key="${key#"${key%%[![:space:]]*}"}"

    val="${val#"${val%%[![:space:]]*}"}"
    val="${val%"${val##*[![:space:]]}"}"
    if [[ ${#val} -ge 2 && "${val:0:1}" == '"' && "${val: -1}" == '"' ]]; then
      val="${val:1:${#val}-2}"
    elif [[ ${#val} -ge 2 && "${val:0:1}" == "'" && "${val: -1}" == "'" ]]; then
      val="${val:1:${#val}-2}"
    fi

    case "$key" in
      JETSKI_GCHAT_PROJECT_NUMBER) GCHAT_PROJECT_NUMBER="$val" ;;
      JETSKI_GCHAT_PUBSUB_SUBSCRIPTION) GCHAT_PUBSUB_SUBSCRIPTION="$val" ;;
      JETSKI_GCHAT_COMMAND) GCHAT_COMMAND="$val" ;;
    esac
  done < "$ENV_FILE"
fi

if [[ -z "$GCHAT_COMMAND" ]]; then
  GCHAT_COMMAND="/google/bin/releases/jetski-devs/jetski-sidecar-google-chat/google_chat"
fi

# 6. Render google_chat/sidecar.json (mode 600) only if both required vars are set
if [[ -z "$GCHAT_PROJECT_NUMBER" || -z "$GCHAT_PUBSUB_SUBSCRIPTION" ]]; then
  echo "skip: sidecars/google_chat/sidecar.json (set JETSKI_GCHAT_PROJECT_NUMBER and JETSKI_GCHAT_PUBSUB_SUBSCRIPTION in ~/.config/jetski-project-bootstrap/.env; see jetski-global/.env.example)"
  SKIPPED=$((SKIPPED + 1))
else
  RENDER_CMD="$GCHAT_COMMAND" \
  RENDER_PROJ="$GCHAT_PROJECT_NUMBER" \
  RENDER_SUB="$GCHAT_PUBSUB_SUBSCRIPTION" \
  render_template \
    "$GLOBAL_SRC/sidecars/google_chat/sidecar.json.tmpl" \
    "$CONFIG_DIR/sidecars/google_chat/sidecar.json" \
    "sidecars/google_chat/sidecar.json" \
    "600" \
    "__JETSKI_GCHAT_COMMAND__=RENDER_CMD" \
    "__JETSKI_GCHAT_PROJECT_NUMBER__=RENDER_PROJ" \
    "__JETSKI_GCHAT_PUBSUB_SUBSCRIPTION__=RENDER_SUB"
fi

echo "ok: global Jetski config install complete (linked=$LINKED, rendered=$RENDERED, skipped=$SKIPPED, ok=$OK)"
