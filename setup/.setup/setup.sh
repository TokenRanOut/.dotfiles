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
    FD_PACKAGE=fd-find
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
                )
            elif command -v yum >/dev/null 2>&1; then
                MANAGER_COMMAND=(sudo yum)
                MANAGER_INSTALL=(install -y)
                MANAGER_UPDATE=(makecache)
                MANAGER_PACKAGE_LIST=(
                    gcc
                    openssl-devel
                    sudo
                )
            elif command -v pacman >/dev/null 2>&1; then
                MANAGER_COMMAND=(sudo pacman)
                MANAGER_INSTALL=(-S --noconfirm --needed)
                MANAGER_UPDATE=(-Syu --noconfirm --needed)
                MANAGER_PACKAGE_LIST=(
                    base-devel
                    sudo
                )
                FD_PACKAGE=fd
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
                MANAGER_PACKAGE_LIST=()
                FD_PACKAGE=fd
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
                all_package_list+=(zip unzip tar gzip coreutils)
            else
                all_package_list+=(tree-sitter-cli)
            fi
            ;;
        "server")
            all_package_list+=("${SERVER_PACKAGE_LIST[@]}" tree-sitter-cli)
            ;;
        *)
            echo "Usage: $0 <dev|server|nvim>"
            exit 1
            ;;
    esac
    all_package_list+=("${MANAGER_PACKAGE_LIST[@]}" "$FD_PACKAGE")

    "${MANAGER_COMMAND[@]}" "${MANAGER_UPDATE[@]}" || return 1
    echo "All package list: ${all_package_list[*]}"
    "${MANAGER_COMMAND[@]}" "${MANAGER_INSTALL[@]}" "${all_package_list[@]}"
}

install_nvim() {
    local packages=() target="${XDG_CONFIG_HOME:-$HOME/.config}"
    command -v nvim >/dev/null || packages+=(neovim)
    command -v git >/dev/null || packages+=(git)
    command -v rg >/dev/null || packages+=(ripgrep)
    command -v stow >/dev/null || packages+=(stow)
    command -v curl >/dev/null || packages+=(curl)
    if ! command -v tar >/dev/null; then
        if [[ $OSTYPE == darwin* ]]; then packages+=(gnu-tar); else packages+=(tar); fi
    fi
    if ! command -v cc >/dev/null && ! command -v clang >/dev/null && ! command -v gcc >/dev/null; then
        case "$OSTYPE" in
            darwin*) echo "Install Xcode Command Line Tools with xcode-select --install first." >&2; return 1 ;;
            freebsd*) packages+=(llvm) ;;
            *) packages+=(gcc) ;;
        esac
    fi
    if [[ $OSTYPE == linux-gnu* ]]; then
        command -v gzip >/dev/null || packages+=(gzip)
        command -v sha256sum >/dev/null || packages+=(coreutils)
    else
        command -v tree-sitter >/dev/null || packages+=(tree-sitter-cli)
    fi
    local need_fd=false
    command -v fd >/dev/null || command -v fdfind >/dev/null || need_fd=true
    if [[ ${#packages[@]} -gt 0 || $need_fd == true ]]; then
        init_package_manager
        if [[ $need_fd == true ]]; then packages+=("$FD_PACKAGE"); fi
        # The full Arch profile refreshes and upgrades the entire system.
        if [[ ${MANAGER_COMMAND[1]} != pacman ]]; then
            "${MANAGER_COMMAND[@]}" "${MANAGER_UPDATE[@]}" || return 1
        fi
        "${MANAGER_COMMAND[@]}" "${MANAGER_INSTALL[@]}" "${packages[@]}" || return 1
    fi
    mkdir -p "$target/nvim" || return 1
    stow --no-folding --ignore=".DS_Store" -d "$HOME/.dotfiles/config/.config" -t "$target/nvim" -R nvim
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
PROFILE="${1:-}"
if [[ $PROFILE == nvim ]]; then
    export PATH="$HOME/.local/bin:$PATH"
    install_nvim || exit 1
    exec bash "$(dirname "$0")/installer/nvim.sh" install
fi
init_package_manager
init_sheldon || exit 1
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
if [[ $PROFILE == dev ]]; then
    exec bash "$(dirname "$0")/installer/nvim.sh" install
fi
