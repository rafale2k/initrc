#!/bin/bash
# shellcheck shell=bash
# ==========================================
# 共通設定: ナビゲーション (Navigation)
# ==========================================

# --- 1. ディレクトリ移動 ---
alias b='cd -'
alias mkdir='mkdir -p'
mkcd() {
    if [ -z "${1:-}" ]; then
        echo "Usage: mkcd <directory>" >&2
        return 1
    fi
    mkdir -p "$1" && cd "$1" || return 1
}

# up 関数
unalias up 2>/dev/null
up() {
    local d="" limit="${1:-}"
    if [ -z "$limit" ]; then cd .. || return; return; fi
    if [[ "$limit" =~ ^[0-9]+$ ]]; then
        for ((i=0; i < limit; i++)); do d="../$d"; done
        cd "$d" || return
    else
        local curr=$PWD
        while [[ "$curr" != "/" ]]; do
            curr=$(dirname "$curr")
            if [[ "$(basename "$curr")" == "$limit" ]]; then cd "$curr" || return; return; fi
        done
        echo "Directory '$limit' not found." && return 1
    fi
}
alias ..='up 1'
alias ...='up 2'
alias ....='up 3'

# --- 2. Smart History ---
unalias h 2>/dev/null
h() {
    local selected rev_cmd
    if command -v tac >/dev/null 2>&1; then
        rev_cmd=(tac)
    else
        rev_cmd=(tail -r)
    fi

    if [ -n "${ZSH_VERSION:-}" ]; then
        selected=$(fc -ln 1 | "${rev_cmd[@]}" | fzf --height=40% \
            --prompt="History Search > " --query="$*" --reverse \
            --color="hl:148,hl+:148,info:141,prompt:141,pointer:197,marker:197" \
            --preview "echo {} | fold -s -w \$((\${FZF_PREVIEW_COLUMNS:-80} - 2))" \
            --preview-window="up:3:hidden:wrap")
    else
        selected=$(HISTTIMEFORMAT='' history | sed 's/^[[:space:]]*[0-9]*[[:space:]]*//' | "${rev_cmd[@]}" | fzf --height=40% \
            --prompt="History Search > " --query="$*" --reverse \
            --color="hl:148,hl+:148,info:141,prompt:141,pointer:197,marker:197" \
            --preview "echo {} | fold -s -w \$((\${FZF_PREVIEW_COLUMNS:-80} - 2))" \
            --preview-window="up:3:hidden:wrap")
    fi

    if [ -n "$selected" ]; then
        if [ -n "${ZSH_VERSION:-}" ]; then
            print -z "$selected"
        elif declare -F _smart_copy >/dev/null 2>&1; then
            _smart_copy "$selected"
            echo "Selected: $selected (Copied to clipboard)"
        else
            echo "Selected: $selected"
        fi
    fi
}

# --- 3. 検索 & 移動 (fe / fcd) ---
fe() {
    local file bat_cmd fd_cmd
    bat_cmd=$(command -v batcat || command -v bat || echo "cat")
    fd_cmd=$(command -v fdfind || command -v fd || echo "")
    if [ -n "$fd_cmd" ]; then
        file=$("$fd_cmd" --max-depth 4 --hidden --exclude .git . 2>/dev/null | fzf \
            --preview "$bat_cmd --color=always --line-range :500 {}" \
            --preview-window=right:60% --height 80% --layout=reverse --border)
    else
        file=$(find . -maxdepth 4 \( -not -path '*/.*' -o \( -path './.*' -not -name '.' \) \) 2>/dev/null | fzf \
            --preview "$bat_cmd --color=always --line-range :500 {}" \
            --preview-window=right:60% --height 80% --layout=reverse --border)
    fi

    if [[ -n "$file" ]]; then
        # SC2015対策: if-else を使って確実に分岐させる
        if [[ -d "$file" ]]; then
            cd "$file" || return
        else
            n "$file"
        fi
    fi
}

fcd() {
    local dir fd_cmd
    fd_cmd=$(command -v fdfind || command -v fd || echo "find")
    if command -v eza >/dev/null 2>&1; then
        dir=$($fd_cmd --type d --hidden --exclude .git . 2> /dev/null | \
            fzf --height 50% --reverse --border --preview 'eza -T -L 2 --icons --color=always {} | head -30')
    else
        dir=$($fd_cmd --type d --hidden --exclude .git . 2> /dev/null | fzf --height 40% --reverse --border)
    fi
    # SC2164対策: cd失敗時に return するよう明示
    if [ -n "$dir" ]; then
        cd "$dir" || return
    fi
}

# --- 4. 外部ツール連携 (zoxide etc) ---
# zoxide init の結果をキャッシュしてシェル起動時の外部プロセス fork を削減
if _zo_bin=$(command -v zoxide 2>/dev/null); then
    _shell_type="bash"
    if [ -n "${ZSH_VERSION:-}" ]; then
        _shell_type="zsh"
    fi

    _zo_cache_dir="${XDG_CACHE_HOME:-$HOME/.cache}/dotfiles"
    _zo_cache="$_zo_cache_dir/zoxide_init.${_shell_type}"
    if [ ! -r "$_zo_cache" ] || [ "$_zo_bin" -nt "$_zo_cache" ]; then
        mkdir -p "$_zo_cache_dir"
        zoxide init "$_shell_type" > "$_zo_cache" 2>/dev/null || rm -f "$_zo_cache"
    fi

    if [ -r "$_zo_cache" ]; then
        # shellcheck disable=SC1090
        source "$_zo_cache"
    else
        eval "$(zoxide init "$_shell_type")"
    fi

    alias j='zi'  # j = インタラクティブ検索 (fzf 連携)
    export _ZO_FZF_OPTS="--preview 'eza -T -L 2 --icons --color=always {2..}' --preview-window=right:50%"

    unset _shell_type _zo_cache_dir _zo_cache
fi
unset _zo_bin
