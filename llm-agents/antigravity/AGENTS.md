# Antigravity CLI Assets Guide

`llm-agents/configuration/configure_antigravity.sh` deploys this subtree's Antigravity CLI runtime assets into `~/.gemini/antigravity-cli/`.

## Contents

- `settings.json`: merged into `~/.gemini/antigravity-cli/settings.json`; source keys overwrite existing keys, while existing-only keys (such as `trustedWorkspaces`, `permissions`, `colorScheme`, and local state) are preserved.
- `statuslines/`: shell statusline implementations. `settings.json` currently points at `~/.gemini/antigravity-cli/statuslines/default.sh`.
- `skills/`: Antigravity-only skills and deliberate Antigravity variants. These are deployed to `~/.gemini/config/skills/` after the shared skill source and may intentionally override a shared skill with the same directory name.

Shared instructions and skills live in `../AGENTS_GLOBAL.md` and `../skills/` and are deployed separately to `~/.gemini/config/` by the Antigravity updater.

## Editing Rules

- Keep `settings.json` free of user-specific secrets and machine-local paths. Omit keys set to their defaults because `agy` strips default-valued keys when normalizing `settings.json` on startup.
- Statusline scripts must tolerate missing tools or missing JSON fields and always exit 0 cleanly; `agy` disables a statusline for the session after 30 consecutive failures.
- Keep shared behavior in `../skills/`; use `skills/` here only for Antigravity-only behavior or deliberate Antigravity variants.
- After changing `settings.json`, validate with `jq . llm-agents/antigravity/settings.json` when `jq` is available.
- After changing a statusline script, run `bash -n <script>` at minimum.
