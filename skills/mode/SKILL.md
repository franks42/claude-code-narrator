---
name: mode
description: This skill should be used when the user says narrator is "too chatty", "too talkative", asks to "only speak the summary", "summary mode", "speak less", "speak everything again", "full mode", or wants to change how many characters of the summary are spoken ("speak longer summaries", "max chars").
---

# Change Narrator Mode and Summary Length

Two settings:

- `mode` — what gets spoken:
  - **full** (default) — tool steps, text between tool calls, the final message, notifications and failures
  - **summary** — only the final message of each turn (the summary), notifications (permission prompts, waiting for input) and failures (the turn ended on an API error)
- `max_chars` — how much of the final message is spoken, cut at a sentence end. Default **1000**. **0** means no limit.

## Step 1: Determine Scope

Check if the user said "locally", "for this directory", "for this project", or similar. If so, changes apply to the **local** config file in the current working directory.

- **Global** (default): `~/.claude-code-narrator/config`
- **Local**: `<cwd>/.claude-code-narrator/config`

## Step 2: Get the Values

- "too chatty", "only the summary", "speak less" → `mode=summary`
- "speak everything", "full narration" → `mode=full`
- A length ("up to 2000 characters", "don't cut summaries") → `max_chars` (whole number ≥ 0; "don't cut" means 0)

If it is unclear what the user wants, read the current `mode` and `max_chars` from the appropriate config file (defaults `full` and `1000`), show them, and ask using AskUserQuestion with these options:

- **summary** — Only the final summary, notifications and failures
- **full** — Everything, including tool steps and progress text

## Step 3: Set the Values

### Global mode (default):

Read `~/.claude-code-narrator/config` and use the Edit tool to change or add the `mode=` and/or `max_chars=` lines.

### Local mode:

Read `<cwd>/.claude-code-narrator/config`. If the file exists, use the Edit tool to change or add the `mode=` and/or `max_chars=` lines. If the file does not exist, create the `<cwd>/.claude-code-narrator/` directory if needed, then create the `config` file with the Write tool containing just the keys being set.

IMPORTANT: Do NOT use `sed` to edit state files — use the Read and Edit tools instead.

## Step 4: Confirm

Tell the user the new settings. No restart is needed; the next hook reads the new values.
