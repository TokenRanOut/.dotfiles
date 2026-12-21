#!/bin/bash

if ! command -v nvim >/dev/null; then
    echo "Neovim 0.12+ is required. Run dotfile install nvim." >&2
    exit 1
fi
version=$(nvim --version) || exit 1
if [[ ! $version =~ ^NVIM\ v([0-9]+)\.([0-9]+) ]] ||
    (( BASH_REMATCH[1] == 0 && BASH_REMATCH[2] < 12 )); then
    echo "Neovim 0.12+ is required. Found ${version%%$'\n'*}. Upgrade and retry." >&2
    exit 1
fi

# A caller's Git worktree/index must never redirect plugin operations.
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_COMMON_DIR GIT_OBJECT_DIRECTORY
export GIT_TERMINAL_PROMPT=0
exec nvim --headless -u NONE -i NONE -n -l "$HOME/.dotfiles/setup/.setup/installer/nvim.lua" "$1"
