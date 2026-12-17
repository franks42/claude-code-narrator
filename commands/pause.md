---
description: Pause reading a file aloud, keeping the place
allowed-tools: Bash
---

# Pause Reading

Pause the file being read by `/narrator:file`. The place is kept; `/narrator:continue` resumes at the interrupted paragraph.

```bash
python3 "${CLAUDE_PLUGIN_ROOT}/hooks/scripts/read-file.py" --pause
```

Reply with one short line: the status line the script printed.
