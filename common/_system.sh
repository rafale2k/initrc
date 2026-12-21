#!/bin/bash
# shellcheck shell=bash
# ==========================================
# 共通設定: システム基本 (System)
# ==========================================

# --- 1. 初期化 (既存のエイリアスが関数定義を壊すのを防ぐ) ---
unalias fd fdfind bat batcat ls ll la lt cat n l 2>/dev/null

# --- 2. ターミナル配色制御 (Tokyo Night / Monokai) ---
set_tokyo_night_colors() {
    [[ $- != *i* ]] && return 0
    printf "\e]4;0;#1a1b26\a"; printf "\e]4;8;#414868\a"
    printf "\e]4;1;#f7768e\a"; printf "\e]4;9;#f7768e\a"
    printf "\e]4;2;#9ece6a\a"; printf "\e]4;10;#9ece6a\a"
    printf "\e]4;3;#e0af68\a"; printf "\e]4;11;#e0af68\a"
    printf "\e]4;4;#7aa2f7\a"; printf "\e]4;12;#7aa2f7\a"
    printf "\e]4;5;#bb9af7\a"; printf "\e]4;13;#bb9af7\a"
    printf "\e]4;6;#7dcfff\a"; printf "\e]4;14;#7dcfff\a"
    printf "\e]4;7;#a9b1d6\a"; printf "\e]4;15;#c0caf5\a"
    printf "\e]11;#1a1b26\a"; printf "\e]10;#a9b1d6\a"; printf "\e]12;#7aa2f7\a"
}

set_monokai_colors() {
    [[ $- != *i* ]] && return 0
    printf "\e]4;0;#272822\a"; printf "\e]4;8;#75715e\a"
    printf "\e]4;1;#f92672\a"; printf "\e]4;9;#f92672\a"
    printf "\e]4;2;#a6e22e\a"; printf "\e]4;10;#a6e22e\a"
    printf "\e]4;3;#f4bf75\a"; printf "\e]4;11;#f4bf75\a"
    printf "\e]4;4;#66d9ef\a"; printf "\e]4;12;#66d9ef\a"
    printf "\e]4;5;#ae81ff\a"; printf "\e]4;13;#ae81ff\a"
    printf "\e]4;6;#a1efe4\a"; printf "\e]4;14;#a1efe4\a"
    printf "\e]4;7;#f8f8f2\a"; printf "\e]4;15;#f9f8f5\a"
    printf "\e]11;#272822\a"; printf "\e]10;#f8f8f2\a"; printf "\e]12;#f92672\a"
}

# 配色適用ロジック
if [ "$EUID" -eq 0 ]; then
    set_tokyo_night_colors
else
    set_monokai_colors
fi

# --- 3. 環境変数 (eza カラー設定) ---
_MY_EZA_COLORS="ur=32:gu=32:gr=33:gw=33:tr=38;5;244:sn=35:nb=35:nm=35:da=38;5;248:di=36:fi=0:ln=35:pi=33:so=35:bd=33;46:cd=33;43:or=31;40:mi=31;40:ex=32:su=37;41:sg=30;43:tw=30;42:ow=34;42:st=37;44"

# --- 4. 関数定義 (エイリアスより先に定義) ---

# 高機能ツリー表示 (lt)
lt() {
    local depth=""
    if [[ "${1:-}" =~ ^[0-9]+$ ]]; then
        depth="--level=$1"
        shift
    fi
    if command -v eza >/dev/null 2>&1; then
        command eza --tree -a --icons --git --ignore-glob=".git" ${depth:+"$depth"} "$@"
    else
        command ls -R "$@"
    fi
}

# Nano Wrapper (n)
n() {
    local file bat_cmd fd_cmd bg_orig
    bat_cmd=$(command -v batcat || command -v bat || echo "cat")
    fd_cmd=$(command -v fdfind || command -v fd || echo "find")

    if [ "$EUID" -eq 0 ]; then
        bg_orig="#1a1b26"
    else
        bg_orig="#272822"
    fi

    if [ $# -gt 0 ]; then
        command nano "$@"
    else
        if command -v fzf &> /dev/null; then
            file=$($fd_cmd --type f --hidden --exclude .git 2>/dev/null | fzf --prompt="Nano File > " --preview "$bat_cmd --color=always --style=numbers --line-range=:500 {}")
            if [ -n "$file" ]; then
                command nano "$file"
            fi
        else
            command nano
        fi
    fi
    # 終了後に背景色を確実に復元 (対話シェルのみ)
    [[ $- == *i* ]] && printf "\e]4;0;%s\a" "$bg_orig"
}

# ログ・プロセス監視用ヘルパー関数群
_l_watch_log() {
    local log_file="$1"
    echo -e "\033[35m-- Monitoring: $log_file --\033[0m"
    # SC2015 回避: if 文で分岐
    if command -v ccze &> /dev/null; then
        tail -f "$log_file" | ccze -A
    else
        tail -f "$log_file"
    fi
}

_l_resource_monitor() {
    echo -e "\033[32m-- System Resource Monitor --\033[0m"
    if command -v htop &> /dev/null; then
        htop
    else
        top -u "$USER"
    fi
}

_l_handle_no_args() {
    local log_file
    log_file=$(find . -maxdepth 2 -name "*.log" 2>/dev/null | fzf --prompt="Watch Log > " --height=40% --reverse)
    if [ -n "$log_file" ]; then
        _l_watch_log "$log_file"
    else
        _l_resource_monitor
    fi
}

_l_check_port() {
    local port="$1"
    echo -e "\033[36m-- Process using port $port (sudo) --\033[0m"
    sudo lsof -i ":$port" || echo "No process found on port $port"
}

_l_search_process() {
    local query="$1"
    echo -e "\033[33m-- Searching process: $query --\033[0m"
    local pids
    pids=$(pgrep -d, -f -i "$query")
    if [ -n "$pids" ]; then
        # ヘッダーを維持しつつヒット箇所を色付け
        # shellcheck disable=SC2009
        ps -up "$pids" | grep --color=always -i -E "$query|$"
    else
        echo "No process found matching: $query"
    fi
}

# ログ・プロセス監視 (l)
l() {
    if [ $# -eq 0 ]; then
        _l_handle_no_args
        return
    fi

    if [[ "$1" =~ ^[0-9]+$ ]]; then
        _l_check_port "$1"
        return
    fi

    _l_search_process "$1"
}

# --- 5. エイリアス定義 (最後にまとめて記述) ---

# 基本・再起動
alias reload='[ -n "${ZSH_VERSION:-}" ] && exec zsh -l || source ~/.bashrc'
alias s='sudo -i'
alias si='sudo -i'
alias rm='rm -i'
alias cp='cp -i'
alias mv='mv -i'
alias path='echo -e "${PATH//:/\n}"'

# システム・ネットワーク
alias ports='sudo lsof -i -P -n | grep LISTEN'
alias myip='curl -s https://ifconfig.me'
alias du10='du -sh * | sort -hr | head -n 10'
if [ "${OS_TYPE:-$(uname -s)}" = "Darwin" ]; then
    alias mem='ps aux | sort -nr -k 4 | head -n 10'
else
    alias mem='ps auxf | sort -nr -k 4 | head -n 10'
fi

# モダンコマンド置換 (PATH上のどこにあっても自動検出)
command -v fdfind >/dev/null 2>&1 && alias fd='fdfind'

if command -v eza >/dev/null 2>&1; then
    export EZA_COLORS="$_MY_EZA_COLORS"
    alias ls='eza --icons --group-directories-first'
    alias ll='eza -alF --icons --git'
    alias la='eza -a --icons --group-directories-first'
else
    unset LS_COLORS
    if [ "${OS_TYPE:-$(uname -s)}" = "Darwin" ]; then
        alias ls='ls -G'
    else
        alias ls='ls --color=auto'
    fi
    alias ll='ls -alF'
    alias la='ls -a'
fi

if command -v bat >/dev/null 2>&1; then
    alias cat='bat --paging=never --theme="Monokai Extended"'
elif command -v batcat >/dev/null 2>&1; then
    alias cat='batcat --paging=never'
    alias bat='batcat'
fi

# --- Hybrid Clipboard Helpers (OSC52 + Native OS Integration) ---
# 汎用的なクリップボード書き込み関数
_smart_copy() {
  local content="$1"
  local encoded
  encoded=$(printf '%s' "$content" | base64 | tr -d '\n')

  # 1. 常に OSC52 シーケンスを送信 (SSH 越しや tmux 越しに有効)
  printf '\033]52;c;%s\007' "$encoded"

  # 2. ローカル OS のクリップボードツールがあれば実行
  if command -v pbcopy >/dev/null 2>&1; then
    # macOS
    printf '%s' "$content" | pbcopy
  elif command -v clip.exe >/dev/null 2>&1; then
    # Windows (WSL)
    printf '%s' "$content" | clip.exe
  elif [ -n "${DISPLAY:-}" ] && command -v xclip >/dev/null 2>&1; then
    # Linux (X11)
    printf '%s' "$content" | xclip -selection clipboard
  elif [ -n "${WAYLAND_DISPLAY:-}" ] && command -v wl-copy >/dev/null 2>&1; then
    # Linux (Wayland)
    printf '%s' "$content" | wl-copy
  fi
}

# 1. ファイルの中身をコピー
copyfile() {
  local file=$1
  if [[ -f "$file" ]]; then
    local data
    data=$(cat "$file")
    _smart_copy "$data"
    echo "📄 File content of '$file' copied to clipboard (OSC52 + Native)"
  else
    echo "❌ File not found: $file"
    return 1
  fi
}

# 2. 現在の絶対パスをコピー (Zsh の特殊変数 $path を上書きしないよう変数名を分離)
copypath() {
  local target_path="${1:-$PWD}"
  _smart_copy "$target_path"
  echo "📍 Path '$target_path' copied to clipboard (OSC52 + Native)"
}

# 3. パイプからの入力をコピー
osc_copy() {
  local data
  data=$(cat) # 標準入力をすべて読み込む
  _smart_copy "$data"
  echo "📋 Input copied to clipboard (OSC52 + Native)"
}
