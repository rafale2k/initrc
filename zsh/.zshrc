# ------------------------------------------------------------------------------
# .zshrc: 司令塔 (Powerlevel10k & Loader)
# ------------------------------------------------------------------------------

# 1. Powerlevel10k インスタントプロンプト (最優先)
if [[ -r "${XDG_CACHE_HOME:-$HOME/.cache}/p10k-instant-prompt-${USER}.zsh" ]]; then
  source "${XDG_CACHE_HOME:-$HOME/.cache}/p10k-instant-prompt-${USER}.zsh"
fi

# 2. パス・基本環境変数定義 (typeset -U で重複を自動排除)
export DOTPATH="${DOTPATH:-$HOME/dotfiles}"
export ZSH="$HOME/.oh-my-zsh"
export EDITOR=nano
export TERM=xterm-256color
export COLORTERM=truecolor

typeset -U path
path=(
  "$DOTPATH/bin"
  "$DOTPATH/scripts"
  "$HOME/bin"
  "$HOME/.local/bin"
  /usr/local/bin
  $path
)
export PATH

# 3. Oh My Zsh 高速化設定 (サブモジュール管理のため自動更新・compaudit を無効化)
zstyle ':omz:update' mode disabled
export ZSH_DISABLE_COMPFIX=true
export ZSH_AUTOSUGGEST_USE_ASYNC=1
export ZSH_AUTOSUGGEST_MANUAL_REBIND=1

ZSH_THEME="powerlevel10k/powerlevel10k"

plugins=(
  git
  git-extras
  docker
  docker-compose
  copyfile
  copypath
  zsh-autosuggestions
  zsh-syntax-highlighting
  history-search-multi-word
)

# Oh My Zsh の読み込み
source "$ZSH/oh-my-zsh.sh"
unalias _ 2>/dev/null

# 4. Powerlevel10k 設定読み込み
if [[ -f "$DOTPATH/zsh/.p10k.zsh" ]]; then
  source "$DOTPATH/zsh/.p10k.zsh"
elif [[ -f ~/.p10k.zsh ]]; then
  source ~/.p10k.zsh
fi

# ------------------------------------------------------------------------------
# 5. 各種設定ファイルの読み込み (重複ロードを排除し各1回のみ実行)
# ------------------------------------------------------------------------------

# [Common] 共通設定 (System / Navigation / Git / Docker / AI)
[[ -r "$DOTPATH/common/loader.sh" ]] && source "$DOTPATH/common/loader.sh"

# [Zsh Specific] Zsh固有設定 (options / hooks)
[[ -r "$DOTPATH/zsh/options.zsh" ]] && source "$DOTPATH/zsh/options.zsh"
[[ -r "$DOTPATH/zsh/hooks.zsh" ]]   && source "$DOTPATH/zsh/hooks.zsh"

# [Tools] 外部ツール初期化 (fzf 等)
[[ -r ~/.fzf.zsh ]] && source ~/.fzf.zsh

# 6. 環境アイコンをプロンプト先頭へ反映
if [[ -n "${ENV_ICON:-}" ]]; then
  PROMPT="$ENV_ICON $PROMPT"
fi
