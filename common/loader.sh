#!/bin/bash
# shellcheck disable=SC1090,SC1091,SC2034

# 1. パスの自動確定 (Zsh ではフォークゼロのパラメータ展開を使用)
if [ -n "${ZSH_VERSION:-}" ]; then
    # shellcheck disable=SC2296
    _ld_current_script="${(%):-%x}"
    # shellcheck disable=SC2296
    DOTPATH="${_ld_current_script:A:h:h}"
else
    _ld_current_script="${BASH_SOURCE[0]}"
    _ld_script_dir="$(cd "$(dirname "$_ld_current_script")" && pwd)"
    DOTPATH="$(cd "$_ld_script_dir/.." && pwd)"
fi
export DOTPATH

# 2. PATH の設定 (重複追加を防ぎつつ $DOTPATH/bin, $HOME/bin を優先)
case ":$PATH:" in
    *":$HOME/.local/bin:"*) ;;
    *) PATH="$HOME/.local/bin:$PATH" ;;
esac
case ":$PATH:" in
    *":$HOME/bin:"*) ;;
    *) PATH="$HOME/bin:$PATH" ;;
esac
case ":$PATH:" in
    *":$DOTPATH/bin:"*) ;;
    *) PATH="$DOTPATH/bin:$PATH" ;;
esac
export PATH

# 3. .env の読み込み (正規パス configs/.env、未配置時は旧パスへフォールバック)
if [ -r "$DOTPATH/scripts/lib_llm.sh" ]; then
    source "$DOTPATH/scripts/lib_llm.sh"
    initrc_load_env "$DOTPATH"
elif [ -f "$DOTPATH/configs/.env" ]; then
    source "$DOTPATH/configs/.env" > /dev/null 2>&1
fi

# 4. 共通設定 (_*.sh) の一括読み込み
_ld_common_dir="$DOTPATH/common"
if [ -d "$_ld_common_dir" ]; then
    for _ld_f in "$_ld_common_dir"/_*.sh; do
        if [ -f "$_ld_f" ]; then
            case "$_ld_f" in
                *loader.sh) continue ;;
            esac
            source "$_ld_f"
        fi
    done
fi

# Docker の権限エラー (Permission Denied) 回避 (既存の環境変数を尊重)
export DOCKER_CONFIG="${DOCKER_CONFIG:-$HOME/.docker_temp}"
[ ! -d "$DOCKER_CONFIG" ] && mkdir -p "$DOCKER_CONFIG"

# 自作の self_heal を読み込み (対話シェル時のみキャッシュ付きチェックを実行)
if [ -f "$DOTPATH/scripts/self_heal.sh" ]; then
    # shellcheck source=/dev/null
    source "$DOTPATH/scripts/self_heal.sh"

    if [[ $- == *i* ]]; then
        dcheck > /dev/null 2>&1 || true
    fi
fi

# 5. シェル固有の最小フォールバック
# (Zsh の options.zsh / hooks.zsh は zsh/.zshrc から1回のみ読み込む)
if [ -n "${BASH_VERSION:-}" ] && [ "${EUID:-1}" -eq 0 ]; then
    export PS1='\[\e[1;37;41m\] ROOT \[\e[0m\] \[\e[01;31m\]@\h\[\e[0m\]:\[\e[01;34m\]\w\[\e[00m\]# '
fi

unset _ld_f _ld_common_dir _ld_current_script _ld_script_dir
