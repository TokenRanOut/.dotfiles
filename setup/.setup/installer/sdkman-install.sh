#!/bin/bash

set -o pipefail
export SDKMAN_DIR="$HOME/.sdkman"

install_sdkman() (
    # The installer appends defaults to etc/config, which may point into dotfiles.
    local staging
    staging=$(mktemp -d) || exit 1
    trap 'rm -rf "$staging"' EXIT
    curl -fsSL 'https://get.sdkman.io?rcupdate=false' |
        SDKMAN_DIR="$staging/sdkman" bash || exit 1
    rm "$staging/sdkman/etc/config" || exit 1
    mkdir -p "$SDKMAN_DIR/etc" || exit 1
    cp -Rn "$staging/sdkman/." "$SDKMAN_DIR/"
)

# Expand legacy Stow links before the installer writes runtime files.
if [[ -L "$SDKMAN_DIR" || -L "$SDKMAN_DIR/etc" || ! -f "$SDKMAN_DIR/etc/config" ]]; then
    stow --no-folding -d "$HOME/.dotfiles" -t "$HOME" -R sdkman || exit 1
    if [[ -L "$SDKMAN_DIR" || -L "$SDKMAN_DIR/etc" ]]; then
        echo "Cannot install SDKMAN through a directory symlink: $SDKMAN_DIR or $SDKMAN_DIR/etc" >&2
        exit 1
    fi
fi
if [[ ! -s "$SDKMAN_DIR/bin/sdkman-init.sh" ]]; then
    install_sdkman || exit 1
fi

source "$SDKMAN_DIR/bin/sdkman-init.sh" || exit 1
if [[ ! -d "$SDKMAN_DIR/candidates/java/current" ]]; then
    sdk install java 25.0.5.1.2-amzn || exit 1
fi
if [[ ! -d "$SDKMAN_DIR/candidates/maven/current" ]]; then
    sdk install maven 3.9.12 || exit 1
fi
