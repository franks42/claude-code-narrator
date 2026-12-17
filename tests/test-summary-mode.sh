#!/usr/bin/env bash
# Tests for mode=full|summary across the hook scripts.
# Runs the real hook scripts from a temp copy whose speak.sh only records
# what it would have spoken, so nothing is played.
# Run: bash tests/test-summary-mode.sh

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SRC="$SCRIPT_DIR/../hooks/scripts"

PASS=0
FAIL=0

check() {
    local description="$1" expected="$2" actual="$3"
    if [[ "$actual" == "$expected" ]]; then
        echo "  PASS: $description"
        PASS=$((PASS + 1))
    else
        echo "  FAIL: $description"
        echo "        expected: \"$expected\""
        echo "        actual:   \"$actual\""
        FAIL=$((FAIL + 1))
    fi
}

TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
export HOME="$TMP/home"
mkdir -p "$HOME/.claude-code-narrator" "$TMP/scripts"
cp "$SRC"/*.sh "$TMP/scripts/"
SPOKEN="$TMP/spoken"
cat > "$TMP/scripts/speak.sh" <<EOF
#!/usr/bin/env bash
cat >> "$SPOKEN"
EOF

set_config() { printf '%s\n' "$@" > "$HOME/.claude-code-narrator/config"; }
spoken() { cat "$SPOKEN" 2>/dev/null || true; }
reset() { rm -f "$SPOKEN" "$HOME/.claude-code-narrator/last-spoken"; }

# A transcript with an intermediate text block before a tool call.
TRANSCRIPT="$TMP/transcript.jsonl"
cat > "$TRANSCRIPT" <<'EOF'
{"type":"user","message":{"content":"do it"}}
{"type":"assistant","message":{"id":"m1","content":[{"type":"text","text":"Checking the logs first."}]}}
EOF

step() {
    jq -n --arg t "$1" --arg tp "$TRANSCRIPT" \
        '{cwd:"", tool_name:$t, tool_input:{file_path:"/x/notes.txt"}, tool_use_id:"u1", transcript_path:$tp}' \
        | bash "$TMP/scripts/speak-step.sh"
}
stop() {
    jq -n --arg m "$1" '{cwd:"", last_assistant_message:$m, permission_mode:"default"}' \
        | bash "$TMP/scripts/speak-response.sh"
}
notify() {
    jq -n '{cwd:"", title:"Permission", message:"Claude needs your approval"}' \
        | bash "$TMP/scripts/speak-notification.sh"
}
failure() {
    jq -n "$1" | bash "$TMP/scripts/speak-failure.sh"
}

echo "=== mode=full (default) ==="
set_config "enabled=true"
reset; step Read
check "progress text and tool step spoken" \
    "$(printf 'Checking the logs first.\nReading file notes.txt')" "$(spoken)"
reset; stop "All done."
check "final message spoken" "All done." "$(spoken)"

echo "=== mode=summary ==="
set_config "enabled=true" "mode=summary"
reset; step Read
check "tool step silent" "" "$(spoken)"
reset; step AskUserQuestion
check "AskUserQuestion silent (hush only)" "" "$(spoken)"
reset; stop "All done. Tests pass."
check "final message spoken" "All done. Tests pass." "$(spoken)"
reset; notify
check "notification spoken" "Permission: Claude needs your approval" "$(spoken)"

echo "=== mode=summary, local override ==="
mkdir -p "$TMP/proj/.claude-code-narrator"
echo "mode=full" > "$TMP/proj/.claude-code-narrator/config"
reset
jq -n --arg tp "$TRANSCRIPT" --arg cwd "$TMP/proj" \
    '{cwd:$cwd, tool_name:"Grep", tool_input:{}, tool_use_id:"u2", transcript_path:$tp}' \
    | bash "$TMP/scripts/speak-step.sh"
check "local mode=full beats global summary" \
    "$(printf 'Checking the logs first.\nSearching codebase')" "$(spoken)"

echo "=== max_chars ==="
LONG="First sentence here. Second sentence here. Third sentence here."
set_config "enabled=true" "max_chars=25"
reset; stop "$LONG"
check "cut to max_chars at sentence end" "First sentence here." "$(spoken)"
set_config "enabled=true" "max_chars=0"
reset; stop "$LONG"
check "0 = whole message" "$LONG" "$(spoken)"

echo "=== StopFailure ==="
set_config "enabled=true" "mode=summary"
reset; failure '{cwd:"", error:"rate_limit"}'
check "failure with error type" "Claude stopped with an error: rate limit." "$(spoken)"
reset; failure '{cwd:""}'
check "failure without details" "Claude stopped with an error." "$(spoken)"

echo ""
echo "Results: $PASS passed, $FAIL failed"
[[ $FAIL -eq 0 ]]
