#!/bin/bash
# ------------------------------------------------------------------------------
# .bashrc: SRE Edition (Stability & Aesthetics)
# ------------------------------------------------------------------------------

# 1. パス・環境変数定義 (既存の PATH と TERM を保持しつつ重複なく追加)
export DOTPATH="${DOTPATH:-$HOME/dotfiles}"

case ":$PATH:" in
    *":$DOTPATH/bin:"*) ;;
    *) PATH="$DOTPATH/bin:$PATH" ;;
esac
case ":$PATH:" in
    *":$HOME/.local/bin:"*) ;;
    *) PATH="$HOME/.local/bin:$PATH" ;;
esac
export PATH

# 2. 共通ローダーの呼び出し (configs/.env 読込 + common系: system, navigation, git, docker, ai)
if [ -r "$DOTPATH/common/loader.sh" ]; then
    # shellcheck disable=SC1091
    source "$DOTPATH/common/loader.sh"
fi

# 3. Bash 固有設定と OMB の起動
if [ -r "$DOTPATH/bash/options.sh" ]; then
    # shellcheck disable=SC1091
    source "$DOTPATH/bash/options.sh"
fi

unalias _ 2>/dev/null || true
