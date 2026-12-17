#!/usr/bin/env bash
# Stop hook: speaks the final assistant message of the turn (the summary).
# Spoken in both modes (full and summary); shortened to max_chars.
# Receives hook JSON on stdin with last_assistant_message.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=hooks/scripts/state.sh
source "$SCRIPT_DIR/state.sh"
# shellcheck source=hooks/scripts/truncate.sh
source "$SCRIPT_DIR/truncate.sh"

# Read hook input
HOOK_INPUT=$(cat)

# Extract cwd for per-directory config
export NARRATOR_CWD=$(printf '%s\n' "$HOOK_INPUT" | jq -r '.cwd // ""')

# Extract the assistant message directly from the hook payload
LAST_TEXT=$(printf '%s\n' "$HOOK_INPUT" | jq -r '.last_assistant_message // ""')

if [[ -z "$LAST_TEXT" ]]; then
    exit 0
fi

# A file is being read aloud (/narrator:file): don't break into it.
if reader_active; then
    exit 0
fi

# Strip markdown formatting
clean_markdown() {
    awk '
        /^```/ { fence = !fence; next }
        fence { next }
        { print }
    ' | sed -E '
        s/`([^`]+)`/\1/g
        s/\[([^]]+)\]\([^)]+\)/\1/g
        s/^#{1,6} //
        s/\*\*([^*]+)\*\*/\1/g
        s/\*([^*]+)\*/\1/g
        s/^---+$//
        s/^[[:space:]]*$//
        /^$/d
    '
}

CLEANED=$(printf '%s\n' "$LAST_TEXT" | clean_markdown)

if [[ -z "$CLEANED" ]]; then
    exit 0
fi

# Check if in plan mode
PERMISSION_MODE=$(printf '%s\n' "$HOOK_INPUT" | jq -r '.permission_mode // ""')

if [[ "$PERMISSION_MODE" == "plan" ]]; then
    # Plan mode: speak full cleaned text
    printf '%s\n' "$CLEANED" | bash "$SCRIPT_DIR/speak.sh"
else
    # Normal mode: first max_chars chars (default 1000, 0 = no limit), ending at a sentence boundary
    SUMMARY=$(printf '%s' "$CLEANED" | truncate_text "$(resolve_max_chars)")
    printf '%s\n' "$SUMMARY" | bash "$SCRIPT_DIR/speak.sh"
fi
