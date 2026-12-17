#!/usr/bin/env bash
# Tests for speak-clipboard.sh (/narrator:clip).
# Stubs pbpaste and speak.sh, so nothing is read from the real clipboard or played.
# Run: bash tests/test-clipboard.sh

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
mkdir -p "$HOME/.claude-code-narrator" "$TMP/scripts" "$TMP/bin"
cp "$SRC"/*.sh "$TMP/scripts/"
SPOKEN="$TMP/spoken"
CLIP="$TMP/clip"
cat > "$TMP/scripts/speak.sh" <<EOF
#!/usr/bin/env bash
cat >> "$SPOKEN"
EOF
cat > "$TMP/bin/pbpaste" <<EOF
#!/usr/bin/env bash
cat "$CLIP"
EOF
chmod +x "$TMP/bin/pbpaste"
export PATH="$TMP/bin:$PATH"

clip() { printf '%s' "$1" > "$CLIP"; rm -f "$SPOKEN"; }
run() { (cd "$TMP" && NARRATOR_CWD="$TMP" bash "$TMP/scripts/speak-clipboard.sh" "$@"); }
spoken() { cat "$SPOKEN" 2>/dev/null || true; }

echo "=== basic ==="
echo "enabled=false" > "$HOME/.claude-code-narrator/config"
clip "Hello from the clipboard."
out=$(run)
check "speaks even when disabled" "Hello from the clipboard." "$(spoken)"
check "status line, no contents"  "Speaking clipboard: 25 characters." "$out"

echo "=== empty ==="
clip "   "
out=$(run)
check "empty: nothing spoken" "" "$(spoken)"
check "empty: says so"        "Clipboard is empty or not text; nothing to speak." "$out"

echo "=== max_chars ==="
LONG="First sentence here. Second sentence here. Third sentence here."
printf 'enabled=true\nmax_chars=25\n' > "$HOME/.claude-code-narrator/config"
clip "$LONG"
out=$(run)
check "cut to max_chars"     "First sentence here." "$(spoken)"
check "status mentions cut"  "Speaking clipboard: first 20 of ${#LONG} characters (max_chars=25; use --all for everything)." "$out"
clip "$LONG"
run --all >/dev/null
check "--all speaks everything" "$LONG" "$(spoken)"

echo "=== local max_chars ==="
mkdir -p "$TMP/.claude-code-narrator"
echo "max_chars=0" > "$TMP/.claude-code-narrator/config"
clip "$LONG"
run >/dev/null
check "local max_chars=0 overrides global" "$LONG" "$(spoken)"

echo ""
echo "Results: $PASS passed, $FAIL failed"
[[ $FAIL -eq 0 ]]
