#!/bin/bash
# ------------------------------------------------------------------------------
# .bashrc: SRE Edition (Stability & Aesthetics)
# ------------------------------------------------------------------------------

# 1. 環境変数の読み込み
# shellcheck disable=SC1090,SC1091
[[ -r ~/.dotfiles_env ]] && source ~/.dotfiles_env
# shellcheck disable=SC1091
[[ -r /root/.dotfiles_env ]] && source /root/.dotfiles_env

# 2. パス・環境変数定義 (既存の PATH を保持しつつ重複なく追加)
export DOTPATH="${DOTPATH:-$HOME/dotfiles}"
export TERM=xterm-256color

case ":$PATH:" in
    *":$DOTPATH/bin:"*) ;;
    *) PATH="$DOTPATH/bin:$PATH" ;;
esac
case ":$PATH:" in
    *":$HOME/.local/bin:"*) ;;
    *) PATH="$HOME/.local/bin:$PATH" ;;
esac
export PATH

# 3. 共通ローダーの呼び出し (common系: system, navigation, git, docker, ai)
if [ -r "$DOTPATH/common/loader.sh" ]; then
    # shellcheck disable=SC1091
    source "$DOTPATH/common/loader.sh"
fi

# 4. Bash 固有設定と OMB の起動
if [ -r "$DOTPATH/bash/options.sh" ]; then
    # shellcheck disable=SC1091
    source "$DOTPATH/bash/options.sh"
fi

unalias _ 2>/dev/null || true
# shellcheck disable=SC1091
[[ -r /root/.bashrc_rafale ]] && source /root/.bashrc_rafale
