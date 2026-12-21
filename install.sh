#!/bin/bash
set -u

# --- 🏷️ Version Definition ---
# DOTPATH をスクリプトの場所から確定 (INSTALL_DIR は DOTPATH と同一のため統合)
DOTPATH=$(cd "$(dirname "$0")" || exit 1; pwd)
export DOTPATH
VERSION=$(<"$DOTPATH/VERSION")

# --- 🚀 Start Message ---
echo "🎯 Starting installation v${VERSION} from ${DOTPATH}..."

# 共通関数の読み込み
if [ -f "$DOTPATH/scripts/install_functions.sh" ]; then
    # shellcheck source=scripts/install_functions.sh
    source "$DOTPATH/scripts/install_functions.sh"
else
    echo "❌ Error: scripts/install_functions.sh not found."
    exit 1
fi

# 1. OS判定
OS="unknown"; PM="unknown"; SUDO_CMD="sudo"
if [ "$(uname)" = "Darwin" ]; then
    OS="mac"; PM="brew"; SUDO_CMD=""
elif [ -f /etc/debian_version ]; then
    OS="debian"; PM="apt"
elif [ -f /etc/redhat-release ]; then
    OS="rhel"; PM="dnf"
fi
echo "🌍 Detected OS: $OS (using $PM)"
export PM OS SUDO_CMD

# 2. SSH鍵の生成
echo "🔐 Checking SSH keys..."
mkdir -p "$HOME/.ssh" && chmod 700 "$HOME/.ssh"
if [ ! -f "$HOME/.ssh/id_ed25519" ]; then
    ssh-keygen -t ed25519 -C "$(hostname)" -f "$HOME/.ssh/id_ed25519" -N ""
fi

# 3. 実行シークエンス
setup_os_repos           # リポジトリ準備
install_all_packages     # パッケージ + git-extras インストール

echo "🔗 Syncing submodules..."
# .git がなくても、中身が空っぽなら強制的に取得しに行く
if [ -d "$DOTPATH/.git" ] || [ -f "$DOTPATH/zsh/.zshrc" ]; then
     git config --global --add safe.directory "$DOTPATH"
     # .git がない場合は、ここで改めて clone するか init する
     git -C "$DOTPATH" submodule update --init --recursive || echo "⚠️ Submodule sync failed"

    # Apply patches
    echo "🩹 Applying patches..."
    patch -d "$DOTPATH" -p0 < "$DOTPATH/patches/alias-finder-remove-backward-compatibility.patch" --forward || echo "⚠️ Patch failed or already applied"
    patch -d "$DOTPATH" -p0 < "$DOTPATH/patches/powerlevel10k-vcs-bold.patch" --forward || echo "⚠️ Patch failed or already applied"
    patch -p1 < "$DOTPATH/patches/zsh-syntax-highlighting/0001-highlight-pipeline-starts-if-multifuncdef.patch" --directory="$DOTPATH/zsh/plugins/zsh-syntax-highlighting" --forward || echo "⚠️ Patch failed or already applied"
else
     echo "⚠️ Context unknown, skipping..."
fi

setup_oh_my_zsh          # OMZ & プラグインリンク
setup_ai_tools           # AI ツール (ginv) リンク作成
deploy_configs "$HOME"   # 設定ファイル展開

# 4. Git Identity (固定値を注入せず、未設定時は ~/.gitconfig.local の利用を案内)
if [ -z "$(git config --global user.name || true)" ]; then
    echo "ℹ️  Git user.name is not set. Configure it in ~/.gitconfig.local (see configs/.gitconfig.local.template)."
fi

# 5. Root対応 & PATH設定
setup_root_loader "$HOME"

echo "⚙️  Verifying PATH in .zshrc..."
# shellcheck disable=SC2016
if [ -f "$HOME/.zshrc" ] && ! grep -qF 'export PATH="$HOME/bin:$PATH"' "$HOME/.zshrc"; then
    _tmp_zshrc=$(mktemp)
    {
        # shellcheck disable=SC2016
        printf 'export PATH="$HOME/bin:$PATH"\n'
        cat "$HOME/.zshrc"
    } > "$_tmp_zshrc" && mv "$_tmp_zshrc" "$HOME/.zshrc"
    rm -f "$_tmp_zshrc"
fi

export PATH="$HOME/bin:$PATH"

# 6. Verification
if ! verify_installation; then
    echo "⚠️  Some tools failed to verify. Please check the logs above."
fi

echo "✨ All processes completed successfully! (v${VERSION})"
echo "🚀 Run 'exec zsh -l' to start your new environment."
