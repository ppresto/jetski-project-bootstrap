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
