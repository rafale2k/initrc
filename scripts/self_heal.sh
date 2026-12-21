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
            # 非対話バックグラウンドで sudo パスワード待ちハングしないよう -n を付与
            if [ "${EUID:-$(id -u)}" -eq 0 ] || [ "${OS:-}" = "mac" ]; then
                export SUDO_CMD=""
            else
                export SUDO_CMD="sudo -n"
            fi

            local install_ok=0
            if [ -r "${DOTPATH:-}/scripts/install_functions.sh" ]; then
                # shellcheck disable=SC1091
                source "$DOTPATH/scripts/install_functions.sh"
                if install_all_packages > /dev/null 2>&1; then
                    install_ok=1
                fi
            fi

            local any_failed=0
            for t in "${missing_tools[@]}"; do
                if command -v "$t" >/dev/null 2>&1; then
                    echo "$t" >> "$report_file"
                else
                    echo "failed:$t" >> "$report_file"
                    any_failed=1
                fi
            done

            # インストールが成功し不足が解消された場合のみキャッシュ更新
            if [ "$install_ok" -eq 1 ] && [ "$any_failed" -eq 0 ]; then
                echo "$now" > "$cache_file"
            fi
        else
            echo "$now" > "$cache_file"
        fi
    ) &
    local bg_pid=$!
    # サブシェルを明示 PID でバックグラウンドジョブから切り離す
    disown "$bg_pid" 2>/dev/null || true
}
