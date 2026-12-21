#!/usr/bin/env bats

setup() {
  # Mock HOME and DOTPATH with a temporary directory
  MOCK_DIR="$(mktemp -d)"
  export HOME="$MOCK_DIR"
  export DOTPATH="$MOCK_DIR/dotfiles"
  mkdir -p "$DOTPATH"

  # Source the script we are testing
  source "${BATS_TEST_DIRNAME}/../scripts/uninstall_functions.sh"
}

teardown() {
  rm -rf "$MOCK_DIR"
}


@test "remove_initrc_loader removes initrc loader, powerlevel10k config, and .p10k.zsh while keeping unrelated lines" {
  # Mock bashrc and zshrc files
  cat << 'MOCK' > "$HOME/.bashrc"
# some normal bashrc line
export DOTPATH="/tmp/initrc"
source "$DOTPATH/common/loader.sh"
source /root/.bashrc_rafale
export MY_NOTE="p10k reference to keep"
[[ ! -f ~/.p10k.zsh ]] || source ~/.p10k.zsh # powerlevel10k
# another normal line
MOCK

  cat << 'MOCK' > "$HOME/.zshrc"
# some normal zshrc line
export PATH="$HOME/bin:$PATH"
# To customize prompt, run `p10k configure` or edit ~/.p10k.zsh.
[[ ! -f ~/.p10k.zsh ]] || source ~/.p10k.zsh
# Enable Powerlevel10k instant prompt. Should stay close to the top of ~/.zshrc.
if [[ -r "${XDG_CACHE_HOME:-$HOME/.cache}/p10k-instant-prompt-${(%):-%n}.zsh" ]]; then
  source "${XDG_CACHE_HOME:-$HOME/.cache}/p10k-instant-prompt-${(%):-%n}.zsh"
fi
# another normal line
MOCK

  # Create mock .p10k.zsh
  touch "$HOME/.p10k.zsh"

  run remove_initrc_loader "$HOME"

  [ "$status" -eq 0 ]

  # Check output
  [[ "$output" == *"Cleaning up initrc loader"* ]]
  [[ "$output" == *"Removed .p10k.zsh"* ]]

  # .p10k.zsh should be removed
  [ ! -f "$HOME/.p10k.zsh" ]

  # Check that loader and p10k lines are removed, while unrelated lines are kept
  run cat "$HOME/.bashrc"
  [[ "$output" != *"common/loader.sh"* ]]
  [[ "$output" != *".bashrc_rafale"* ]]
  [[ "$output" != *"export DOTPATH="* ]]
  [[ "$output" != *"powerlevel10k"* ]]
  [[ "$output" == *'MY_NOTE="p10k reference to keep"'* ]]
  [[ "$output" == *"# some normal bashrc line"* ]]
  [[ "$output" == *"# another normal line"* ]]

  run cat "$HOME/.zshrc"
  [[ "$output" != *'export PATH="$HOME/bin:$PATH"'* ]]
  [[ "$output" != *"powerlevel10k"* ]]
  [[ "$output" != *"p10k-instant-prompt"* ]]
  [[ "$output" != *"p10k configure"* ]]
  [[ "$output" == *"# some normal zshrc line"* ]]
  [[ "$output" == *"# another normal line"* ]]
}

@test "remove_initrc_symlinks removes standard dotfile symlinks pointing to DOTPATH only" {
  mkdir -p "$DOTPATH/configs"
  touch "$DOTPATH/configs/vimrc" "$DOTPATH/configs/gitconfig" "$DOTPATH/configs/inputrc" "$DOTPATH/configs/gitignore_global"

  # Symlinks pointing into DOTPATH (should be removed)
  ln -s "$DOTPATH/configs/vimrc" "$HOME/.vimrc"
  ln -s "$DOTPATH/configs/gitconfig" "$HOME/.gitconfig"
  ln -s "$DOTPATH/configs/inputrc" "$HOME/.inputrc"

  # Symlink pointing somewhere else (must be preserved)
  ln -s /dev/null "$HOME/.gitignore_global"

  # Regular file (must be preserved)
  touch "$HOME/.nanorc"
  touch "$HOME/regular_file"

  run remove_initrc_symlinks "$HOME"

  [ "$status" -eq 0 ]

  # Removed (pointed to DOTPATH)
  [ ! -L "$HOME/.vimrc" ]
  [ ! -L "$HOME/.gitconfig" ]
  [ ! -L "$HOME/.inputrc" ]

  # Preserved
  [ -L "$HOME/.gitignore_global" ]
  [ -f "$HOME/.nanorc" ]
  [ -f "$HOME/regular_file" ]
}

@test "remove_initrc_symlinks fails safely when DOTPATH is unset" {
  unset DOTPATH
  ln -s /dev/null "$HOME/.vimrc"

  run remove_initrc_symlinks "$HOME"

  [ "$status" -eq 1 ]
  [ -L "$HOME/.vimrc" ]
}

@test "remove_initrc_symlinks removes bin symlinks pointing to DOTPATH only" {
  mkdir -p "$HOME/bin"

  # regular file
  touch "$HOME/bin/my_script"

  # symlink pointing somewhere else
  ln -s /dev/null "$HOME/bin/other_symlink"

  # symlink pointing to DOTPATH
  ln -s "$DOTPATH/bin/initrc_script" "$HOME/bin/initrc_symlink"

  run remove_initrc_symlinks "$HOME"

  [ "$status" -eq 0 ]

  # Preserved
  [ -f "$HOME/bin/my_script" ]
  [ -L "$HOME/bin/other_symlink" ]

  # Removed
  [ ! -L "$HOME/bin/initrc_symlink" ]
}

@test "remove_initrc_symlinks removes oh-my-zsh custom plugins symlinks pointing to DOTPATH only" {
  local zsh_custom="$HOME/.oh-my-zsh/custom"
  mkdir -p "$zsh_custom/plugins"
  mkdir -p "$zsh_custom/themes"

  # Regular file
  touch "$zsh_custom/plugins/regular_plugin"

  # Symlink pointing somewhere else
  ln -s /dev/null "$zsh_custom/plugins/other_symlink"

  # Symlink pointing to DOTPATH
  ln -s "$DOTPATH/zsh/custom/plugins/initrc_plugin" "$zsh_custom/plugins/initrc_symlink"

  # Sub-directory symlink pointing to DOTPATH
  mkdir -p "$zsh_custom/themes/mytheme"
  ln -s "$DOTPATH/zsh/custom/themes/initrc_theme" "$zsh_custom/themes/mytheme/initrc_symlink"

  run remove_initrc_symlinks "$HOME"

  [ "$status" -eq 0 ]

  # Preserved
  [ -f "$zsh_custom/plugins/regular_plugin" ]
  [ -L "$zsh_custom/plugins/other_symlink" ]

  # Removed
  [ ! -L "$zsh_custom/plugins/initrc_symlink" ]
  [ ! -L "$zsh_custom/themes/mytheme/initrc_symlink" ]
}
