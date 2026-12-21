#!/bin/bash

# -----------------------------------------------------------------------------
# Maintenance Report: Display tools restored by dcheck
# -----------------------------------------------------------------------------
show_maintenance_report() {
    [[ $- != *i* ]] && return 0

    local cache_dir="${XDG_CACHE_HOME:-$HOME/.cache}/dotfiles"
    local report_file="$cache_dir/dcheck_report"

    if [ -f "$report_file" ]; then
        local restored failed
        restored=$(grep -v '^failed:' "$report_file" | sort -u | tr '\n' ' ' | sed 's/ $//; s/ /, /g')
        failed=$(grep '^failed:' "$report_file" | sed 's/^failed://' | sort -u | tr '\n' ' ' | sed 's/ $//; s/ /, /g')

        if [ -n "$restored" ] || [ -n "$failed" ]; then
            echo -e "\n\033[0;36m🔧 [dotfiles] Maintenance Report:\033[0m"
            [ -n "$restored" ] && echo -e "\033[0;32m   Restored missing tools: $restored\033[0m"
            [ -n "$failed" ] && echo -e "\033[0;33m   Still missing (auto-install failed): $failed\033[0m"
        fi

        # 表示したら消す
        rm -f "$report_file"
    fi
}

# 実行 (対話シェルのみ)
show_maintenance_report
