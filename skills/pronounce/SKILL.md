---
name: pronounce
description: This skill should be used when the user says narrator "mispronounces", "says X wrong", "butchers", "sounds horrible saying", asks "how do you pronounce", or wants to "fix the pronunciation" of a word or name in narrator's speech.
---

# Fix a Pronunciation

Follow the steps of the `/narrator:pronounce` command (`${CLAUDE_PLUGIN_ROOT}/commands/pronounce.md`): show what Kokoro says now with `~/.claude-narrator-venv/bin/python3 "${CLAUDE_PLUGIN_ROOT}/hooks/scripts/pronounce.py" show WORD`, choose phonemes (or use the user's respelling), save with `pronounce.py set WORD '/PHONEMES/'` (add `--local` if the user wants it for this project only), and speak a test sentence with `speak.sh --force`.
