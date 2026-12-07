#!/bin/bash
# ------------------------------------------------------------------------------
# common/_env_detector.sh: 環境識別 (OS種別 / 実行環境アイコン) - ゼロフォーク高速版
# ------------------------------------------------------------------------------

# --- 1. OS 種別 / パッケージマネージャー / sudo コマンドの統一判定 ---
case "${OSTYPE:-}" in
    darwin*) OS_TYPE="Darwin" ;;
    linux*)  OS_TYPE="Linux" ;;
    *)       OS_TYPE=$(uname -s) ;;
esac
export OS_TYPE

if [ "$OS_TYPE" = "Darwin" ]; then
    OS="mac"
    PM="brew"
    SUDO_CMD=""
    # Mac: Homebrew の標準パスを追加 (重複防止)
    case ":$PATH:" in
        *":/opt/homebrew/bin:"*) ;;
        *) export PATH="/opt/homebrew/bin:/usr/local/bin:$PATH" ;;
    esac
else
    # Linux 系 (外部 grep を使わず純粋シェルで高速判定)
    if [ -f /etc/debian_version ]; then
        OS="debian"; PM="apt"
    elif [ -f /etc/redhat-release ]; then
        OS="rhel"; PM="dnf"
    elif [ -f /etc/alpine-release ]; then
        OS="alpine"; PM="apk"
    else
        OS="linux"; PM="unknown"
    fi
    SUDO_CMD="sudo"

    # Linux: コマンド名の正規化エイリアス
    if command -v batcat >/dev/null 2>&1; then alias bat='batcat'; fi
    if command -v fdfind >/dev/null 2>&1; then alias fd='fdfind'; fi
fi

export OS PM SUDO_CMD

# --- 2. 実行環境アイコン (外部コマンド fork なし) ---
get_env_icon() {
    if [ -f /.dockerenv ]; then
        echo "🐳" # Docker コンテナ
        return
    fi

    if [ -r /proc/version ]; then
        local _proc_ver
        read -r _proc_ver < /proc/version 2>/dev/null || true
        case "$_proc_ver" in
            *[Mm]icrosoft*|*WSL*)
                echo "🪟" # WSL
                return
                ;;
        esac
    fi

    if [ -r /proc/device-tree/model ]; then
        local _dt_model
        read -r _dt_model < /proc/device-tree/model 2>/dev/null || true
        case "$_dt_model" in
            *"Raspberry Pi"*)
                echo "🍓" # Raspberry Pi
                return
                ;;
        esac
    fi

    if [[ "${HOSTNAME:-}" == *"cloud"* ]]; then
        echo "☁️" # クラウド系ホスト
    else
        echo "🏠" # ローカル物理マシン
    fi
}

ENV_ICON=$(get_env_icon)
export ENV_ICON
