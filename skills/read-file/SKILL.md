---
name: read-file
description: This skill should be used when the user asks narrator to "read this file aloud", "read me the README", "read docs/x.md out loud", or to "pause the reading", "stop reading for now", "continue reading", "keep reading", "resume", "where was I" for a file being read aloud.
---

# Read a File Aloud, Pause, Continue

All three use one script; it speaks even if narrator is turned off.

- **Read** a whole text or Markdown file (Markdown is cleaned for speech):

  ```bash
  bash -c 'python3 "${CLAUDE_PLUGIN_ROOT}/hooks/scripts/read-file.py" "$1"' _ PATH
  ```

- **Pause**, keeping the place (also for a clipboard reading):

  ```bash
  python3 "${CLAUDE_PLUGIN_ROOT}/hooks/scripts/read-file.py" --pause
  ```

- **Continue** where it stopped:

  ```bash
  python3 "${CLAUDE_PLUGIN_ROOT}/hooks/scripts/read-file.py" --resume
  ```

## Important

- Do NOT read the file yourself or print it: the script sends it straight to the speech daemon and returns at once while reading continues in the background.
- Reply with one short line: the status line the script printed. Nothing more.
