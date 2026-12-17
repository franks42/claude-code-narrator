#!/usr/bin/env bash
# StopFailure hook: announces that the turn ended on an API error.
# Fires instead of Stop. Spoken in both modes (full and summary).
# Receives hook JSON on stdin with error (e.g. rate_limit, server_error),
# and optionally error_details and last_assistant_message.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

HOOK_INPUT=$(cat)

export NARRATOR_CWD=$(printf '%s\n' "$HOOK_INPUT" | jq -r '.cwd // ""')

ERROR_TYPE=$(printf '%s\n' "$HOOK_INPUT" | jq -r '.error // ""')

if [[ -n "$ERROR_TYPE" && "$ERROR_TYPE" != "unknown" ]]; then
    text="Claude stopped with an error: ${ERROR_TYPE//_/ }."
else
    text="Claude stopped with an error."
fi

printf '%s\n' "$text" | bash "$SCRIPT_DIR/speak.sh"
