---
name: produce-own-take
description: >
  Produces a complete, independently researched document on the same topic as another agent's
  output, such as a plan, analysis, or guide. Works with content inlined in the conversation or
  read from disk.
argument-hint: "[--file-path=<path>] [--file]"
---

# Produce Own Take

Produce your own complete take on the same topic as another agent's output, informed by having seen theirs. Ground the work in your own research and deliver a standalone version that can be compared directly with the original.

---

## Arguments

- **`--file-path=<path>`** *(optional)* identifies the reference document or directory. If a directory, read all files within it. When omitted, work from content inlined in the conversation.
- **`--file`** *(optional flag)* saves the output to a markdown file.

## Examples

    /produce-own-take ## Migration Plan\n### Phase 1: Add new auth tables\n...
    /produce-own-take --file-path=agents/codex/plans/auth-migration.md
    /produce-own-take --file-path=agents/codex/system-analysis/ --file
    /produce-own-take --file-path=agents/antigravity/plans/api-redesign.md --file

---

## Process

### 1. Identify the original work

- If `--file-path` was given, read the document(s) at that path.
- Otherwise, look in the conversation for inlined content. If nothing is identifiable, ask the user.

Read the original thoroughly. If feedback or critique on the original is also available (in conversation or alongside the file), absorb it as useful signal about where the original may be weak and verify its findings independently.

### 2. Build your own understanding

Go to the primary sources yourself.

- Read the codebase, configs, APIs, docs, or other material the original document was about.
- Form your own mental model of the problem space.
- Identify things the original got right, got wrong, and missed entirely.

### 3. Produce your take

Write a complete, standalone document on the same topic. Match the general category of the original (plan produces a plan, analysis produces an analysis, guide produces a guide). Choose the structure and scope that your research supports.

- Stand on its own so someone reading only your document gets a complete picture.
- Reflect your independent analysis and reasoning about the problem.
- Incorporate what the original got right.
- Diverge where your own research leads you to a different conclusion.

Produce the complete document even if your research supports the original approach. At the end, include a short **Divergence notes** section highlighting any significant differences and why they matter. Keep it factual so the user can compare both takes and make a decision.

### 4. Output or save

- By default, output directly in the conversation. Omit the metadata header.
- With `--file`, include the metadata header `*Generated: $CURRENT_TIME("YYYY-MM-DD HH:MM") | Author: $AGENT_NAME | Source: <path if from file, otherwise "inlined content">*`. Write to `$AGENT_LOCAL_DIR/own-takes/$CURRENT_TIME("YYYYMMDDHHMM")-<descriptive-slug>.md`. Tell the user where it was saved.
