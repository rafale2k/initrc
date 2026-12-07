# syntax=docker/dockerfile:1

# ==========================================
# 1. fzf ダウンロードステージ (公式バイナリの取得)
# ==========================================
FROM alpine:3.25@sha256:69447917796609cfd4bc55d0e4989e311549510ca3c5ee4eb768e25dce5f78bc AS fzf-downloader

ARG FZF_VERSION=v0.75.0
ARG TARGETARCH

RUN --mount=type=cache,target=/var/cache/apk \
    apk add --no-cache curl tar && \
    case "${TARGETARCH}" in \
        amd64) ARCH="amd64" ;; \
        arm64) ARCH="arm64" ;; \
        arm) ARCH="armv7" ;; \
        386) ARCH="386" ;; \
        *) ARCH="amd64" ;; \
    esac && \
    FZF_VER="${FZF_VERSION#v}" && \
    curl -fLsS "https://github.com/junegunn/fzf/releases/download/${FZF_VERSION}/fzf-${FZF_VER}-linux_${ARCH}.tar.gz" \
        | tar xz -C /usr/local/bin fzf && \
    chmod +x /usr/local/bin/fzf

# ==========================================
# 2. Python 仮想環境ビルドステージ
# ==========================================
FROM alpine:3.25@sha256:69447917796609cfd4bc55d0e4989e311549510ca3c5ee4eb768e25dce5f78bc AS python-builder

RUN --mount=type=cache,target=/var/cache/apk \
    apk upgrade --no-cache && \
    apk add --no-cache python3 py3-pip

COPY requirements.txt /tmp/requirements.txt
RUN --mount=type=cache,target=/root/.cache/pip \
    python3 -m venv /opt/venv && \
    /opt/venv/bin/pip install --no-compile --upgrade pip && \
    /opt/venv/bin/pip install --no-compile -r /tmp/requirements.txt && \
    /opt/venv/bin/pip uninstall -y setuptools && \
    # 不要なバイトコードおよびセキュリティスキャナで誤検知される静的SBOMファイルを削除
    find /opt/venv -type d -name "__pycache__" -exec rm -rf {} + && \
    find /opt/venv -name "*.pyc" -delete && \
    find /opt/venv -name "*.cdx.json" -delete && \
    find /opt/venv -type d -name "sboms" -exec rm -rf {} +

# ==========================================
# 3. dotfiles 整理ステージ (不要ファイル削除・サイズ最小化)
# ==========================================
FROM alpine:3.25@sha256:69447917796609cfd4bc55d0e4989e311549510ca3c5ee4eb768e25dce5f78bc AS dotfiles-builder

SHELL ["/bin/ash", "-eo", "pipefail", "-c"]

WORKDIR /build
COPY . .

# 徹底的な不要ファイル削除 (ドキュメント、テスト、サンプル、未使用プラグイン/テーマ)
RUN find . \( -name ".git" -o -name "docs" -o -name "examples" -o -name ".vscode" -o -name ".github" \) -exec rm -rf {} + && \
    find . -mindepth 2 -name "Dockerfile" -delete && \
    find . -name "*.md" -not -name "README.md" -delete && \
    find . \( -name "LICENSE*" -o -name "CHANGELOG*" \) -delete && \
    # oh-my-zshの未使用プラグインとテーマを削除 (サイズ削減の要)
    find oh-my-zsh/plugins -mindepth 1 -maxdepth 1 \
        ! -name "git" \
        ! -name "git-extras" \
        ! -name "docker" \
        ! -name "docker-compose" \
        ! -name "copyfile" \
        ! -name "copypath" \
        ! -name "z" \
        -exec rm -rf {} + && \
    find oh-my-zsh/themes -mindepth 1 -maxdepth 1 \
        ! -name "robbyrussell.zsh-theme" \
        -exec rm -rf {} +

# ==========================================
# 4. 実行ステージ
# ==========================================
FROM alpine:3.25@sha256:69447917796609cfd4bc55d0e4989e311549510ca3c5ee4eb768e25dce5f78bc AS runtime

LABEL org.opencontainers.image.source="https://github.com/rafale2k/initrc"

# Alpine 3.25 標準パッケージによるセキュリティ更新とモダンCLI一式の導入
# ※ py3-pip は不要（/opt/venv を流用）、openssh は openssh-client に限定して脆弱性サーフェスを最小化
RUN --mount=type=cache,target=/var/cache/apk \
    apk upgrade --no-cache && \
    apk add --no-cache \
        bash \
        zsh \
        git \
        curl \
        sudo \
        python3 \
        tree \
        openssh-client \
        openssl \
        zoxide \
        eza \
        bat \
        fd \
        coreutils && \
    adduser -D -u 1000 -G wheel -s /bin/zsh rafale && \
    echo "rafale ALL=(ALL) NOPASSWD:ALL" > /etc/sudoers.d/rafale && \
    chmod 0440 /etc/sudoers.d/rafale

# 各ビルダーからの成果物をコピー (--link によるレイヤーキャッシュ最適化)
COPY --link --from=fzf-downloader /usr/local/bin/fzf /usr/local/bin/fzf
COPY --link --from=python-builder /opt/venv /opt/venv
COPY --link --from=dotfiles-builder --chown=1000:1000 /build /home/rafale/dotfiles

# ユーザー権限でシンボリックリンクを作成（chown処理不要で高速・安全）
USER rafale
WORKDIR /home/rafale

RUN ln -sfn /home/rafale/dotfiles/zsh/.zshrc /home/rafale/.zshrc && \
    ln -sfn /home/rafale/dotfiles/zsh/.p10k.zsh /home/rafale/.p10k.zsh && \
    ln -sfn /home/rafale/dotfiles/oh-my-zsh /home/rafale/.oh-my-zsh && \
    ln -sfn /home/rafale/dotfiles/configs/gitconfig /home/rafale/.gitconfig && \
    mkdir -p /home/rafale/.oh-my-zsh/custom/plugins /home/rafale/.oh-my-zsh/custom/themes && \
    ln -sfn /home/rafale/dotfiles/zsh/plugins/zsh-autosuggestions /home/rafale/.oh-my-zsh/custom/plugins/zsh-autosuggestions && \
    ln -sfn /home/rafale/dotfiles/zsh/plugins/zsh-syntax-highlighting /home/rafale/.oh-my-zsh/custom/plugins/zsh-syntax-highlighting && \
    ln -sfn /home/rafale/dotfiles/zsh/plugins/history-search-multi-word /home/rafale/.oh-my-zsh/custom/plugins/history-search-multi-word && \
    ln -sfn /home/rafale/dotfiles/zsh/themes/powerlevel10k /home/rafale/.oh-my-zsh/custom/themes/powerlevel10k

ENV PATH="/opt/venv/bin:/home/rafale/dotfiles/bin:/home/rafale/dotfiles/scripts:${PATH}"
ENV TERM=xterm-256color
