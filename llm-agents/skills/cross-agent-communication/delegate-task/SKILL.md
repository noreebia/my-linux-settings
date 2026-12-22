---
name: delegate-task
description: Delegates a bounded task to another local coding agent and verifies the result while keeping the caller's context small.
argument-hint: "--to=<agent> [--delegator=<caller>] [--task=<goal>] [--dir=<path>] [--read-only] [--timeout=<seconds>]"
---

# Delegate Task

Use a separate CLI session for the expensive work. You own integration and the final answer.
This saves caller context and consumes the worker's quota. Use only a provider the user has
authorized for this workspace.

## Arguments

- `--to=<agent>` selects the worker. Use `claude`, `codex`, `gemini`, or `agy` (alias
  `antigravity`). Infer from an explicit request or ask if unclear.
- `--delegator=<caller>` identifies the current agent. Default to your own product name.
  Any caller with shell access works. Never launch the caller as the worker.
- `--task=<goal>` defaults to the pending request. Ask if no task is apparent.
- `--dir=<path>` defaults to the user's current project directory.
- `--read-only` requests analysis in plan or read-only mode. Use it whenever edits are
  outside the request. Plan mode is not a filesystem sandbox.
- `--timeout=<seconds>` defaults to 600. Allow longer for large jobs.

## Examples

    $delegate-task --to=agy --task="Create the deck material in src/world/DeckMaterial.ts"
    /delegate-task --to=codex --delegator=claude --read-only --task="Find the cause of the failing test"
    /delegate-task --to=gemini --dir=./frontend --timeout=900
    $delegate-task --to=claude --delegator=gemini --task="Add parser regression tests"

## Handoff

1. Pick one independent deliverable. Note pre-existing changes in its paths. Give the worker
   the goal, permitted paths, constraints, relevant entry points and a focused acceptance check.
   Let it inspect local files. Omit secrets, chat history, large diffs and logs.
2. Resolve `scripts/delegate.py` relative to this SKILL.md. Run it from the project, substituting
   the actual caller and worker and passing applicable directory, timeout and read-only flags.
   Send the brief on stdin via a quoted heredoc. Keep the task out of shell syntax.

   ```sh
   python3 "$skill_dir/scripts/delegate.py" --delegator=codex --to=agy <<'BRIEF'
   Create only src/world/DeckMaterial.ts. Export createDeckMaterial() returning a Three.js
   MeshStandardMaterial. Generate tileable graphite panels locally. No new dependencies.
   Check TypeScript compatibility. I will wire it into CastleMap.ts.
   BRIEF
   ```

3. Wait on the same process, with a host timeout longer than the helper's. Work only on
   disjoint paths meanwhile. Keep progress output out of context. For another CLI, check its
   local help for a noninteractive mode with equivalent permissions and cap the reply similarly.
   Never silently switch providers or bypass approvals.
4. Check the actual output and run the narrow acceptance check. A timeout or missing reply
   can leave edits or a running backend session. Check both before retrying or taking over.
   Preserve partial work and avoid duplicate launches. Report the outcome, verification and
   any remaining blocker briefly. Do not replay the transcript.
