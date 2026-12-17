#!/usr/bin/env bash
# Reads the clipboard aloud. Used by /narrator:clip.
# Usage: speak-clipboard.sh
# Reads all of it (max_chars applies only to automatic summaries), one
# utterance per paragraph via read-file.py, so /narrator:pause and
# /narrator:continue work on it. Speaks even when narrator is disabled.
# Prints only a status line, never the clipboard text.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
exec python3 "$SCRIPT_DIR/read-file.py" --clipboard
