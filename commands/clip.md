---
description: Read the clipboard aloud (pause with /narrator:pause, resume with /narrator:continue)
allowed-tools: Bash
---

# Speak the Clipboard

Read all the text on the clipboard aloud, even if narrator is turned off. It is read paragraph by paragraph in the background, so `/narrator:pause` and `/narrator:continue` work on it.

```bash
bash "${CLAUDE_PLUGIN_ROOT}/hooks/scripts/speak-clipboard.sh"
```

## Important

- Do NOT read the clipboard yourself (no `pbpaste`, no printing it): the script sends it straight to the speech daemon so the contents stay out of the conversation.
- Reply with one short line: the status line the script printed Nothing more.
