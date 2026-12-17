#!/usr/bin/env bash
# Tests for truncate_text (hooks/scripts/truncate.sh) and resolve_max_chars (state.sh).
# Run: bash tests/test-truncate.sh

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../hooks/scripts/truncate.sh"
source "$SCRIPT_DIR/../hooks/scripts/state.sh"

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

t() { printf '%s' "$2" | truncate_text "$1"; }

echo "=== truncate_text ==="
check "short text unchanged"          "Done. All good."             "$(t 100 "Done. All good.")"
check "exact length unchanged"        "12345"                       "$(t 5 "12345")"
check "cut at last sentence end"      "One. Two."                   "$(t 12 "One. Two. Three four.")"
check "question mark is a boundary"   "Ready?"                      "$(t 10 "Ready? Not yet here")"
check "dot inside word not boundary"  "See..."                      "$(t 15 "See settings.json now")"
check "no boundary: word cut + ..."   "alpha beta..."               "$(t 12 "alpha beta gamma delta")"
check "0 means no limit"              "$(printf 'a%.0s' {1..3000})" "$(t 0 "$(printf 'a%.0s' {1..3000})")"
check "multi-line joined when cut"    "Line one. Line two."         "$(t 22 "$(printf 'Line one.\nLine two.\nLine three.')")"
check "multi-line kept when short"    "$(printf 'A.\nB.')"           "$(t 100 "$(printf 'A.\nB.')")"

echo "=== resolve_max_chars ==="
TMP_HOME=$(mktemp -d)
trap 'rm -rf "$TMP_HOME"' EXIT
mkdir -p "$TMP_HOME/.claude-code-narrator" "$TMP_HOME/proj/.claude-code-narrator"
HOME="$TMP_HOME"
unset NARRATOR_CWD
check "default when unset"            "1000" "$(resolve_max_chars)"
echo "max_chars=2500" > "$TMP_HOME/.claude-code-narrator/config"
check "global value"                  "2500" "$(resolve_max_chars)"
echo "max_chars=300" > "$TMP_HOME/proj/.claude-code-narrator/config"
check "local overrides global"        "300"  "$(NARRATOR_CWD="$TMP_HOME/proj" resolve_max_chars)"
echo "max_chars=lots" > "$TMP_HOME/.claude-code-narrator/config"
check "invalid falls back to 1000"    "1000" "$(resolve_max_chars)"
echo "max_chars=0" > "$TMP_HOME/.claude-code-narrator/config"
check "zero allowed"                  "0"    "$(resolve_max_chars)"

echo ""
echo "Results: $PASS passed, $FAIL failed"
[[ $FAIL -eq 0 ]]
