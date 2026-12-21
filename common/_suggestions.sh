#!/bin/bash

# -----------------------------------------------------------------------------
# Alias Suggestion System: CD to Zoxide
# -----------------------------------------------------------------------------
cd() {
    # 本来の cd コマンドを実行
    builtin cd "$@" || return

    # インタラクティブシェルかつ zoxide が利用可能な場合のみ stderr にヒント表示
    if [[ $- == *i* ]] && [ -t 2 ] && [ -z "${INITRC_CD_SILENT:-}" ] && command -v z >/dev/null 2>&1; then
        # 3回に1回くらいの頻度でツッコミを入れる
        if [ $(( RANDOM % 3 )) -eq 0 ]; then
            echo -e "\033[0;33m💡 Hint: You have 'zoxide' installed! Try using 'z' or 'j' next time for faster navigation.\033[0m" >&2
        fi
    fi
}
