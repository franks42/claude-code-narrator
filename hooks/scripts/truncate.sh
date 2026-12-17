#!/usr/bin/env bash
# Shared helper: shortens text for speech.
# Usage: source this file, then: printf '%s' "$text" | truncate_text <max_chars>
# max_chars 0 (or text already short enough) passes the text through unchanged.
# Otherwise cuts at the last sentence end (. ! ?) within max_chars, or failing
# that at the last word boundary, followed by "...".

truncate_text() {
    local max="$1" text
    text=$(cat)
    if [[ "$max" -eq 0 || ${#text} -le $max ]]; then
        printf '%s\n' "$text"
        return
    fi
    printf '%s' "$text" | awk -v max="$max" '
        { s = s (NR > 1 ? " " : "") $0 }
        END {
            best = 0
            n = length(s)
            for (i = 1; i <= n && i <= max; i++) {
                c = substr(s, i, 1)
                if (c == "." || c == "!" || c == "?") {
                    if (i == n || substr(s, i + 1, 1) == " ") best = i
                }
            }
            if (best > 0) {
                print substr(s, 1, best)
            } else {
                t = substr(s, 1, max)
                sub(/[[:space:]][^[:space:]]*$/, "", t)
                print t "..."
            }
        }'
}
