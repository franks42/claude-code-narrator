---
name: clip
description: This skill should be used when the user asks to "read the clipboard", "speak the clipboard", "read what I copied", "say what's on the clipboard", or wants narrator to read copied text aloud.
---

# Speak the Clipboard

Speak whatever text is on the clipboard, even if narrator is turned off.

If the user wants all of it ("read the whole thing", "don't cut it"), pass `--all`; otherwise the text is cut to `max_chars` at a sentence end.

```bash
bash "${CLAUDE_PLUGIN_ROOT}/hooks/scripts/speak-clipboard.sh"
```

or:

```bash
bash "${CLAUDE_PLUGIN_ROOT}/hooks/scripts/speak-clipboard.sh" --all
```

## Important

- Do NOT read the clipboard yourself (no `pbpaste`, no printing it): the script sends it straight to the speech daemon so the contents stay out of the conversation.
- Reply with one short line: the status line the script printed. Nothing more — in summary mode your reply is spoken after the clipboard text.
