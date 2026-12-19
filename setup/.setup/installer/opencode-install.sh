#!/bin/bash

set -eo pipefail
export PATH="$HOME/.opencode/bin:$HOME/.local/bin:$PATH"

if ! command -v opencode >/dev/null; then
    curl -fsSL https://opencode.ai/v2/install | bash -s -- --no-modify-path
fi
