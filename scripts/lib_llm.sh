#!/bin/bash
# shellcheck shell=bash
# ------------------------------------------------------------------------------
# scripts/lib_llm.sh: Shared .env loading & LLM invocation helpers
# ------------------------------------------------------------------------------

# Load environment variables with canonical path priority:
#   1. $DOTPATH/configs/.env (canonical)
#   2. Legacy fallbacks (only if canonical does not exist):
#      - $HOME/.dotfiles_env (and $USER_HOME/.dotfiles_env when running via sudo)
#      - $DOTPATH/common/.env.local
initrc_load_env() {
    local dotpath="${1:-${DOTPATH:-}}"
    local user_home="${2:-${USER_HOME:-$HOME}}"
    local canonical=""

    if [ -n "$dotpath" ]; then
        canonical="$dotpath/configs/.env"
    fi

    # shellcheck disable=SC1090,SC1091
    if [ -n "$canonical" ] && [ -r "$canonical" ]; then
        source "$canonical" > /dev/null 2>&1 || true
        return 0
    fi

    # Legacy fallbacks during transition period
    # shellcheck disable=SC1090,SC1091
    if [ -r "$HOME/.dotfiles_env" ]; then
        source "$HOME/.dotfiles_env" > /dev/null 2>&1 || true
    elif [ "$user_home" != "$HOME" ] && [ -r "$user_home/.dotfiles_env" ]; then
        source "$user_home/.dotfiles_env" > /dev/null 2>&1 || true
    fi

    # shellcheck disable=SC1090,SC1091
    if [ -n "$dotpath" ] && [ -r "$dotpath/common/.env.local" ]; then
        source "$dotpath/common/.env.local" > /dev/null 2>&1 || true
    fi
}

# Set up REAL_USER, USER_HOME, DOTPATH, PATH, LLM_USER_PATH and load .env.
# Shared by CLI tools (bin/aic, bin/release).
initrc_setup_llm_env() {
    REAL_USER="${SUDO_USER:-${USER:-$(id -un)}}"
    USER_HOME=$(getent passwd "$REAL_USER" 2>/dev/null | cut -d: -f6 || echo "$HOME")
    USER_HOME="${USER_HOME:-$HOME}"
    export REAL_USER USER_HOME

    if [ -z "${DOTPATH:-}" ]; then
        DOTPATH="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
    fi
    export DOTPATH

    initrc_load_env "$DOTPATH" "$USER_HOME"

    # Append ~/.local/bin and /usr/local/bin if missing (preserves caller PATH precedence, e.g. mocks)
    case ":$PATH:" in
        *":$USER_HOME/.local/bin:"*) ;;
        *) PATH="$PATH:$USER_HOME/.local/bin" ;;
    esac
    case ":$PATH:" in
        *":$HOME/.local/bin:"*) ;;
        *) PATH="$PATH:$HOME/.local/bin" ;;
    esac
    case ":$PATH:" in
        *":/usr/local/bin:"*) ;;
        *) PATH="$PATH:/usr/local/bin" ;;
    esac
    export PATH

    # Reuse the invoking user's llm config directory when running as root/sudo
    if [ -z "${LLM_USER_PATH:-}" ] && [ -d "$USER_HOME/.config/io.datasette.llm" ]; then
        export LLM_USER_PATH="$USER_HOME/.config/io.datasette.llm"
    fi
}

# Populate INITRC_MODEL_OPTS array with model-specific llm CLI options.
initrc_get_model_opts() {
    local model="$1"
    # shellcheck disable=SC2034
    INITRC_MODEL_OPTS=()
    if [[ "$model" =~ gemini-3\.[0-9]-flash ]]; then
        # shellcheck disable=SC2034
        INITRC_MODEL_OPTS=(-o thinking_level low)
    fi
}

# Invoke llm with timeout and safe stdin (printf instead of echo -e).
# Args: <model> <system_prompt> <input_data> [timeout_sec]
initrc_call_llm_model() {
    local model="$1"
    local system_prompt="$2"
    local input_data="$3"
    local timeout_sec="${4:-15}"

    initrc_get_model_opts "$model"

    local err_file output ret err_msg
    err_file=$(mktemp)
    if command -v timeout >/dev/null 2>&1; then
        output=$(printf '%s\n' "$input_data" | timeout "${timeout_sec}s" llm prompt -m "$model" "${INITRC_MODEL_OPTS[@]}" -s "$system_prompt" 2>"$err_file")
        ret=$?
    elif command -v gtimeout >/dev/null 2>&1; then
        output=$(printf '%s\n' "$input_data" | gtimeout "${timeout_sec}s" llm prompt -m "$model" "${INITRC_MODEL_OPTS[@]}" -s "$system_prompt" 2>"$err_file")
        ret=$?
    else
        output=$(printf '%s\n' "$input_data" | llm prompt -m "$model" "${INITRC_MODEL_OPTS[@]}" -s "$system_prompt" 2>"$err_file")
        ret=$?
    fi

    err_msg=$(cat "$err_file" 2>/dev/null || true)
    rm -f "$err_file"

    if [[ $ret -eq 0 && -n "$output" ]]; then
        printf '%s\n' "$output"
        return 0
    fi

    if [[ $ret -eq 124 ]]; then
        echo "Request timed out after ${timeout_sec}s" >&2
    elif [[ -n "$err_msg" ]]; then
        printf '%s\n' "$err_msg" | tail -n 2 >&2
    fi
    return 1
}

# Invoke llm with primary model and automatic fallback.
# Args: <system_prompt> <input_data> [primary_timeout] [fallback_timeout] [used_model_file]
initrc_call_llm_with_fallback() {
    local system_prompt="$1"
    local input_data="$2"
    local primary_timeout="${3:-12}"
    local fallback_timeout="${4:-15}"
    local used_model_file="${5:-}"

    local primary_model="${AI_ASSIST_MODEL:-gemini-3.8-flash}"
    local fallback_model="${AI_FALLBACK_MODEL:-gemini-2.5-flash}"

    local err_file out_file err_msg

    err_file=$(mktemp)
    out_file=$(mktemp)
    if initrc_call_llm_model "$primary_model" "$system_prompt" "$input_data" "$primary_timeout" >"$out_file" 2>"$err_file" && [[ -s "$out_file" ]]; then
        cat "$out_file"
        rm -f "$out_file" "$err_file"
        [ -n "$used_model_file" ] && printf '%s\n' "$primary_model" > "$used_model_file"
        return 0
    fi
    err_msg=$(cat "$err_file" 2>/dev/null || true)
    rm -f "$out_file" "$err_file"

    echo "⚠️  $primary_model unavailable (${err_msg:-busy/timeout})." >&2
    echo "🔄 Falling back to $fallback_model..." >&2

    err_file=$(mktemp)
    out_file=$(mktemp)
    if initrc_call_llm_model "$fallback_model" "$system_prompt" "$input_data" "$fallback_timeout" >"$out_file" 2>"$err_file" && [[ -s "$out_file" ]]; then
        cat "$out_file"
        rm -f "$out_file" "$err_file"
        [ -n "$used_model_file" ] && printf '%s\n' "$fallback_model" > "$used_model_file"
        return 0
    fi
    err_msg=$(cat "$err_file" 2>/dev/null || true)
    rm -f "$out_file" "$err_file"

    echo "❌ All AI models failed. Reason: ${err_msg:-unknown error}" >&2
    return 1
}
