#!/bin/bash

# 自己修復メイン関数
dcheck() {
    local cache_dir="${XDG_CACHE_HOME:-$HOME/.cache}/dotfiles"
    [ -d "$cache_dir" ] || mkdir -p "$cache_dir"
    local cache_file="$cache_dir/last_check"
    local report_file="$cache_dir/dcheck_report"
    local now
    now=$(date +%s)
    local threshold=3600 # 1時間

    if [[ "${1:-}" != "--force" ]]; then
        if [[ -r "$cache_file" ]]; then
            local last_check=""
            read -r last_check < "$cache_file" 2>/dev/null || true
            if [[ -n "$last_check" ]] && (( now - last_check < threshold )); then
                return 0
            fi
        fi
    fi

    (
        local missing_tools=()
        if ! hash eza bat fd zoxide fzf tree 2>/dev/null; then
            for tool in eza bat fd zoxide fzf tree; do
                if ! command -v "$tool" >/dev/null 2>&1; then
                    missing_tools+=("$tool")
                fi
            done
        fi

        if [ ${#missing_tools[@]} -gt 0 ]; then
            # 不足ツールを通知レポートへ追記
            for t in "${missing_tools[@]}"; do
                echo "$t" >> "$report_file"
            done

            # install_all_packages で一括インストール (出力は捨てる)
            # shellcheck disable=SC1091
            source "$DOTPATH/scripts/install_functions.sh"
            install_all_packages > /dev/null 2>&1
        fi

        echo "$now" > "$cache_file"
    ) &
    # サブシェル全体をバックグラウンドジョブとして切り離す
    # disown はこの関数を呼んだシェルのジョブ #1 を対象にする
    disown
}
