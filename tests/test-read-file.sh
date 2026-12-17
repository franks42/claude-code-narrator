#!/usr/bin/env bash
# Tests for read-file.py (/narrator:file, /narrator:pause, /narrator:continue)
# and for hooks staying quiet while a file is read.
# Stubs speak.sh, so nothing is played.
# Run: bash tests/test-read-file.sh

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
cleanup() {
    [[ -n "${SLEEPER:-}" ]] && kill "$SLEEPER" 2>/dev/null || true
    rm -rf "$TMP"
}
trap cleanup EXIT
export HOME="$TMP/home"
N="$HOME/.claude-code-narrator"
mkdir -p "$N" "$TMP/scripts" "$TMP/docs"
cp "$SRC"/*.sh "$SRC"/*.py "$TMP/scripts/"
SPOKEN="$TMP/spoken"
# Stub: record "<id>|<text>" per utterance.
cat > "$TMP/scripts/speak.sh" <<EOF
#!/usr/bin/env bash
printf '%s|%s\n' "\${NARRATOR_UTTERANCE_ID:-}" "\$(cat)" >> "$SPOKEN"
EOF
echo "enabled=true" > "$N/config"
export NARRATOR_CWD="$TMP"

reader() { (cd "$TMP" && python3 "$TMP/scripts/read-file.py" "$@"); }
wait_reader() {
    for _ in $(seq 1 100); do
        [[ -f "$N/reader.pid" ]] || return 0
        sleep 0.05
    done
}
texts() { cut -d'|' -f2- "$SPOKEN" 2>/dev/null || true; }
ids() { cut -d'|' -f1 "$SPOKEN" 2>/dev/null | sed 's/.*://' | tr '\n' ' ' || true; }
read_id() { python3 -c "import json;print(json.load(open('$N/reading.json'))['id'])"; }

cat > "$TMP/docs/guide.md" <<'EOF'
---
title: Guide
---

# Getting Started

This is the **first** paragraph, hard-wrapped
across two lines with a [link](https://example.com).

```bash
echo "code is skipped"
```

- Item one
- Item two!

| Key  | Value |
| ---- | ----- |
| a    | `x\|y` |

> Quoted text.

<!-- a comment -->
Last paragraph.
EOF

echo "=== Markdown cleanup ==="
expected=$(cat <<'EOF'
Getting Started.
This is the first paragraph, hard-wrapped across two lines with a link.
Item one. Item two!
Key, Value. a, x|y.
Quoted text.
Last paragraph.
EOF
)
check "cleaned paragraphs" "$expected" "$(reader docs/guide.md --print --all)"

printf 'One para\nwrapped.\n\nTwo para.\n' > "$TMP/docs/notes.txt"
check "plain text paragraphs" "$(printf 'One para wrapped.\nTwo para.')" "$(reader docs/notes.txt --print)"

echo "=== whole file, long paragraphs split ==="
printf 'enabled=true\nmax_chars=30\n' > "$N/config"
check "max_chars ignored" "$expected" "$(reader docs/guide.md --print)"
echo "enabled=true" > "$N/config"
python3 -c "print(' '.join(f'Sentence number {i} is here.' for i in range(60)))" > "$TMP/docs/long.txt"
check "1669-char paragraph split in 3" "3" "$(reader docs/long.txt --print | wc -l | tr -d ' ')"
check "split keeps every sentence" "60" "$(reader docs/long.txt --print | grep -o 'Sentence number' | wc -l | tr -d ' ')"

echo "=== errors ==="
check "missing file" "No such file: nope.md" "$(reader nope.md || true)"
printf 'a\0b' > "$TMP/docs/bin.dat"
check "binary file" "bin.dat is not a text file; nothing to read." "$(reader docs/bin.dat || true)"

echo "=== feeding ==="
rm -f "$SPOKEN"
out=$(reader docs/guide.md)
wait_reader
check "status line" "Reading guide.md: 152 characters, 6 paragraphs, about 1 min. Type anything or /narrator:pause to pause, /narrator:continue to resume." "$out"
check "all paragraphs fed, in order" "$expected" "$(texts)"
check "utterance ids 0..5" "0 1 2 3 4 5 " "$(ids)"
check "reader.pid removed when done" "no" "$([[ -f "$N/reader.pid" ]] && echo yes || echo no)"

echo "=== continue ==="
RID=$(read_id)
echo "$RID:3 started" > "$N/playing"
rm -f "$SPOKEN"
out=$(reader --resume)
wait_reader
check "resume status" "Continuing guide.md at paragraph 4 of 6, about 1 min left." "$out"
check "resumes at interrupted paragraph" "3 4 5 " "$(ids)"

echo "$RID:4 done" > "$N/playing"
rm -f "$SPOKEN"
reader --resume >/dev/null
wait_reader
check "resumes after finished paragraph" "5 " "$(ids)"

echo "$RID:5 done" > "$N/playing"
check "nothing left" "Finished guide.md; nothing left to continue." "$(reader --resume)"

echo "otherread:2 started" > "$N/playing"
rm -f "$SPOKEN"
reader --resume >/dev/null
wait_reader
check "foreign id: restart from top" "0 1 2 3 4 5 " "$(ids)"

echo "=== pause ==="
echo "$RID:2 started" > "$N/playing"
check "pause reports place" "Paused guide.md at paragraph 3 of 6. /narrator:continue to resume." "$(reader --pause)"

echo "=== hush stops the feeder ==="
python3 -c "import time;print(time.time()+60)" > "$N/hushed-at"
rm -f "$SPOKEN"
reader docs/guide.md --all >/dev/null
wait_reader
check "nothing fed after hush" "" "$(texts)"
rm -f "$N/hushed-at"

echo "=== hooks quiet while reading ==="
sleep 30 &
SLEEPER=$!
echo "$SLEEPER" > "$N/reader.pid"
rm -f "$SPOKEN"
jq -n '{cwd:"", last_assistant_message:"Reading guide.md.", permission_mode:"default"}' \
    | bash "$TMP/scripts/speak-response.sh"
jq -n '{cwd:"", tool_name:"Read", tool_input:{file_path:"/x/a.txt"}, tool_use_id:"u", transcript_path:""}' \
    | bash "$TMP/scripts/speak-step.sh"
check "summary and tool step silent" "" "$(texts)"
kill "$SLEEPER"; wait "$SLEEPER" 2>/dev/null || true
SLEEPER=""
rm -f "$N/reader.pid"
jq -n '{cwd:"", last_assistant_message:"Done.", permission_mode:"default"}' \
    | bash "$TMP/scripts/speak-response.sh"
check "summary spoken again after reading" "Done." "$(texts)"

echo ""
echo "Results: $PASS passed, $FAIL failed"
[[ $FAIL -eq 0 ]]
