"""Run one local coding CLI and return a bounded reply to the caller."""

import argparse
import os
from pathlib import Path
import signal
import subprocess
import sys
import tempfile


def agent(name):
    name = name.strip().lower()
    return {"antigravity": "agy", "antigravity cli": "agy", "claude code": "claude",
            "gemini cli": "gemini", "codex cli": "codex"}.get(name, name)


def command(target, readonly, prompt):
    if target == "codex":
        return ["codex", "exec", "--ephemeral", "--sandbox",
                "read-only" if readonly else "workspace-write", "-"], prompt
    if target == "claude":
        return ["claude", "-p", "--no-session-persistence", "--permission-mode",
                "plan" if readonly else "acceptEdits"], prompt
    if target == "gemini":
        return ["gemini", "--approval-mode", "plan" if readonly else "auto_edit",
                "-p", "Complete the assignment supplied on stdin."], prompt
    return ["agy", "--mode", "plan" if readonly else "accept-edits", "-p", prompt], ""


def tail(stream, limit):
    stream.seek(max(0, stream.tell() - limit))
    return stream.read().decode(errors="replace").strip()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--to", type=agent, choices=["claude", "codex", "gemini", "agy"], required=True)
    parser.add_argument("--delegator", type=agent, required=True)
    parser.add_argument("--dir", type=Path, default=Path.cwd())
    parser.add_argument("--read-only", action="store_true")
    parser.add_argument("--timeout", type=int, default=600)
    args = parser.parse_args()
    if os.environ.get("DELEGATE_TASK_ACTIVE") or args.to == args.delegator:
        parser.error("Nested or self delegation is disabled.")
    if not args.delegator or args.timeout < 1 or not args.dir.is_dir():
        parser.error("Expected a caller, positive timeout and existing directory.")
    task = sys.stdin.read().strip()
    if not task:
        parser.error("Provide the assignment on stdin.")
    scope = "Read only. Do not modify files." if args.read_only else "Edit only assigned paths."
    prompt = (
        f"One assignment from {args.delegator}. {scope} Follow local instructions. "
        "Preserve existing work. No further delegation, commits, pushes or publishing. "
        "Return at most 100 words covering result, paths, checks and blockers.\n\n" + task
    )
    argv, data = command(args.to, args.read_only, prompt)
    with tempfile.TemporaryFile() as out, tempfile.TemporaryFile() as err:
        try:
            child = subprocess.Popen(
                argv, cwd=args.dir, stdin=subprocess.PIPE, stdout=out, stderr=err,
                env={**os.environ, "DELEGATE_TASK_ACTIVE": "1"}, start_new_session=True,
            )
        except OSError as exc:
            print(f"Cannot start {args.to}: {exc}", file=sys.stderr)
            return 127
        try:
            child.communicate(data.encode(), timeout=args.timeout)
        except (subprocess.TimeoutExpired, KeyboardInterrupt) as exc:
            try:
                os.killpg(child.pid, signal.SIGKILL)
            except ProcessLookupError:
                pass
            child.wait()
            print("Worker interrupted. Check partial edits and backend activity before retrying.",
                  file=sys.stderr)
            return 124 if isinstance(exc, subprocess.TimeoutExpired) else 130
        reply = tail(out, 1600)
        if child.returncode or not reply:
            print(tail(err, 600) or reply or "No worker reply.", file=sys.stderr)
            return child.returncode or 1
        print(reply)
        return 0


if __name__ == "__main__":
    sys.exit(main())
