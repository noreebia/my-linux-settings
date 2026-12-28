"""List workspace sessions or read a bounded window of visible conversation text."""

import argparse
from collections import deque
from datetime import datetime, timezone
import json
import os
from pathlib import Path
import re
import sys


def records(path):
    with path.open("rb") as stream:
        for line in stream:
            try:
                row = json.loads(line)
            except (ValueError, UnicodeError):
                print(f"Skipped invalid record in {path.name}", file=sys.stderr)
                continue
            if isinstance(row, dict):
                yield row


def matches(value, workspace):
    return (isinstance(value, str) and Path(value).is_absolute()
            and Path(value).resolve() == workspace)


def sessions(agent, workspace):
    home = Path.home()
    if agent == "antigravity":
        base = home / ".gemini/antigravity-cli"
        ids = set()
        for row in records(base / "history.jsonl"):
            sid = row.get("conversationId")
            if (matches(row.get("workspace"), workspace) and isinstance(sid, str)
                    and re.fullmatch(r"[\w-]+", sid)):
                ids.add(sid)
        for sid in ids:
            logs = base / "brain" / sid / ".system_generated/logs"
            for name in ("transcript.jsonl", "transcript_full.jsonl"):
                path = logs / name
                if path.is_file():
                    yield sid, path
                    break
        return

    if agent == "codex":
        base = Path(os.environ.get("CODEX_HOME") or home / ".codex") / "sessions"
        paths = base.rglob("rollout-*.jsonl")
    else:
        base = Path(os.environ.get("CLAUDE_CONFIG_DIR") or home / ".claude") / "projects"
        paths = base.glob("*/*.jsonl")
    if not base.is_dir():
        raise SystemExit(f"Missing history directory: {base}")
    for path in paths:
        for row in records(path):
            if agent == "codex":
                if row.get("type") != "session_meta":
                    break
                meta = row["payload"]
                source = meta.get("source")
                if isinstance(source, dict) and "subagent" in source:
                    break
                sid = meta.get("id") or meta.get("session_id")
            else:
                if not row.get("cwd"):
                    continue
                if row.get("isSidechain"):
                    break
                meta, sid = row, row.get("sessionId") or path.stem
            if sid and matches(meta.get("cwd"), workspace):
                yield sid, path
            break


def visible_text(agent, row):
    kind = row.get("type")
    if agent == "antigravity":
        role = {"USER_INPUT": "user", "PLANNER_RESPONSE": "assistant"}.get(kind)
        body = row.get("content") or ""
        if role == "user" and "<USER_REQUEST>" in body:
            body = body.partition("<USER_REQUEST>")[2].partition("</USER_REQUEST>")[0]
        return role, body
    if agent == "codex":
        msg = row.get("payload") or {}
        if kind != "response_item" or msg.get("type") != "message":
            return None, ""
        role = msg.get("role")
    else:
        if row.get("isSidechain") or row.get("isMeta"):
            return None, ""
        msg = row.get("message") or {}
        role = kind
    if role not in ("user", "assistant"):
        return None, ""
    body = msg.get("content", "")
    if isinstance(body, list):
        body = "\n".join(block["text"] for block in body
                         if block.get("type") in ("text", "input_text", "output_text"))
    if role == "user" and body.lstrip().startswith((
        "# AGENTS.md instructions", "<environment_context>", "<permissions instructions>",
        "<local-command-", "<command-name>", "<system-reminder>", "<skill>")):
        return None, ""
    return role, body


# Conservative line filtering. Free-form conversation can still contain private data.
SENSITIVE = re.compile(
    r"(?i)password|passphrase|api[ _-]?(key|token)|access[ _-]?token|authorization:"
    r"|\bbearer\s|\b(token|secret)\s*[:=]|\b(sk-|gh[pousr]_|glpat-|xox[baprs]-)"
    r"|[a-z0-9_+/=-]{28,}|://[^/\s]+:[^/\s]+@"
)


def read_window(agent, path, count, before):
    window = deque(maxlen=count)
    for number, row in enumerate(records(path), 1):
        if before and number >= before:
            break
        role, body = visible_text(agent, row)
        if role and body.strip():
            lines = ["[redacted]" if SENSITIVE.search(line) else line
                     for line in body.strip().splitlines()]
            text = "\n".join(lines)
            if len(text) > 3000:
                text = text[:1500] + "\n[truncated]\n" + text[-1500:]
            window.append(dict(record=number, role=role, text=text))
    if not window:
        raise SystemExit("No visible messages in this window.")
    for item in window:
        print(json.dumps(item, ensure_ascii=False))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--from", dest="agent", required=True,
                        choices=("claude", "codex", "antigravity", "agy"))
    parser.add_argument("--dir", type=Path, default=Path.cwd())
    parser.add_argument("--session")
    parser.add_argument("--count", type=int, default=12)
    parser.add_argument("--before", type=int)
    args = parser.parse_args()
    args.dir = args.dir.expanduser()
    if not args.dir.is_dir() or not 1 <= args.count <= 50:
        parser.error("Expected an existing directory and count between 1 and 50.")
    agent = "antigravity" if args.agent == "agy" else args.agent
    candidates = [(path.stat().st_mtime, sid, path)
                  for sid, path in sessions(agent, args.dir.resolve())
                  if args.session is None or sid == args.session]
    if not candidates:
        raise SystemExit("No matching local transcript in this workspace.")
    if args.session is None:
        for stamp, sid, _ in sorted(candidates, reverse=True)[:args.count]:
            print(datetime.fromtimestamp(stamp, timezone.utc).isoformat(), sid)
    elif len(candidates) == 1:
        read_window(agent, candidates[0][2], args.count, args.before)
    else:
        raise SystemExit("Multiple transcripts match this session ID.")


if __name__ == "__main__":
    try:
        main()
    except OSError as error:
        raise SystemExit(str(error)) from error
