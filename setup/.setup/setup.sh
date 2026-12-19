#!/bin/bash

set -o pipefail

# Define package lists
readonly BASE_PACKAGE_LIST=(
    zsh
    stow
    git
    python3
    wget
    curl
    screen
    vim
    tmux
    gpg
    git-delta
    pipx
    fzf
    direnv
    ripgrep
    tree-sitter-cli
)

readonly DEVELOP_PACKAGE_LIST=(
    neovim
)

readonly SERVER_PACKAGE_LIST=(
    fail2ban
)

readonly EXTRA_INSTALLER_LIST=(
    cargo-install.sh
    pipx-install.sh
    vim-install.sh
    playwright-config-install.sh
)

# Define package manager settings
init_package_manager() {
    case "$OSTYPE" in
        freebsd*)
            command -v sudo >/dev/null 2>&1 || {
                echo "sudo is required; install it as root before running this script"
                exit 1
            }
            MANAGER_COMMAND=(sudo pkg)
            MANAGER_INSTALL=(install -y)
            MANAGER_UPDATE=(update)
            MANAGER_PACKAGE_LIST=(
                sudo
                fd-find
            )
            ;;
        linux-gnu*)
            command -v sudo >/dev/null 2>&1 || {
                echo "sudo is required; install it as root before running this script"
                exit 1
            }
            if command -v apt-get >/dev/null 2>&1; then
                MANAGER_COMMAND=(sudo apt-get)
                MANAGER_INSTALL=(install -y)
                MANAGER_UPDATE=(update)
                MANAGER_PACKAGE_LIST=(
                    build-essential
                    libssl-dev
                    sudo
                    fd-find
                )
            elif command -v yum >/dev/null 2>&1; then
                MANAGER_COMMAND=(sudo yum)
                MANAGER_INSTALL=(install -y)
                MANAGER_UPDATE=(makecache)
                MANAGER_PACKAGE_LIST=(
                    gcc
                    openssl-devel
                    sudo
                    fd-find
                )
            elif command -v pacman >/dev/null 2>&1; then
                MANAGER_COMMAND=(sudo pacman)
                MANAGER_INSTALL=(-S --noconfirm --needed)
                MANAGER_UPDATE=(-Syu --noconfirm --needed)
                MANAGER_PACKAGE_LIST=(
                    base-devel
                    sudo
                    fd
                )
            else
                echo "Unsupported package manager"
                exit 1
            fi
            ;;
        darwin*)
            if command -v brew >/dev/null 2>&1; then
                MANAGER_COMMAND=(brew)
                MANAGER_INSTALL=(install)
                MANAGER_UPDATE=(update)
                MANAGER_PACKAGE_LIST=(fd)
            else
                echo "Unsupported package manager"
                exit 1
            fi
            ;;
        *)
            echo "Unsupported OS"
            exit 1
            ;;
    esac
}

# Define functions for installing packages, initializing sheldon, stowing dotfiles, and checking if running as root
install_packages() {
    local profile="$1"
    local all_package_list=("${BASE_PACKAGE_LIST[@]}")
    case "$profile" in
        "dev")
            all_package_list+=("${DEVELOP_PACKAGE_LIST[@]}")
            if [[ $OSTYPE == linux-gnu* ]]; then
                all_package_list+=(zip unzip)
            fi
            ;;
        "server")
            all_package_list+=("${SERVER_PACKAGE_LIST[@]}")
            ;;
        *)
            echo "Usage: $0 [dev|server]"
            exit 1
            ;;
    esac
    all_package_list+=("${MANAGER_PACKAGE_LIST[@]}")

    "${MANAGER_COMMAND[@]}" "${MANAGER_UPDATE[@]}" || return 1
    echo "All package list: ${all_package_list[*]}"
    "${MANAGER_COMMAND[@]}" "${MANAGER_INSTALL[@]}" "${all_package_list[@]}"
}

init_sheldon() {
    mkdir -p "$HOME/.sheldon"
}

stow_dotfiles() {
    bash "$HOME/.dotfiles/script/.script/bin/dotfile" stow
}

exit_if_root() {
    if [[ $EUID -eq 0 ]]; then
        echo "This script should not be run as root"
        exit 1
    fi
}

# Run functions
exit_if_root
init_package_manager
init_sheldon || exit 1
PROFILE="${1:-}"
install_packages "$PROFILE" || exit 1
if [[ $PROFILE == dev && ( $OSTYPE == linux-gnu* || $OSTYPE == darwin* ) ]]; then
    bash "$(dirname "$0")/installer/sdkman-install.sh" || exit 1
fi
for installer in "${EXTRA_INSTALLER_LIST[@]}"; do
    bash "$(dirname "$0")/installer/$installer" "$PROFILE" || exit 1
done
if [[ $PROFILE == dev && ( $OSTYPE == linux-gnu* || $OSTYPE == darwin* ) ]]; then
    bash "$(dirname "$0")/installer/node-install.sh" || exit 1
    bash "$(dirname "$0")/installer/opencode-install.sh" || exit 1
fi
stow_dotfiles || exit 1
