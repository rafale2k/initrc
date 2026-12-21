#!/bin/bash

# shellcheck disable=SC1091
_sudo() {
    if [ -z "${SUDO_CMD:-}" ]; then "$@"; else $SUDO_CMD "$@"; fi
}

setup_os_repos() {
    if [ "$PM" = "apt" ]; then
        echo "⚙️  Configuring apt..."
        if _sudo apt-get update -qq; then
            _sudo apt-get install -y -qq wget gnupg curl ca-certificates lsb-release xz-utils || true
        fi

        # shellcheck source=/dev/null
        local os_id; os_id=$(. /etc/os-release; echo "$ID")
        local codename; codename=$(lsb_release -cs 2>/dev/null || grep "VERSION_CODENAME" /etc/os-release | cut -d= -f2 | tr -d '"')

        _sudo mkdir -p /etc/apt/keyrings
        if wget -qO- https://raw.githubusercontent.com/eza-community/eza/main/deb.asc | _sudo gpg --dearmor --yes -o /etc/apt/keyrings/gierens.gpg 2>/dev/null; then
            echo "deb [signed-by=/etc/apt/keyrings/gierens.gpg] http://deb.gierens.de stable main" | _sudo tee /etc/apt/sources.list.d/gierens.list > /dev/null
        fi

        if _sudo wget -qO- "https://download.docker.com/linux/${os_id}/gpg" | _sudo gpg --dearmor --yes -o /etc/apt/keyrings/docker.gpg 2>/dev/null; then
            echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.gpg] https://download.docker.com/linux/${os_id} ${codename} stable" | _sudo tee /etc/apt/sources.list.d/docker.list > /dev/null
        fi

    elif [ "$PM" = "dnf" ]; then
        if [ "$OS" = "rhel" ]; then
            _sudo dnf install -y -q epel-release || true
        fi
        _sudo dnf install -y -q xz || true
        _sudo dnf makecache -q || true
    fi
}

install_all_packages() {
    local common_pkgs=(tree git curl vim nano fzf zsh zoxide jq wget pipx git-extras)
    mkdir -p "$HOME/bin"

    echo "📦 Starting Package Installation..."

    # 1. パッケージマネージャーでのインストール
    if command -v apk >/dev/null 2>&1; then
        _sudo apk add --no-cache "${common_pkgs[@]}" fd eza bat-extras || true
    elif command -v brew >/dev/null 2>&1; then
        brew install "${common_pkgs[@]}" fd eza bat || true
    elif command -v apt-get >/dev/null 2>&1; then
        _sudo apt-get update -qq || true
        # Ubuntu/Debian は batcat, fdfind という名前
        _sudo apt-get install -y -qq "${common_pkgs[@]}" fd-find bat || true
    elif command -v dnf >/dev/null 2>&1; then
        # AlmaLinux 等で epel-release が必要な場合への配慮
        _sudo dnf install -y -q epel-release || true
        _sudo dnf install -y -q --allowerasing "${common_pkgs[@]}" fd-find bat || true
    fi

    # 2. 名前の正規化 (batcat -> bat, fdfind -> fd)
    # パッケージマネージャーで入った実体を探して $HOME/bin にリンク
    if [ "$(uname)" = "Linux" ]; then
        # bat の解決
        if command -v batcat >/dev/null 2>&1; then
            ln -sf "$(command -v batcat)" "$HOME/bin/bat"
        elif command -v bat >/dev/null 2>&1; then
            ln -sf "$(command -v bat)" "$HOME/bin/bat"
        fi

        # fd の解決
        if command -v fdfind >/dev/null 2>&1; then
            ln -sf "$(command -v fdfind)" "$HOME/bin/fd"
        elif command -v fd >/dev/null 2>&1; then
            ln -sf "$(command -v fd)" "$HOME/bin/fd"
        fi
    fi

    # 3. 最終救済: それでも bat/fd/eza が無いならバイナリを落とす
    local os_type; os_type=$(uname -s)

    # 汎用 GitHub リリースダウンロード関数
    # 使い方: _download_github_release <tool> <org/repo> <filename_tmpl> [strip]
    #   filename_tmpl 内の __VER__ と __ARCH__ を自動展開する
    _download_github_release() {
        local tool="$1" repo="$2" filename_tmpl="$3" strip="${4:-1}"
        echo "⬇️ Downloading latest $tool binary..."
        local _arch; _arch=$(uname -m)
        local ver; ver=$(curl -fLsS -o /dev/null -w "%{url_effective}" \
            "https://github.com/${repo}/releases/latest" | awk -F/ '{print $NF}')
        [ -z "$ver" ] && { echo "❌ Could not determine latest $tool version."; return 1; }
        local filename="${filename_tmpl//__VER__/$ver}"
        filename="${filename//__ARCH__/$_arch}"
        curl -fLsS "https://github.com/${repo}/releases/download/${ver}/${filename}" \
            | tar xz -C "$HOME/bin" --strip-components="$strip" 2>/dev/null || return 1
        chmod +x "$HOME/bin/$tool"
        echo "✅ $tool installed to $HOME/bin/$tool"
    }

    # eza 救済 (OS 別のターゲット名が必要なため独自処理)
    if ! command -v eza >/dev/null 2>&1 && [ ! -f "$HOME/bin/eza" ]; then
        local e_os="unknown-linux-gnu"
        [ "$os_type" = "Darwin" ] && e_os="apple-darwin"
        _download_github_release "eza" "eza-community/eza" \
            "eza___ARCH__-${e_os}.tar.gz" 0 || true
    fi

    # bat 救済 (Linux のみ)
    if [ "$os_type" = "Linux" ] && ! command -v bat >/dev/null 2>&1 && [ ! -f "$HOME/bin/bat" ]; then
        _download_github_release "bat" "sharkdp/bat" \
            "bat-__VER__-__ARCH__-unknown-linux-musl.tar.gz" || true
    fi

    # fd 救済 (Linux のみ)
    if [ "$os_type" = "Linux" ] && ! command -v fd >/dev/null 2>&1 && [ ! -f "$HOME/bin/fd" ]; then
        _download_github_release "fd" "sharkdp/fd" \
            "fd-__VER__-__ARCH__-unknown-linux-musl.tar.gz" || true
    fi
}

setup_oh_my_zsh() {
    # DOTPATH が未定義なら、このスクリプトがある場所を基準にする（一例）
    : "${DOTPATH:=$HOME/dotfiles}"

    if [ ! -d "$HOME/.oh-my-zsh" ]; then
        echo "インストール中..."
        sh -c "$(curl -fsSL https://raw.githubusercontent.com/ohmyzsh/ohmyzsh/master/tools/install.sh)" "" --unattended
    fi

    local custom_dir="$HOME/.oh-my-zsh/custom"
    mkdir -p "$custom_dir/themes" "$custom_dir/plugins"

    # powerlevel10k のリンク
    if [ -d "$DOTPATH/zsh/themes/powerlevel10k" ]; then
        ln -sfn "$DOTPATH/zsh/themes/powerlevel10k" "$custom_dir/themes/powerlevel10k"
    fi

    echo "🔗 Linking Zsh plugins..."
    for p in zsh-autosuggestions zsh-syntax-highlighting history-search-multi-word; do
        if [ -d "$DOTPATH/zsh/plugins/$p" ]; then
            ln -sfn "$DOTPATH/zsh/plugins/$p" "$custom_dir/plugins/$p"
            echo "✅ Linked $p"
        else
            echo "❌ Plugin not found in $DOTPATH/zsh/plugins/$p"
        fi
    done
}

setup_ai_tools() {
    : "${DOTPATH:=$HOME/dotfiles}"
    if ! command -v llm >/dev/null 2>&1; then
        pipx install llm && pipx inject llm llm-gemini
    fi
    mkdir -p "$HOME/bin"
    if [ -f "$DOTPATH/bin/ginv" ]; then
        chmod +x "$DOTPATH/bin/ginv"
        ln -sfn "$DOTPATH/bin/ginv" "$HOME/bin/ginv"
    else
        echo "⚠️  $DOTPATH/bin/ginv not found." >&2
        return 1
    fi
}

deploy_configs() {
    local target_home="$1"
    safe_replace() {
        DOTPATH_VAL="$DOTPATH" perl -pe 's/__DOTPATH__/$ENV{DOTPATH_VAL}/g' "$1" > "$2"
    }
    safe_replace "$DOTPATH/zsh/.zshrc" "$target_home/.zshrc"
    safe_replace "$DOTPATH/bash/.bashrc" "$target_home/.bashrc"

    # configs/ 配下のドットファイルを一貫してシンボリックリンク
    local name src
    for name in gitconfig gitignore_global vimrc inputrc nanorc; do
        src="$DOTPATH/configs/$name"
        if [ -f "$src" ]; then
            ln -sfn "$src" "$target_home/.$name"
        fi
    done

    # Oh My Bash カスタムテーマをデプロイ (シェル起動時の副作用を排除)
    local osh_dir="${OSH:-$target_home/.oh-my-bash}"
    if [ -d "$osh_dir" ] && [ -f "$DOTPATH/bash/rafale-sre.theme.sh" ]; then
        mkdir -p "$osh_dir/custom/themes/rafale-sre"
        ln -sfn "$DOTPATH/bash/rafale-sre.theme.sh" "$osh_dir/custom/themes/rafale-sre/rafale-sre.theme.sh"
    fi
}

setup_root_loader() {
    local quoted_dotpath
    printf -v quoted_dotpath '%q' "$DOTPATH"
    _sudo bash -c "cat << 'EOF' > /root/.bashrc_rafale
export DOTPATH=${quoted_dotpath}
[ -f \"\$DOTPATH/common/loader.sh\" ] && . \"\$DOTPATH/common/loader.sh\"
EOF"
    if ! _sudo test -f /root/.bashrc || ! _sudo grep -q '.bashrc_rafale' /root/.bashrc; then
        _sudo bash -c "echo 'source /root/.bashrc_rafale' >> /root/.bashrc"
    fi
}

verify_installation() {
    local EXIT_CODE=0
    echo "--- Checking Modern CLI Tools ---"

    check_tool() {
        local cmd=$1
        local alt_name=${2:-""}

        if command -v "$cmd" >/dev/null 2>&1; then
            echo "✅ $cmd found at $(command -v "$cmd")"
            "$cmd" --version 2>/dev/null | head -n 1 || echo "Version: N/A"
        elif [[ -n "$alt_name" ]] && command -v "$alt_name" >/dev/null 2>&1; then
            echo "✅ $alt_name found, using as $cmd (OS-specific name)"
        else
            echo "❌ $cmd (or $alt_name) not found in PATH."
            echo "💡 Hint: Ensure your PATH includes /usr/local/bin or ~/bin"
            return 1
        fi
    }

    # 1. ツールチェック
    check_tool "eza" "exa" || EXIT_CODE=1
    check_tool "bat" "batcat" || EXIT_CODE=1
    check_tool "fd" "fdfind" || EXIT_CODE=1

    echo "--- Checking AI Wrappers ---"
    local TARGET_BIN_DIR="${HOME}/bin"
    if [[ -f "$TARGET_BIN_DIR/ginv" ]]; then
        echo "✅ ginv found at $TARGET_BIN_DIR/ginv"
    else
        echo "⚠️  ginv not found at $TARGET_BIN_DIR/ginv."
        # ginv is optional/generated, so maybe just warn? Or fail if critical.
        # Keeping it as a warning for now based on original script, but original script didn't exit on it?
        # Actually original script said "One or more critical tools are missing" if EXIT_CODE!=0.
        # ginv check didn't set EXIT_CODE in the original script.
    fi

    if [[ $EXIT_CODE -ne 0 ]]; then
        echo "------------------------------------------------"
        echo "🚨 Error: One or more critical tools are missing."
        echo "Please install dependencies before proceeding."
        echo "------------------------------------------------"
        return 1
    fi
    return 0
}
