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

if [[ ! -s "$SDKMAN_DIR/bin/sdkman-init.sh" ]]; then
    install_sdkman || exit 1
fi
if [[ ! -f "$SDKMAN_DIR/etc/config" ]]; then
    stow -d "$HOME/.dotfiles" -t "$HOME" -S sdkman || exit 1
fi

source "$SDKMAN_DIR/bin/sdkman-init.sh" || exit 1
if [[ ! -d "$SDKMAN_DIR/candidates/java/current" ]]; then
    sdk install java 25.0.5.1.2-amzn || exit 1
fi
if [[ ! -d "$SDKMAN_DIR/candidates/maven/current" ]]; then
    sdk install maven 3.9.12 || exit 1
fi
