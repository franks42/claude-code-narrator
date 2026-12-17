---
name: clip
description: This skill should be used when the user asks to "read the clipboard", "speak the clipboard", "read what I copied", "say what's on the clipboard", or wants narrator to read copied text aloud.
---

# Speak the Clipboard

Read all the text on the clipboard aloud, even if narrator is turned off. It is read paragraph by paragraph in the background; "pause" and "continue" work on it (see the read-file skill).

```bash
bash "${CLAUDE_PLUGIN_ROOT}/hooks/scripts/speak-clipboard.sh"
```

## Important

- Do NOT read the clipboard yourself (no `pbpaste`, no printing it): the script sends it straight to the speech daemon so the contents stay out of the conversation.
- Reply with one short line: the status line the script printed. Nothing more.
