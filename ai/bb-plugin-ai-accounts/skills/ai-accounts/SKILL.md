---
name: ai-accounts
description: Check which Codex and Claude Code login directories a BB checkout uses on the Mac running BB.
---

Run `bb ai-accounts` in a BB thread to check its checkout. Use `bb project list` and `bb ai-accounts --project <id>` to check a project's default checkout. Both print the login directories selected by `~/code/dotfiles/ai/ai_account.zsh`.

To check sign-in status, substitute the printed paths in these commands.

```sh
env CODEX_HOME='/path/from/CODEX_HOME' codex login status
env CLAUDE_CONFIG_DIR='/path/from/CLAUDE_CONFIG_DIR' claude auth status
```
