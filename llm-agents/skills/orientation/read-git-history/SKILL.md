---
name: read-git-history
description: >
  Reads and skims a repository's Git history to build temporal context on recent work, design
  evolution, conventions, and active themes. The outcome is session orientation, not a written
  report.
---

# Read Git History

Read and skim the current repository's Git history deeply enough to understand how the project has
evolved and carry that temporal context into the rest of the current session. This skill pairs
naturally with `understand-directory-context` or `explore-codebase` to add trajectory and intent
to a structural understanding of the code.

## Boundaries

Stay read-only. Do not edit files, generate documentation, run `git fetch` or other network
commands, or mutate repository state. If the current directory is not a Git repository, has no
commits, or is a shallow clone with limited history, note that briefly and work within what is
available.

## Exploration

Orient broadly first: check the current branch, recent commit subjects, tags or release milestones
when present, and overall commit cadence. Decide heuristically how far back and how deeply to read
based on the repository's size, activity, and any focus the user mentioned in the prompt -- skim a
representative recent slice in a large repository, or scan most of the history in a small one.

Focus on what history adds beyond the current working tree. If the codebase or directory has
already been explored in this session, avoid re-reading files you already know unless a commit
diff clarifies why they look the way they do.

Let discoveries guide deeper reads:

- inspect commit messages and `--stat` summaries before opening full diffs;
- read targeted commit diffs (`git show`) selectively for architectural shifts, refactors,
  reverts, non-obvious bug fixes, or recent multi-commit work streams;
- skip bulky generated, vendored, lockfile, or mechanical formatting diffs unless they directly
  explain a decision.

Build a working mental model that covers, as applicable:

- recent momentum, active themes, and the direction of recent changes;
- major design decisions, trade-offs, and historical context behind current structure or quirks;
- repository conventions, including commit style, branching/merge patterns, and typical change
  boundaries;
- high-churn or sensitive areas (such as recent reverts or repeated fixes) to handle carefully in
  upcoming work.

Stop when you can explain the project's recent trajectory and the "why" behind its current shape
without another broad history pass.

## Completion

Respond briefly. Confirm the history scope read, summarize the repository's recent trajectory and
key takeaways in one to three sentences, and state that you are ready for what comes next. Mention
a material limitation (such as a shallow clone) only if it affects that readiness. Do not turn the
reply into a commit-by-commit log unless the user asks for one.
