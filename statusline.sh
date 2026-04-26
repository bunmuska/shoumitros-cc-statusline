#!/usr/bin/env bash
# Hybrid statusline: pyccsl powerline style + daniel3303 details
# Requires a Nerd Font / Powerline-patched font in the terminal

set -f
VERSION="1.2.0"

input=$(cat)

if [ -z "$input" ]; then
    printf "Claude"
    exit 0
fi

# ── Powerline glyph ──────────────────────────────────────────────────────────
PL=$(printf '\xee\x82\xb0')  # U+E0B0 powerline right arrow (raw UTF-8, bash 3.2 safe)

# ── pyccsl default 256-color palette ────────────────────────────────────────
# BG colors — 256-color (N) or true-color ("R;G;B")
BG_MODEL=240          # gray
BG_FOLDER=208         # orange
BG_GIT=75             # light blue (git diff stats)
BG_TOKENS=141         # purple
BG_EFFORT=220         # yellow
BG_5H=196             # red
BG_7D="0;75;251"      # dark blue (RGB)
BG_EXTRA="50;200;50"  # green (RGB)
RESET='\033[0m'

# Return 256-color bg number based on usage percentage
usage_bg() {
    local pct=$1
    if   [ "$pct" -ge 90 ]; then echo "$BG_RED"
    elif [ "$pct" -ge 70 ]; then echo "$BG_ORANGE"
    elif [ "$pct" -ge 50 ]; then echo "$BG_YELLOW"
    else echo "$BG_GREEN"
    fi
}

# Choose readable fg: white for dark bgs, black for bright bgs
# Accepts either a 256-color number or "R;G;B" true-color string
fg_for_bg() {
    local bg="$1"
    if [[ "$bg" == *";"* ]]; then
        # True-color: compute relative luminance
        local r g b
        IFS=';' read -r r g b <<< "$bg"
        local lum=$(( (299*r + 587*g + 114*b) / 1000 ))
        [ "$lum" -gt 128 ] && echo 0 || echo 255
    else
        # 256-color: dark backgrounds get white text
        if [ "$bg" -le 8 ] || ( [ "$bg" -ge 232 ] && [ "$bg" -le 244 ] ) || [ "$bg" -eq 39 ]; then
            echo 255
        else
            echo 0
        fi
    fi
}

# Emit ANSI fg/bg escape sequences (handled by printf "%b" later)
ansi_fg() { [[ "$1" == *";"* ]] && echo "\\033[38;2;${1}m" || echo "\\033[38;5;${1}m"; }
ansi_bg() { [[ "$1" == *";"* ]] && echo "\\033[48;2;${1}m" || echo "\\033[48;5;${1}m"; }

# ── Segment arrays ───────────────────────────────────────────────────────────
seg_texts=()
seg_bgs=()

add_seg() {
    seg_texts+=("$1")
    seg_bgs+=("$2")
}

render_powerline() {
    local out="" n=${#seg_texts[@]}
    for (( i=0; i<n; i++ )); do
        local text="${seg_texts[$i]}"
        local bg="${seg_bgs[$i]}"
        local fg; fg=$(fg_for_bg "$bg")
        # Segment: colored bg, readable fg
        out+="$(ansi_fg "$fg")$(ansi_bg "$bg") ${text} \\033[0m"
        # Arrow between segments only (no trailing arrow after last)
        if (( i < n-1 )); then
            local nbg="${seg_bgs[$((i+1))]}"
            out+="$(ansi_fg "$bg")$(ansi_bg "$nbg")${PL}\\033[0m"
        fi
    done
    printf "%b" "$out"
}

# ── Helpers ───────────────────────────────────────────────────────────────────
format_tokens() {
    local num=$1
    if [ "$num" -ge 1000000 ]; then awk "BEGIN {printf \"%.1fm\", $num/1000000}"
    elif [ "$num" -ge 1000 ];   then awk "BEGIN {printf \"%.0fk\",  $num/1000}"
    else printf "%d" "$num"; fi
}

version_gt() {
    local a="${1#v}" b="${2#v}" IFS='.'
    read -r a1 a2 a3 <<< "$a"; read -r b1 b2 b3 <<< "$b"
    a1=${a1:-0}; a2=${a2:-0}; a3=${a3:-0}
    b1=${b1:-0}; b2=${b2:-0}; b3=${b3:-0}
    [ "$a1" -gt "$b1" ] 2>/dev/null && return 0
    [ "$a1" -lt "$b1" ] 2>/dev/null && return 1
    [ "$a2" -gt "$b2" ] 2>/dev/null && return 0
    [ "$a2" -lt "$b2" ] 2>/dev/null && return 1
    [ "$a3" -gt "$b3" ] 2>/dev/null && return 0
    return 1
}

iso_to_epoch() {
    local s="$1"
    date -d "$s" +%s 2>/dev/null && return
    local stripped="${s%%.*}"; stripped="${stripped%%Z}"
    stripped="${stripped%%+*}"; stripped="${stripped%%-[0-9][0-9]:[0-9][0-9]}"
    if [[ "$s" == *"Z"* ]] || [[ "$s" == *"+00:00"* ]]; then
        env TZ=UTC date -j -f "%Y-%m-%dT%H:%M:%S" "$stripped" +%s 2>/dev/null
    else
        date -j -f "%Y-%m-%dT%H:%M:%S" "$stripped" +%s 2>/dev/null
    fi
}

format_reset_time() {
    local s="$1" style="$2"
    { [ -z "$s" ] || [ "$s" = "null" ]; } && return
    local epoch; epoch=$(iso_to_epoch "$s") || return
    case "$style" in
        time)     date -d "@$epoch" +"%H:%M"          2>/dev/null || date -j -r "$epoch" +"%H:%M"          2>/dev/null ;;
        datetime) date -d "@$epoch" +"%b %-d, %H:%M"  2>/dev/null || date -j -r "$epoch" +"%b %-d, %H:%M"  2>/dev/null ;;
        *)        date -d "@$epoch" +"%b %-d"          2>/dev/null || date -j -r "$epoch" +"%b %-d"          2>/dev/null ;;
    esac
}

claude_config_dir="${CLAUDE_CONFIG_DIR:-$HOME/.claude}"

get_oauth_token() {
    [ -n "$CLAUDE_CODE_OAUTH_TOKEN" ] && { echo "$CLAUDE_CODE_OAUTH_TOKEN"; return; }
    if command -v security >/dev/null 2>&1; then
        local svc="Claude Code-credentials"
        [ -n "$CLAUDE_CONFIG_DIR" ] && svc="Claude Code-credentials-$(echo -n "$CLAUDE_CONFIG_DIR" | shasum -a 256 | cut -c1-8)"
        local blob; blob=$(security find-generic-password -s "$svc" -w 2>/dev/null)
        if [ -n "$blob" ]; then
            local tok; tok=$(echo "$blob" | jq -r '.claudeAiOauth.accessToken // empty' 2>/dev/null)
            [ -n "$tok" ] && [ "$tok" != "null" ] && { echo "$tok"; return; }
        fi
    fi
    local creds="${claude_config_dir}/.credentials.json"
    if [ -f "$creds" ]; then
        local tok; tok=$(jq -r '.claudeAiOauth.accessToken // empty' "$creds" 2>/dev/null)
        [ -n "$tok" ] && [ "$tok" != "null" ] && { echo "$tok"; return; }
    fi
    echo ""
}

# ── Extract data ─────────────────────────────────────────────────────────────
model_name=$(echo "$input" | jq -r '.model.display_name // "Claude"')

size=$(echo "$input" | jq -r '.context_window.context_window_size // 200000')
[ "$size" -eq 0 ] 2>/dev/null && size=200000

input_tokens=$(echo "$input" | jq -r '.context_window.current_usage.input_tokens // 0')
cache_create=$(echo "$input" | jq -r '.context_window.current_usage.cache_creation_input_tokens // 0')
cache_read=$(echo "$input"   | jq -r '.context_window.current_usage.cache_read_input_tokens // 0')
current=$(( input_tokens + cache_create + cache_read ))
used_tok=$(format_tokens "$current")
total_tok=$(format_tokens "$size")
pct_used=$(( size > 0 ? current * 100 / size : 0 ))

effort_level="high"
if [ -n "$CLAUDE_CODE_EFFORT_LEVEL" ]; then
    effort_level="$CLAUDE_CODE_EFFORT_LEVEL"
elif [ -f "${claude_config_dir}/settings.json" ]; then
    ev=$(jq -r '.effortLevel // empty' "${claude_config_dir}/settings.json" 2>/dev/null)
    [ -n "$ev" ] && effort_level="$ev"
fi

# ── Build segments ────────────────────────────────────────────────────────────

# 1. Model
add_seg "$model_name" $BG_MODEL

# 2. CWD + git branch + stats
cwd=$(echo "$input" | jq -r '.cwd // empty')
if [ -n "$cwd" ]; then
    display_dir="${cwd##*/}"
    git_branch=$(git -C "${cwd}" rev-parse --abbrev-ref HEAD 2>/dev/null)
    if [ -n "$git_branch" ]; then
        # Dir + branch in one orange segment
        add_seg "${display_dir}@${git_branch}" $BG_FOLDER
        # Git diff stats in a separate blue segment (if any)
        git_stat=$(git -C "${cwd}" diff --numstat 2>/dev/null | \
            awk '{a+=$1; d+=$2} END {if (a+d>0) printf "+%d -%d", a, d}')
        [ -n "$git_stat" ] && add_seg "$git_stat" $BG_GIT
    else
        add_seg "$display_dir" $BG_FOLDER
    fi
fi

# 3. Tokens
add_seg "${used_tok}/${total_tok} ${pct_used}%" $BG_TOKENS

# 4. Effort
case "$effort_level" in
    medium) add_seg "med"  $BG_EFFORT ;;
    max)    add_seg "max"  $BG_EFFORT ;;
    *)      add_seg "$effort_level" $BG_EFFORT ;;
esac

# ── Rate limits ───────────────────────────────────────────────────────────────
builtin_5h_pct=$(echo "$input"   | jq -r '.rate_limits.five_hour.used_percentage // empty')
builtin_5h_reset=$(echo "$input" | jq -r '.rate_limits.five_hour.resets_at // empty')
builtin_7d_pct=$(echo "$input"   | jq -r '.rate_limits.seven_day.used_percentage // empty')
builtin_7d_reset=$(echo "$input" | jq -r '.rate_limits.seven_day.resets_at // empty')

use_builtin=false
{ [ -n "$builtin_5h_pct" ] || [ -n "$builtin_7d_pct" ]; } && use_builtin=true

dir_hash=$(echo -n "$claude_config_dir" | shasum -a 256 2>/dev/null | cut -c1-8)
cache_file="/tmp/claude/statusline-usage-cache-${dir_hash}.json"
mkdir -p /tmp/claude
usage_data=""; needs_refresh=true

if ! $use_builtin; then
    if [ -f "$cache_file" ] && [ -s "$cache_file" ]; then
        mtime=$(stat -f %m "$cache_file" 2>/dev/null || stat -c %Y "$cache_file" 2>/dev/null)
        age=$(( $(date +%s) - mtime ))
        [ "$age" -lt 60 ] && needs_refresh=false
        usage_data=$(cat "$cache_file" 2>/dev/null)
    fi
    if $needs_refresh; then
        touch "$cache_file"
        token=$(get_oauth_token)
        if [ -n "$token" ] && [ "$token" != "null" ]; then
            resp=$(curl -s --max-time 10 \
                -H "Accept: application/json" \
                -H "Authorization: Bearer $token" \
                -H "anthropic-beta: oauth-2025-04-20" \
                -H "User-Agent: claude-code/2.1.34" \
                "https://api.anthropic.com/api/oauth/usage" 2>/dev/null)
            if [ -n "$resp" ] && echo "$resp" | jq -e '.five_hour' >/dev/null 2>&1; then
                usage_data="$resp"; echo "$resp" > "$cache_file"
            fi
        fi
    fi
fi

if $use_builtin; then
    if [ -n "$builtin_5h_pct" ]; then
        pct=$(printf "%.0f" "$builtin_5h_pct")
        text="5h ${pct}%"
        if [ -n "$builtin_5h_reset" ] && [ "$builtin_5h_reset" != "null" ]; then
            rt=$(date -j -r "$builtin_5h_reset" +"%H:%M" 2>/dev/null || \
                 date -d "@$builtin_5h_reset" +"%H:%M" 2>/dev/null)
            [ -n "$rt" ] && text+=" @${rt}"
        fi
        add_seg "$text" $BG_5H
    fi
    if [ -n "$builtin_7d_pct" ]; then
        pct=$(printf "%.0f" "$builtin_7d_pct")
        text="7d ${pct}%"
        if [ -n "$builtin_7d_reset" ] && [ "$builtin_7d_reset" != "null" ]; then
            rt=$(date -j -r "$builtin_7d_reset" +"%b %-d, %H:%M" 2>/dev/null || \
                 date -d "@$builtin_7d_reset" +"%b %-d, %H:%M" 2>/dev/null)
            [ -n "$rt" ] && text+=" @${rt}"
        fi
        add_seg "$text" $BG_7D
    fi
elif [ -n "$usage_data" ] && echo "$usage_data" | jq -e '.five_hour' >/dev/null 2>&1; then
    five_pct=$(echo "$usage_data" | jq -r '.five_hour.utilization // 0' | awk '{printf "%.0f",$1}')
    five_reset=$(format_reset_time "$(echo "$usage_data" | jq -r '.five_hour.resets_at // empty')" "time")
    text="5h ${five_pct}%"
    [ -n "$five_reset" ] && text+=" @${five_reset}"
    add_seg "$text" $BG_5H

    seven_pct=$(echo "$usage_data" | jq -r '.seven_day.utilization // 0' | awk '{printf "%.0f",$1}')
    seven_reset=$(format_reset_time "$(echo "$usage_data" | jq -r '.seven_day.resets_at // empty')" "datetime")
    text="7d ${seven_pct}%"
    [ -n "$seven_reset" ] && text+=" @${seven_reset}"
    add_seg "$text" $BG_7D

    extra_enabled=$(echo "$usage_data" | jq -r '.extra_usage.is_enabled // false')
    if [ "$extra_enabled" = "true" ]; then
        extra_used=$(echo "$usage_data"  | jq -r '.extra_usage.used_credits // 0'  | LC_NUMERIC=C awk '{printf "%.2f",$1/100}')
        extra_limit=$(echo "$usage_data" | jq -r '.extra_usage.monthly_limit // 0' | LC_NUMERIC=C awk '{printf "%.2f",$1/100}')
        add_seg "extra \$${extra_used}/\$${extra_limit}" "$BG_EXTRA"
    fi
else
    add_seg "5h -" $BG_5H
    add_seg "7d -" $BG_7D
fi

# ── Render ────────────────────────────────────────────────────────────────────
render_powerline

# ── Update notification (disabled) ────────────────────────────────────────────
# Update-check block silenced; original code preserved below for reference.
# vcache="/tmp/claude/statusline-version-cache.json"
# vdata=""
# if [ -f "$vcache" ]; then
#     vm=$(stat -f %m "$vcache" 2>/dev/null || stat -c %Y "$vcache" 2>/dev/null)
#     [ $(( $(date +%s) - vm )) -lt 86400 ] && vdata=$(cat "$vcache" 2>/dev/null)
# fi
# if [ -z "$vdata" ]; then
#     touch "$vcache" 2>/dev/null
#     vr=$(curl -s --max-time 5 \
#         -H "Accept: application/vnd.github+json" \
#         "https://api.github.com/repos/daniel3303/ClaudeCodeStatusLine/releases/latest" 2>/dev/null)
#     if [ -n "$vr" ] && echo "$vr" | jq -e '.tag_name' >/dev/null 2>&1; then
#         vdata="$vr"; echo "$vr" > "$vcache"
#     fi
# fi
# if [ -n "$vdata" ]; then
#     latest=$(echo "$vdata" | jq -r '.tag_name // empty')
#     version_gt "$latest" "$VERSION" && \
#         printf "\n\033[38;5;244mUpdate available: %s → https://github.com/daniel3303/ClaudeCodeStatusLine\033[0m" "$latest"
# fi

exit 0
