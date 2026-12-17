#!/usr/bin/env bash
# Shared helper: reads narrator settings, local config first, then global.
# Usage: source this file, then call resolve_state <key> <default>
# Local config is <NARRATOR_CWD>/.claude-code-narrator/config when NARRATOR_CWD is set.
#
# Keys: enabled (true|false), voice, speed, mode (full|summary), max_chars (integer, 0 = no limit)

resolve_state() {
    local key="$1" default="$2" val=""
    local global_file="$HOME/.claude-code-narrator/config"
    local local_file="${NARRATOR_CWD:+${NARRATOR_CWD}/.claude-code-narrator/config}"
    if [[ -n "$local_file" && -f "$local_file" ]]; then
        val=$(grep -m1 "^${key}=" "$local_file" 2>/dev/null | cut -d= -f2- || echo "")
    fi
    if [[ -z "$val" && -f "$global_file" ]]; then
        val=$(grep -m1 "^${key}=" "$global_file" 2>/dev/null | cut -d= -f2- || echo "")
    fi
    printf '%s' "${val:-$default}"
}

# Prints the max_chars setting as a non-negative integer (default 1000; 0 = no limit).
resolve_max_chars() {
    local val
    val=$(resolve_state "max_chars" "1000")
    if [[ "$val" =~ ^[0-9]+$ ]]; then
        printf '%s' "$val"
    else
        printf '1000'
    fi
}

# Succeeds while /narrator:file is reading (its background feeder is alive).
# Hooks stay quiet then, so summaries and tool steps don't break into the reading.
reader_active() {
    local pid
    pid=$(cat "$HOME/.claude-code-narrator/reader.pid" 2>/dev/null || echo "")
    [[ -n "$pid" ]] && kill -0 "$pid" 2>/dev/null
}
