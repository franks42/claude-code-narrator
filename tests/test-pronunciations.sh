#!/usr/bin/env bash
# Tests for the pronunciation dictionary (lexicon.py, pronounce.py).
# Run: bash tests/test-pronunciations.sh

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
mkdir -p "$HOME/.claude-code-narrator" "$TMP/plugin/hooks/scripts" "$TMP/proj/.claude-code-narrator"
cp "$SRC/lexicon.py" "$SRC/pronounce.py" "$TMP/plugin/hooks/scripts/"
cat > "$TMP/plugin/hooks/pronunciations" <<'EOF'
# plugin defaults
Clojure = /klˈOʒəɹ/
ClojureScript = /klˈOʒəɹskɹˌɪpt/
nginx = engine x
Kokoro = /kˈOkəɹO/
EOF

say() {
    python3 -c "
import sys; sys.path.insert(0, '$TMP/plugin/hooks/scripts')
import lexicon
print(lexicon.Lexicon().apply(sys.argv[1], sys.argv[2] or None))" "$1" "${2:-}"
}

echo "=== matching ==="
check "phoneme entry"            "I like [Clojure](/klˈOʒəɹ/)."             "$(say "I like Clojure.")"
check "case-insensitive"         "[clojure](/klˈOʒəɹ/) and [CLOJURE](/klˈOʒəɹ/)" "$(say "clojure and CLOJURE")"
check "longest entry first"      "[ClojureScript](/klˈOʒəɹskɹˌɪpt/) too"   "$(say "ClojureScript too")"
check "respelling"               "behind engine x."                         "$(say "behind nginx.")"
check "whole words only"         "Clojurely clojure-ish"                    "$(say "Clojurely clojure-ish")"
check "no entry, unchanged"      "Hello world."                             "$(say "Hello world.")"
check "existing override kept"   "[Clojure](/klˈOʤəɹ/) vs [Clojure](/klˈOʒəɹ/)" "$(say "[Clojure](/klˈOʤəɹ/) vs Clojure")"

echo "=== precedence ==="
echo "Kokoro = koh koh roh" > "$HOME/.claude-code-narrator/pronunciations"
check "user overrides plugin"    "koh koh roh speaks"                       "$(say "Kokoro speaks")"
echo "Kokoro = /kˈɔkəɹɔ/" > "$TMP/proj/.claude-code-narrator/pronunciations"
check "local overrides user"     "[Kokoro](/kˈɔkəɹɔ/) speaks"               "$(say "Kokoro speaks" "$TMP/proj")"
check "local only for its cwd"   "koh koh roh speaks"                       "$(say "Kokoro speaks" "$TMP/other")"

echo "=== reload on change ==="
check "picked up without restart" "ok" "$(python3 - "$TMP" <<'EOF' 2>&1 | tail -1
import os, sys, time
tmp = sys.argv[1]
sys.path.insert(0, f'{tmp}/plugin/hooks/scripts')
import lexicon
lx = lexicon.Lexicon()
user = os.path.expanduser('~/.claude-code-narrator/pronunciations')
a = lx.apply('babashka')
with open(user, 'a') as f:
    f.write('babashka = /bˈɑbəʃkə/\n')
t = time.time_ns() + 2 * 10**9
os.utime(user, ns=(t, t))
b = lx.apply('babashka')
print('ok' if a == 'babashka' and b == '[babashka](/bˈɑbəʃkə/)' else f'bad: {a!r} {b!r}')
EOF
)"

echo "=== pronounce.py set / remove / list ==="
P="$TMP/plugin/hooks/scripts/pronounce.py"
rm -f "$HOME/.claude-code-narrator/pronunciations"
python3 "$P" set stroopwafel '/stɹˈOpvˌɑfᵊl/' >/dev/null
python3 "$P" set Stroopwafel '/stɹˈOpvˌɑfəl/' >/dev/null
check "set replaces same word (any case)" "1" "$(grep -ci '^stroopwafel' "$HOME/.claude-code-narrator/pronunciations")"
check "latest value kept" "[stroopwafel](/stɹˈOpvˌɑfəl/)" "$(say stroopwafel)"
(cd "$TMP/proj" && NARRATOR_CWD="$TMP/proj" python3 "$P" set datalog '/dˈætəlˌɔɡ/' --local >/dev/null)
check "--local writes the project file" "datalog = /dˈætəlˌɔɡ/" "$(grep datalog "$TMP/proj/.claude-code-narrator/pronunciations")"
check "list shows sources" "1" "$(NARRATOR_CWD="$TMP/proj" python3 "$P" list | grep -c "Stroopwafel = /stɹˈOpvˌɑfəl/    ($HOME/.claude-code-narrator/pronunciations)")"
python3 "$P" remove stroopwafel >/dev/null
check "remove" "stroopwafel" "$(say stroopwafel)"
check "remove missing says so" "No entry for \"nope\" in $HOME/.claude-code-narrator/pronunciations" "$(python3 "$P" remove nope || true)"

echo "=== misaki accepts the override (needs the narrator venv) ==="
VENV_PY="$(eval echo ~"$(id -un)")/.claude-narrator-venv/bin/python3"
if [[ -x "$VENV_PY" ]]; then
    got=$("$VENV_PY" -c "
from misaki import en
g = en.G2P(trf=False, british=False, fallback=None)
print(g('[Clojure](/klˈOʒəɹ/) rocks')[0])" 2>/dev/null)
    check "phonemes used as given" "klˈOʒəɹ ɹˈɑks" "$got"
else
    echo "  SKIP: no narrator venv"
fi

echo ""
echo "Results: $PASS passed, $FAIL failed"
[[ $FAIL -eq 0 ]]
