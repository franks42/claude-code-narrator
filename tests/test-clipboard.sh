#!/usr/bin/env bash
# Tests for speak-clipboard.sh (/narrator:clip), which reads via read-file.py --clipboard.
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
N="$HOME/.claude-code-narrator"
mkdir -p "$N" "$TMP/scripts" "$TMP/bin"
cp "$SRC"/*.sh "$SRC"/*.py "$TMP/scripts/"
SPOKEN="$TMP/spoken"
CLIP="$TMP/clip"
cat > "$TMP/scripts/speak.sh" <<EOF
#!/usr/bin/env bash
printf '%s\n' "\$(cat)" >> "$SPOKEN"
EOF
cat > "$TMP/bin/pbpaste" <<EOF
#!/usr/bin/env bash
cat "$CLIP"
EOF
chmod +x "$TMP/bin/pbpaste"
export PATH="$TMP/bin:$PATH"
export NARRATOR_CWD="$TMP"

clip() { printf '%s' "$1" > "$CLIP"; rm -f "$SPOKEN"; }
run() { (cd "$TMP" && bash "$TMP/scripts/speak-clipboard.sh" "$@"); }
wait_reader() {
    for _ in $(seq 1 100); do
        [[ -f "$N/reader.pid" ]] || return 0
        sleep 0.05
    done
}
spoken() { cat "$SPOKEN" 2>/dev/null || true; }
HINT="Type anything or /narrator:pause to pause, /narrator:continue to resume."

echo "=== basic ==="
echo "enabled=false" > "$N/config"
clip "Hello from the clipboard."
out=$(run); wait_reader
check "speaks even when disabled" "Hello from the clipboard." "$(spoken)"
check "status line, no contents"  "Reading clipboard: 25 characters, 1 paragraphs, about 1 min. $HINT" "$out"

echo "=== empty ==="
clip "   "
out=$(run); wait_reader
check "empty: nothing spoken" "" "$(spoken)"
check "empty: says so"        "Clipboard is empty or not text; nothing to read." "$out"

echo "=== reads everything, ignoring max_chars ==="
printf 'enabled=true\nmax_chars=25\n' > "$N/config"
LONG="First sentence here. Second sentence here. Third sentence here."
clip "$(printf '%s\n\nSecond paragraph.' "$LONG")"
run >/dev/null; wait_reader
check "all paragraphs, one utterance each" "$(printf '%s\nSecond paragraph.' "$LONG")" "$(spoken)"
clip "$LONG"
run --all >/dev/null; wait_reader
check "--all accepted" "$LONG" "$(spoken)"

echo "=== continue works on the clipboard ==="
python3 -c "import json;print(json.load(open('$N/reading.json'))['name'])" > "$TMP/name"
check "reading saved as clipboard" "clipboard" "$(cat "$TMP/name")"

echo ""
echo "Results: $PASS passed, $FAIL failed"
[[ $FAIL -eq 0 ]]
