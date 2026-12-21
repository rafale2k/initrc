#!/bin/bash
# shellcheck shell=bash
# --- Gemini AI Assistant: ask, wtf, dask, kask & dinv (llm powered v3.2) ---

# [本番級設定] 使用するモデルを一括管理 (他モデル利用時は環境変数で上書き可能)
export AI_ASSIST_MODEL="${AI_ASSIST_MODEL:-gemini-3.8-flash}"

# 共通 LLM ヘルパーの読み込み (スタンドアロン source 時も動作するよう存在確認)
if [ -n "${DOTPATH:-}" ] && [ -r "$DOTPATH/scripts/lib_llm.sh" ]; then
    # shellcheck disable=SC1091
    source "$DOTPATH/scripts/lib_llm.sh"
fi

# --- 内部ユーティリティ ---

# llm 呼び出しヘルパー (モデルとオプションを一括適用)
_call_llm() {
    local -a opts=()
    if [ -n "${AI_ASSIST_OPTIONS:-}" ]; then
        # shellcheck disable=SC2206
        opts=($AI_ASSIST_OPTIONS)
    elif declare -F initrc_get_model_opts >/dev/null 2>&1; then
        initrc_get_model_opts "$AI_ASSIST_MODEL"
        # shellcheck disable=SC2154
        opts=("${INITRC_MODEL_OPTS[@]}")
    elif [[ "$AI_ASSIST_MODEL" =~ gemini-3\.[0-9]-flash ]]; then
        opts=(-o thinking_level low)
    fi
    llm -m "$AI_ASSIST_MODEL" "${opts[@]}" "$@"
}

# 実行中のコンテナを fzf で選ぶ
_select_container() {
    docker ps --format "table {{.Names}}\t{{.Status}}\t{{.Image}}" | \
        sed '1d' | \
        fzf --height 40% --layout=reverse --border \
            --header "Select a container (Preview shows logs)" \
            --preview "docker logs --tail 20 {1} 2>&1" | \
        awk '{print $1}'
}

# 生成されたコマンドの安全性をチェック
_is_safe_command() {
    local cmd="$1"
    # 破壊的なコマンドのパターンを検知 (sudo 前置・分割フラグ・ワイルドカードも対象)
    local normalized
    normalized=$(printf '%s' "$cmd" | tr -s '[:space:]' ' ')
    if printf '%s\n' "$normalized" | grep -qE "(^|[;&|][[:space:]]*)(sudo[[:space:]]+)?(mkfs(\.[a-z0-9]+)?|dd[[:space:]]+.*if=/dev/zero|chmod[[:space:]]+-R[[:space:]]+777[[:space:]]+/)|:\(\)\{:\|:&\};:"; then
        return 1 # 危険
    fi
    # rm の再帰+強制フラグのさまざまな表記 (-rf, -fr, -r -f, --recursive --force) を検知
    # shellcheck disable=SC2016
    if printf '%s\n' "$normalized" | grep -qE '(^|[;&|][[:space:]]*)(sudo[[:space:]]+)?rm[[:space:]]+(-[a-zA-Z]*[rR][a-zA-Z]*f[a-zA-Z]*|-[a-zA-Z]*f[a-zA-Z]*[rR][a-zA-Z]*|-[rR][[:space:]]+-f|-f[[:space:]]+-[rR]|--recursive[[:space:]]+--force|--force[[:space:]]+--recursive)[[:space:]]+(/\*?|/[^[:space:];&|]+|~(/[^[:space:];&|]*)?|\$HOME(/[^[:space:];&|]*)?|\$\{HOME\}(/[^[:space:];&|]*)?)([[:space:]]|$|[;&|])'; then
        return 1
    fi
    return 0
}

# AI レスポンス (1行目=説明, 2行目以降=コマンド) を解析して実行
_parse_and_execute_ai_response() {
    local response="$1"
    local explanation cmd
    explanation=$(printf "%s\n" "$response" | head -n 1)
    cmd=$(printf "%s\n" "$response" | tail -n +2 | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//')
    echo -e "\n💡 \033[1;34m$explanation\033[0m"
    _execute_ai_cmd "$cmd"
}

# AI提案のコマンドを実行するか確認して実行
_execute_ai_cmd() {
    local cmd="$1"

    # Remove ANSI escape sequences and non-printable control characters (except tab/newline)
    cmd=$(printf "%s" "$cmd" | sed 's/\x1B\[[0-9;]*[a-zA-Z]//g' | tr -d '\000-\010\013-\037\177')

    [[ -z "$cmd" ]] && { echo "❌ No command generated."; return 1; }

    if ! _is_safe_command "$cmd"; then
        printf "\n⚠️  \033[1;31mDangerous command detected!\033[0m: %s\n" "$cmd"
        echo "Execution blocked for safety."
        return 1
    fi

    printf "\n👉 AI suggests: \033[1;32m%s\033[0m\n\n" "$cmd"
    echo "Press Enter to execute, or edit the command before running."
    local edited_cmd
    if [ -n "${ZSH_VERSION:-}" ]; then
        edited_cmd="$cmd"
        # shellcheck disable=SC2229
        vared -p "🚀 " edited_cmd < /dev/tty
    else
        read -r -e -i "$cmd" -p "🚀 " edited_cmd < /dev/tty
    fi
    if [[ -n "$edited_cmd" ]]; then
        bash -c "$edited_cmd"
    else
        echo "Aborted."
    fi
}

# 出力をフォーマット表示する内部関数 (SC2015 対策)
_display_output() {
    if command -v glow >/dev/null 2>&1; then
        glow
    else
        cat
    fi
}

# --- メイン関数 ---

# [汎用] 質問からコマンドを生成
ask() {
    local query="$*"
    [[ -z "$query" ]] && { echo "🤔 Usage: ask 'Your question'"; return 1; }

    # SC2155 対策: 宣言と代入を分ける
    local system_prompt
    system_prompt="You are a pragmatic Shell Expert. Output ONLY the executable shell command for $(uname). No markdown, no explanation, no code blocks."

    echo "🤖 Thinking (${AI_ASSIST_MODEL})..."

    local raw_cmd
    raw_cmd=$(_call_llm -s "$system_prompt" "$query") || return 1

    local cmd
    # shellcheck disable=SC2016
    cmd=$(printf "%s\n" "$raw_cmd" | sed -E 's/^`{1,3}([a-z]*)?//g; s/`{1,3}$//g' | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//')

    _execute_ai_cmd "$cmd"
}

# [Docker特化] コンテキストを読み取って操作を提案
dask() {
    local query="$*"
    [[ -z "$query" ]] && { echo "🤔 Usage: dask 'Docker task'"; return 1; }

    echo "🐳 Analyzing Docker context (${AI_ASSIST_MODEL})..."
    local nl=$'\n'
    local context="[Context]${nl}"
    [[ -f "docker-compose.yml" ]] && context+="Compose File (head):${nl}$(head -n 50 docker-compose.yml)${nl}${nl}"
    context+="Container Status:${nl}$(docker ps --format '{{.Names}} ({{.Status}})')${nl}"
    context+="Recent Logs excerpt:${nl}$(docker compose logs --tail 15 2>/dev/null)${nl}"

    local system_prompt="You are a Docker expert. 1. Brief explanation (1 line). 2. Command in new line. No markdown."
    local response
    response=$(printf '%s\n' "$context" | _call_llm -s "$system_prompt" "$query")
    _parse_and_execute_ai_response "$response"
}

# [K8s特化] クラスターの状態を読み取って提案
kask() {
    if ! command -v kubectl &> /dev/null; then echo "❌ kubectl not found"; return 1; fi
    local query="$*"
    [[ -z "$query" ]] && { echo "🤔 Usage: kask 'K8s task'"; return 1; }

    echo "☸️  Gathering Cluster Context (${AI_ASSIST_MODEL})..."
    local ns
    ns=$(kubectl config view --minify --output 'jsonpath={..namespace}' 2>/dev/null || echo "default")

    local nl=$'\n'
    local context="[K8s Context]${nl}Namespace: $ns${nl}"
    context+="Events (Errors):${nl}$(kubectl get events --sort-by='.lastTimestamp' | grep -iE "error|fail|warn" | tail -n 5)${nl}"
    context+="Pod Status:${nl}$(kubectl get pods --field-selector status.phase!=Running)${nl}"

    local system_prompt="You are a Kubernetes/SRE expert. 1. Brief explanation. 2. Command in new line. No markdown."
    local response
    response=$(printf '%s\n' "$context" | _call_llm -s "$system_prompt" "$query")
    _parse_and_execute_ai_response "$response"
}

# [解析] ログやエラーメッセージの解決策
wtf() {
    local context="$*"
    if [[ -z "$context" ]]; then
        if command -v clippaste >/dev/null 2>&1; then
            context=$(clippaste 2>/dev/null || true)
        elif command -v pbpaste >/dev/null 2>&1; then
            context=$(pbpaste 2>/dev/null || true)
        elif [ -n "${WAYLAND_DISPLAY:-}" ] && command -v wl-paste >/dev/null 2>&1; then
            context=$(wl-paste 2>/dev/null || true)
        elif [ -n "${DISPLAY:-}" ] && command -v xclip >/dev/null 2>&1; then
            context=$(xclip -o -selection clipboard 2>/dev/null || true)
        fi
        [[ -z "$context" ]] && context="Last command context: $(fc -ln -1)"
    fi

    echo "🔍 Analyzing error (${AI_ASSIST_MODEL})..."
    local system_prompt="You are a senior DevOps engineer. Analyze this error and provide a concise fix in markdown."
    echo -e "--- 🤖 Error Analysis ---\n"
    # SC2015 対策: パイプ先を専用の関数へ
    printf '%s\n' "$context" | _call_llm -s "$system_prompt" | _display_output
    echo -e "\n--------------------------"
}

# [調査] コンテナ内のファイルをSRE視点で診断
dinv() {
    local container=$1
    local file_path=$2
    local query=${3:-"Analyze this file for any misconfigurations, security risks, or performance issues."}

    [[ -z "$container" ]] && { container=$(_select_container); [[ -z "$container" ]] && return 1; }
    if [[ -z "$file_path" ]]; then
        echo -n "Enter file path to inspect: "
        read -r file_path < /dev/tty
        [[ -z "$file_path" ]] && return 1
    fi

    echo "🔍 Reading $file_path from $container..."
    local content
    content=$(docker exec "$container" cat "$file_path" 2>/dev/null)

    [[ -z "$content" ]] && { echo "❌ File not found or empty."; return 1; }

    local system_prompt="You are a Senior SRE. Analyze the provided file content based on the query."
    printf '🤖 Analyzing with %s...\n\n' "$AI_ASSIST_MODEL"
    # SC2015 対策
    printf '[File: %s]\n%s\n' "$file_path" "$content" | _call_llm -s "$system_prompt" "$query" | _display_output
}

alias lz='"$DOTPATH"/scripts/log_wizard.py'
