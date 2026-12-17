#!/usr/bin/env python3
"""Weekly Jetski chat cleanup: archive, then delete, old conversations.

- Top-level chats idle > 30 days (from ConversationService/ListConversations updateTime).
- Subagent (unlisted) chats idle > 7 days (by last-modified time of their files).
- Each chat is archived to ~/.jetski_archive/<YYYY-MM>/<date>_<slug>_<id>.tar.gz
  (compact transcript + top-level .md / .url.json artifacts only), indexed in
  ~/.jetski_archive/index.jsonl and INDEX.md, and deleted via DeleteConversation
  ONLY after the archive is verified readable.
- Archives older than 90 days are removed.

Dry run by default. Pass --apply to archive + delete.
Must run inside Jetski (needs ANTIGRAVITY_LS_ADDRESS + ANTIGRAVITY_CSRF_TOKEN).
"""
from __future__ import annotations

import argparse
import io
import json
import os
import re
import shutil
import sys
import tarfile
import time
import urllib.error
import urllib.request
from datetime import datetime, timedelta, timezone
from pathlib import Path

JET = Path.home() / ".gemini" / "jetski"
BRAIN = JET / "brain"
CONVS = JET / "conversations"
ARCHIVE = Path.home() / ".jetski_archive"
INDEX_JSONL = ARCHIVE / "index.jsonl"
INDEX_MD = ARCHIVE / "INDEX.md"


def api(method: str, body: dict, timeout: int = 120) -> dict:
    addr = os.environ["ANTIGRAVITY_LS_ADDRESS"]
    tok = os.environ["ANTIGRAVITY_CSRF_TOKEN"]
    req = urllib.request.Request(
        f"http://{addr}/jetski.product.v1.ConversationService/{method}",
        data=json.dumps(body).encode(),
        headers={"Content-Type": "application/json", "Connect-Protocol-Version": "1", "x-codeium-csrf-token": tok},
    )
    with urllib.request.urlopen(req, timeout=timeout) as r:
        return json.loads(r.read() or b"{}")


def list_conversations() -> list[dict]:
    out, tok = [], None
    while True:
        body: dict = {"pageSize": 25, "includeArchived": True}
        if tok:
            body["pageToken"] = tok
        for attempt in range(2):
            try:
                res = api("ListConversations", body, timeout=180)
                break
            except TimeoutError:
                if attempt == 1:
                    raise
                time.sleep(5)
        out += res.get("conversations", [])
        tok = res.get("nextPageToken")
        if not tok:
            return out


def parse_ts(s: str | None) -> datetime | None:
    if not s:
        return None
    s = s.replace("Z", "")
    if "." in s:
        head, frac = s.split(".", 1)
        s = f"{head}.{frac[:6]}"
    return datetime.fromisoformat(s).replace(tzinfo=timezone.utc)


def last_touch(cid: str) -> float:
    """Newest mtime across the conversation's db and brain dir (shallow + logs)."""
    cands = [CONVS / f"{cid}.db", BRAIN / cid, BRAIN / cid / ".system_generated" / "logs"]
    mt = 0.0
    for p in cands:
        try:
            mt = max(mt, p.stat().st_mtime)
        except OSError:
            pass
    return mt


def first_prompt(cid: str) -> str:
    t = BRAIN / cid / ".system_generated" / "logs" / "transcript.jsonl"
    fallback = ""
    try:
        with t.open(encoding="utf-8", errors="replace") as fh:
            for i, line in enumerate(fh):
                d = json.loads(line)
                txt = str(d.get("content") or "")
                txt = re.sub(r"^The following is a <SYSTEM_MESSAGE>.*?attention to\.", " ", txt, flags=re.S)
                txt = " ".join(re.sub(r"<[^>]+>", " ", txt).split())
                if d.get("type") == "USER_INPUT":
                    return txt[:200]
                if not fallback and txt:
                    fallback = txt[:200]
                if i > 5:
                    break
    except Exception:
        pass
    return fallback


def load_summary_meta() -> tuple[dict[str, str], set[str]]:
    """Read-only: Jetski's own title index + parent links (conversation_summaries.db)."""
    titles: dict[str, str] = {}
    children: set[str] = set()
    db = JET / "conversation_summaries.db"
    try:
        import sqlite3

        con = sqlite3.connect(f"file:{db}?mode=ro", uri=True)
        titles = {r[0]: r[1] or "" for r in con.execute("select conversation_id, title from conversation_summaries")}
        try:
            children = {r[0] for r in con.execute("select conversation_id from conversation_parents")}
        except Exception:
            children = set()
        con.close()
    except Exception:
        pass
    return titles, children


def dir_bytes(p: Path) -> int:
    if not p.exists():
        return 0
    if p.is_file():
        return p.stat().st_size
    n = 0
    for f in p.rglob("*"):
        try:
            if f.is_file() and not f.is_symlink():
                n += f.stat().st_size
        except OSError:
            pass
    return n


def slugify(s: str) -> str:
    return (re.sub(r"[^a-z0-9]+", "-", s.lower()).strip("-")[:50]) or "untitled"


def build_archive(cid: str, title: str, when: datetime, kind: str, summary: str) -> Path | None:
    bdir = BRAIN / cid
    members: list[tuple[Path, str]] = []
    t = bdir / ".system_generated" / "logs" / "transcript.jsonl"
    if t.exists():
        members.append((t, "transcript.jsonl"))
    if bdir.exists():
        for f in sorted(bdir.iterdir()):
            if f.is_file() and (f.suffix == ".md" or f.name.endswith(".url.json")):
                members.append((f, f"artifacts/{f.name}"))
    meta = {"id": cid, "title": title, "kind": kind, "last_active": when.isoformat(), "summary": summary,
            "archived_at": datetime.now(timezone.utc).isoformat()}
    dest = ARCHIVE / when.strftime("%Y-%m") / f"{when.strftime('%Y-%m-%d')}_{slugify(title)}_{cid}.tar.gz"
    dest.parent.mkdir(parents=True, exist_ok=True)
    with tarfile.open(dest, "w:gz", compresslevel=9) as tar:
        data = json.dumps(meta, indent=2).encode()
        ti = tarfile.TarInfo("meta.json")
        ti.size = len(data)
        ti.mtime = int(time.time())
        tar.addfile(ti, io.BytesIO(data))
        for src, arc in members:
            tar.add(str(src), arcname=arc)
    # verify readable
    with tarfile.open(dest, "r:gz") as tar:
        names = tar.getnames()
    if "meta.json" not in names:
        return None
    return dest


def load_index() -> list[dict]:
    if not INDEX_JSONL.exists():
        return []
    rows = []
    for line in INDEX_JSONL.read_text(encoding="utf-8").splitlines():
        try:
            rows.append(json.loads(line))
        except Exception:
            pass
    return rows


def save_index(rows: list[dict]) -> None:
    ARCHIVE.mkdir(parents=True, exist_ok=True)
    rows = sorted(rows, key=lambda r: r.get("last_active", ""), reverse=True)
    INDEX_JSONL.write_text("".join(json.dumps(r) + "\n" for r in rows), encoding="utf-8")
    lines = ["# Jetski chat archive (90-day retention)", "",
             "Search: `grep -i \"<topic>\" ~/.jetski_archive/INDEX.md` · full text: `zgrep -il \"<word>\" ~/.jetski_archive/*/*.tar.gz`", "",
             "| Last active | Kind | Title | Summary | Archive |", "|---|---|---|---|---|"]
    for r in rows:
        summ = (r.get("summary") or "").replace("|", "/")[:140]
        title = (r.get("title") or "").replace("|", "/")[:70]
        lines.append(f"| {r.get('last_active','')[:10]} | {r.get('kind','')} | {title} | {summ} | `{r.get('archive','')}` |")
    INDEX_MD.write_text("\n".join(lines) + "\n", encoding="utf-8")


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--apply", action="store_true", help="Archive + delete (default: dry run).")
    ap.add_argument("--top-days", type=int, default=30)
    ap.add_argument("--sub-days", type=int, default=7)
    ap.add_argument("--archive-days", type=int, default=90)
    ap.add_argument("--exact-size", action="store_true", help="Walk brain/ to estimate exact bytes freed (slow on large backlogs).")
    ap.add_argument("--limit", type=int, default=0, help="Process at most N chats (0 = all).")
    args = ap.parse_args()

    self_id = os.environ.get("JETSKI_CONVERSATION_ID", "")
    now = datetime.now(timezone.utc)
    convs = list_conversations()
    listed = {c["id"]: c for c in convs}
    running_roots = {c.get("metadata", {}).get("rootConversationId") for c in convs
                     if c.get("state", {}).get("runState") == "RUN_STATE_RUNNING"}

    targets: list[dict] = []
    for c in convs:
        cid = c["id"]
        st = c.get("state", {})
        if cid == self_id or st.get("runState") == "RUN_STATE_RUNNING" or cid in running_roots:
            continue
        upd = parse_ts(st.get("updateTime")) or parse_ts(c.get("metadata", {}).get("createTime"))
        if upd and upd < now - timedelta(days=args.top_days):
            targets.append({"id": cid, "kind": "chat", "when": upd,
                            "title": c.get("annotations", {}).get("title") or "untitled"})

    sub_cut = time.time() - args.sub_days * 86400
    top_cut = time.time() - args.top_days * 86400
    titles, children = load_summary_meta()
    on_disk = {p.stem for p in CONVS.glob("*.db")}
    for cid in sorted(on_disk - set(listed)):
        if cid == self_id:
            continue
        mt = last_touch(cid)
        # Hidden helper chat = not in the user's list AND (has a parent link OR has no title).
        # Anything unlisted but titled is treated like a normal chat (30-day rule) to be safe.
        is_helper = cid in children or not titles.get(cid, "")
        cut = sub_cut if is_helper else top_cut
        if mt and mt < cut:
            fp = first_prompt(cid)
            title = titles.get(cid) or (("subagent: " + fp[:60]) if fp else "subagent")
            targets.append({"id": cid, "kind": "subagent" if is_helper else "chat",
                            "when": datetime.fromtimestamp(mt, timezone.utc), "title": title})

    targets.sort(key=lambda t: t["when"])
    # Skip chats already archived as orphans (Jetski 404s on them; files kept, never hand-deleted).
    known_orphans = {r.get("id") for r in load_index() if str(r.get("kind", "")).startswith("orphan")}
    targets = [t for t in targets if t["id"] not in known_orphans]
    if args.limit:
        targets = targets[: args.limit]
    n_chat = sum(t["kind"] == "chat" for t in targets)
    if args.exact_size:
        est = sum(dir_bytes(BRAIN / t["id"]) + dir_bytes(CONVS / f"{t['id']}.db") for t in targets)
        size_lbl = f"est_free={est / 1e9:.2f} GB"
    else:
        est_db = 0
        for t in targets:
            try:
                est_db += (CONVS / f"{t['id']}.db").stat().st_size
            except OSError:
                pass
        size_lbl = f"est_db={est_db / 1e9:.2f} GB"
    print(f"listed={len(convs)} targets={len(targets)} (chats>{args.top_days}d={n_chat}, "
          f"subagents>{args.sub_days}d={len(targets) - n_chat}) {size_lbl}", flush=True)

    # archive expiry
    rows = load_index()
    exp_cut = (now - timedelta(days=args.archive_days)).isoformat()
    expired = [r for r in rows if r.get("last_active", "") < exp_cut]
    print(f"archive: {len(rows)} indexed, {len(expired)} older than {args.archive_days}d", flush=True)

    if not args.apply:
        for t in targets[-5:]:
            print("  ", t["when"].date(), t["kind"], t["title"][:70])
        print("DRY RUN — pass --apply to archive + delete.")
        return 0

    free_before = shutil.disk_usage(JET).free
    for r in expired:
        try:
            (ARCHIVE / r["archive"]).unlink(missing_ok=True)
        except Exception:
            pass
    rows = [r for r in rows if r not in expired]

    ok = fail = leftover = orphan = 0
    for t in targets:
        cid = t["id"]
        summary = first_prompt(cid)
        kind = t["kind"]
        try:
            dest = build_archive(cid, t["title"], t["when"], t["kind"], summary)
            if not dest:
                raise RuntimeError("archive verify failed")
            try:
                api("DeleteConversation", {"conversationId": cid})
            except urllib.error.HTTPError as he:
                if he.code != 404:
                    raise
                # Jetski no longer tracks this chat (files only). Keep the archive, mark it, never hand-delete.
                kind = "orphan-" + t["kind"]
                orphan += 1
        except Exception as e:  # noqa: BLE001
            fail += 1
            print(f"FAIL {cid} {t['kind']}: {e}", flush=True)
            continue
        rows = [r for r in rows if r.get("id") != cid]
        rows.append({"id": cid, "kind": kind, "title": t["title"], "summary": summary,
                     "last_active": t["when"].isoformat(), "archive": str(dest.relative_to(ARCHIVE))})
        if not kind.startswith("orphan"):
            ok += 1
            if (CONVS / f"{cid}.db").exists() or (BRAIN / cid).exists():
                leftover += 1
    save_index(rows)
    freed_gb = (shutil.disk_usage(JET).free - free_before) / 1e9
    print(f"ARCHIVED+DELETED={ok} ORPHANS_ARCHIVED_NOT_DELETED={orphan} FAILED={fail} "
          f"LEFTOVER_FILES={leftover} archive_index={len(rows)} disk_freed_gb={freed_gb:.2f}", flush=True)
    return 0 if fail == 0 else 1


if __name__ == "__main__":
    sys.exit(main())
