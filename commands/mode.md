---
description: Choose what narrator speaks (full or summary) and how long spoken summaries may be
allowed-tools: Bash, Read, Edit, Write, AskUserQuestion
---

# Change Narrator Mode and Summary Length

Two settings:

- `mode` — what gets spoken:
  - **full** (default) — tool steps, text between tool calls, the final message, notifications and failures
  - **summary** — only the final message of each turn (the summary), notifications (permission prompts, waiting for input) and failures (the turn ended on an API error)
- `max_chars` — how much of the final message is spoken, cut at a sentence end. Default **1000**. **0** means no limit.

## Step 1: Determine Scope

Check if the user specified `--local` (e.g., `/narrator:mode summary --local`). If so, changes apply to the **local** config file in the current working directory.

- **Global** (default): `~/.claude-code-narrator/config`
- **Local** (`--local`): `<cwd>/.claude-code-narrator/config`

## Step 2: Get the Values

Parse the arguments:

- `full` or `summary` sets `mode`.
- `--max-chars N` (or a bare integer, e.g. `/narrator:mode summary 2000`) sets `max_chars`. N must be a whole number ≥ 0; 0 means no limit.

If no arguments are given, read the current `mode` and `max_chars` from the appropriate config file (local if it exists and has the key, otherwise global; defaults are `full` and `1000`) and show them. Then ask which mode the user wants using AskUserQuestion with these options:

- **summary** — Only the final summary, notifications and failures
- **full** — Everything, including tool steps and progress text

## Step 3: Set the Values

### Global mode (no `--local`):

Read `~/.claude-code-narrator/config` and use the Edit tool to change or add the `mode=` and/or `max_chars=` lines.

### Local mode (`--local`):

Read `<cwd>/.claude-code-narrator/config`. If the file exists, use the Edit tool to change or add the `mode=` and/or `max_chars=` lines. If the file does not exist, create the `<cwd>/.claude-code-narrator/` directory if needed, then create the `config` file with the Write tool containing just the keys being set.

IMPORTANT: Do NOT use `sed` to edit state files — use the Read and Edit tools instead.

## Step 4: Confirm

Tell the user the new settings. No restart is needed; the next hook reads the new values.
