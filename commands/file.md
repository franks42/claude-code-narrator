---
description: Read a whole text or Markdown file aloud (pause with /narrator:pause, resume with /narrator:continue)
allowed-tools: Bash
---

# Read a File Aloud

Read a whole text or Markdown file aloud, even if narrator is turned off. Markdown is cleaned for speech (code blocks, front matter and formatting are skipped).

Run the script with the path the user gave (relative paths are resolved against the current directory):

```bash
bash -c 'python3 "${CLAUDE_PLUGIN_ROOT}/hooks/scripts/read-file.py" "$1"' _ PATH
```

If no path was given, ask which file to read.

## Important

- Do NOT read the file yourself or print it: the script sends it straight to the speech daemon, and returns at once while reading continues in the background.
- Reply with one short line: the status line the script printed. Nothing more.
