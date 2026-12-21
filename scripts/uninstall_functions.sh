#!/bin/bash
# scripts/uninstall_functions.sh の修正

# Portable in-place literal line filter (works on both GNU and BSD without sed -i differences)
_filter_file_lines() {
    local file="$1"
    local needle="$2"
    local tmp
    tmp=$(mktemp) || return 1
    if INITRC_FILTER_NEEDLE="$needle" awk 'index(tolower($0), tolower(ENVIRON["INITRC_FILTER_NEEDLE"])) == 0' "$file" > "$tmp"; then
        mv "$tmp" "$file"
    else
        rm -f "$tmp"
        return 1
    fi
}

remove_initrc_loader() {
    local t="${1:-$HOME}"
    echo "🧹 Cleaning up initrc loader and Powerlevel10k leftovers..."

    for f in "$t/.zshrc" "$t/.bashrc"; do
        if [ -f "$f" ]; then
            # initrc loader / environment entries
            _filter_file_lines "$f" "common/loader.sh"
            _filter_file_lines "$f" ".bashrc_rafale"
            _filter_file_lines "$f" "export DOTPATH="
            # shellcheck disable=SC2016
            _filter_file_lines "$f" 'export PATH="$HOME/bin:$PATH"'

            # Narrow Powerlevel10k lines (avoid deleting unrelated lines containing 'p10k')
            _filter_file_lines "$f" "powerlevel10k"
            _filter_file_lines "$f" "p10k-instant-prompt"
            _filter_file_lines "$f" "p10k configure"
            _filter_file_lines "$f" ".p10k.zsh"

            echo "  ✅ Cleaned $f."
        fi
    done

    if [ -L "$t/.p10k.zsh" ]; then
        if _is_dotpath_symlink "$t/.p10k.zsh"; then
            rm -f "$t/.p10k.zsh" && echo "  🗑️ Removed .p10k.zsh"
        fi
    elif [ -f "$t/.p10k.zsh" ]; then
        rm -f "$t/.p10k.zsh" && echo "  🗑️ Removed .p10k.zsh"
    fi
}

_is_dotpath_symlink() {
    local path="$1"
    [ -L "$path" ] || return 1
    [ -n "${DOTPATH:-}" ] || return 1
    local target
    target=$(readlink "$path") || return 1
    case "$target" in
        "$DOTPATH"|"$DOTPATH"/*) return 0 ;;
        *) return 1 ;;
    esac
}

remove_initrc_symlinks() {
    local t="${1:-$HOME}"
    if [ -z "${DOTPATH:-}" ]; then
        echo "❌ Error: DOTPATH is not set; refusing to delete symlinks without target verification." >&2
        return 1
    fi

    echo "🔗 Removing symlinks..."

    # 1. 個別のドットファイル (DOTPATH 配下を指すリンクのみ削除)
    local dots=(".vimrc" ".gitconfig" ".inputrc" ".gitignore_global" ".nanorc")
    for d in "${dots[@]}"; do
        if _is_dotpath_symlink "$t/$d"; then
            rm "$t/$d"
            echo "  ✅ Removed symlink: $d"
        fi
    done

    # 2. ~/bin 内のシンボリックリンク（実ファイル・別ターゲットは保持）
    if [ -d "$t/bin" ]; then
        for s in "$t/bin"/*; do
            if _is_dotpath_symlink "$s"; then
                rm "$s"
                echo "  ✅ Removed binary link: $(basename "$s")"
            fi
        done
    fi

    # 3. Oh My Zsh のカスタムプラグイン/テーマ (Bash 3.2 / macOS 互換)
    local zsh_custom="$t/.oh-my-zsh/custom"
    if [ -d "$zsh_custom" ]; then
        local link
        while IFS= read -r -d '' link; do
            if _is_dotpath_symlink "$link"; then
                rm "$link"
            fi
        done < <(find "$zsh_custom" -type l -print0 2>/dev/null)
        echo "  ✅ Cleaned Oh My Zsh custom links"
    fi
}
