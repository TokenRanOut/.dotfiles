#!/bin/bash

set -eo pipefail
export PATH="$HOME/.local/bin:$HOME/.cargo/bin:$PATH"

if ! command -v node >/dev/null || ! command -v npm >/dev/null; then
    fnm_env=$(fnm env --shell bash)
    eval "$fnm_env"
    fnm install --lts --use
fi

if ! command -v codegraph >/dev/null; then
    npm install --global --prefix "$HOME/.local" @colbymchenry/codegraph
fi
