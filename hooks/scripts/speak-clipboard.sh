#!/usr/bin/env bash
# Speaks the clipboard contents. Used by /narrator:clip.
# Usage: speak-clipboard.sh [--all]
#   --all  speak the whole clipboard; otherwise cut to max_chars (default 1000, 0 = no limit)
# Speaks even when narrator is disabled (on-demand, like /narrator:speak).
# Prints only a status line, never the clipboard text, so the contents stay
# out of the conversation.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=hooks/scripts/state.sh
source "$SCRIPT_DIR/state.sh"
# shellcheck source=hooks/scripts/truncate.sh
source "$SCRIPT_DIR/truncate.sh"

ALL=false
if [[ "${1:-}" == "--all" ]]; then
    ALL=true
fi

# Local config for max_chars comes from the directory Claude Code runs in.
export NARRATOR_CWD="${NARRATOR_CWD:-$PWD}"

read_clipboard() {
    if command -v pbpaste >/dev/null 2>&1; then
        pbpaste
    elif command -v wl-paste >/dev/null 2>&1; then
        wl-paste --no-newline 2>/dev/null
    elif command -v xclip >/dev/null 2>&1; then
        xclip -selection clipboard -o 2>/dev/null
    elif command -v xsel >/dev/null 2>&1; then
        xsel --clipboard --output 2>/dev/null
    else
        echo "No clipboard tool found (pbpaste, wl-paste, xclip or xsel)." >&2
        return 2
    fi
}

TEXT=$(read_clipboard) || exit $?

if [[ -z "${TEXT//[[:space:]]/}" ]]; then
    echo "Clipboard is empty or not text; nothing to speak."
    exit 0
fi

TOTAL=${#TEXT}
if [[ "$ALL" == "true" ]]; then
    MAX=0
else
    MAX=$(resolve_max_chars)
fi

SPOKEN=$(printf '%s' "$TEXT" | truncate_text "$MAX")
printf '%s\n' "$SPOKEN" | bash "$SCRIPT_DIR/speak.sh" --force

if [[ ${#SPOKEN} -lt $TOTAL ]]; then
    echo "Speaking clipboard: first ${#SPOKEN} of $TOTAL characters (max_chars=$MAX; use --all for everything)."
else
    echo "Speaking clipboard: $TOTAL characters."
fi
