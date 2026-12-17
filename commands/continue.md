---
description: Continue reading the last file where it stopped
allowed-tools: Bash
---

# Continue Reading

Resume the last `/narrator:file` reading at the paragraph where it was paused (by `/narrator:pause`, by typing, or by `/narrator:hush`).

```bash
python3 "${CLAUDE_PLUGIN_ROOT}/hooks/scripts/read-file.py" --resume
```

Reply with one short line: the status line the script printed.
