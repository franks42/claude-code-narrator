---
description: Fix how narrator pronounces a word (show, set, remove, list)
allowed-tools: Bash
---

# Fix a Pronunciation

Arguments: `<word> [<pronunciation>] [--local]`, or `list`, or `remove <word> [--local]`.

`<pronunciation>` is either exact phonemes in misaki/Kokoro notation between slashes (e.g. `/klˈOʒəɹ/`), or a respelling in plain words (e.g. `engine x`). Entries go in `~/.claude-code-narrator/pronunciations`, or with `--local` in `<cwd>/.claude-code-narrator/pronunciations`. Changes apply at once; no restart.

Script: `P="${CLAUDE_PLUGIN_ROOT}/hooks/scripts/pronounce.py"`; `show` needs the narrator venv python, the rest work with either.

## Steps

1. **Show** what Kokoro says now:

   ```bash
   ~/.claude-narrator-venv/bin/python3 "${CLAUDE_PLUGIN_ROOT}/hooks/scripts/pronounce.py" show WORD
   ```

2. **Choose the pronunciation.** If the user gave one, use it. Otherwise propose phonemes yourself, from how the word is really pronounced (its language of origin, the project's usage). Misaki notation is IPA with these single-letter diphthongs: `A` = eɪ (day), `I` = aɪ (my), `O` = oʊ (go), `W` = aʊ (now), `Y` = ɔɪ (boy); `ˈ` primary and `ˌ` secondary stress before the stressed vowel; `ɹ` for English r; `ᵊ` a light schwa. To check a guess, `show` a respelling (e.g. `show "strope vahfel"`) and reuse its phonemes.

3. **Save** it:

   ```bash
   python3 "${CLAUDE_PLUGIN_ROOT}/hooks/scripts/pronounce.py" set WORD '/PHONEMES/'          # add --local for this project only
   ```

4. **Speak** a short test sentence with the word, so the user can judge:

   ```bash
   echo "Here is WORD, as I say it now." | bash "${CLAUDE_PLUGIN_ROOT}/hooks/scripts/speak.sh" --force
   ```

5. Tell the user, in one or two lines, the before and after phonemes and that they can give a respelling or other phonemes if it still sounds wrong.

`list` shows all entries in effect and their files; `remove WORD` deletes the user's entry:

```bash
python3 "${CLAUDE_PLUGIN_ROOT}/hooks/scripts/pronounce.py" list
python3 "${CLAUDE_PLUGIN_ROOT}/hooks/scripts/pronounce.py" remove WORD
```
