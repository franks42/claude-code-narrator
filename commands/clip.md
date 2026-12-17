---
description: Speak the clipboard contents aloud
allowed-tools: Bash
---

# Speak the Clipboard

Speak whatever text is on the clipboard, even if narrator is turned off.

Run the script. Pass `--all` only if the user gave `--all` (e.g. `/narrator:clip --all`); without it the text is cut to `max_chars` at a sentence end.

```bash
bash "${CLAUDE_PLUGIN_ROOT}/hooks/scripts/speak-clipboard.sh"
```

or, with `--all`:

```bash
bash "${CLAUDE_PLUGIN_ROOT}/hooks/scripts/speak-clipboard.sh" --all
```

## Important

- Do NOT read the clipboard yourself (no `pbpaste`, no printing it): the script sends it straight to the speech daemon so the contents stay out of the conversation.
- Reply with one short line: the status line the script printed (e.g. "Speaking clipboard: 420 characters."). Nothing more — in summary mode your reply is spoken after the clipboard text.
