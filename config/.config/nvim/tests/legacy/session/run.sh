#!/bin/sh
set -eu
umask 077
here=$(CDPATH= cd -P "$(dirname "$0")" && pwd -P)
config=${EDITOR_LEGACY_CONFIG:?请指定旧版 Neovim 配置副本的目录}
config=$(CDPATH= cd -P "$config" && pwd -P)
nvim=$(command -v nvim)
base=${TMPDIR:-/tmp}
if [ -d "${base%/}/opencode" ]; then base=${base%/}/opencode; fi
box=$(mktemp -d "${base%/}/nvim-session.XXXXXX")
box=$(CDPATH= cd -P "$box" && pwd -P)
trap 'rm -rf "$box"' EXIT
trap 'exit 1' HUP INT TERM
cd "$box"
mkdir home config data state cache run tmp empty
cp -RL "$config" config/nvim
env -i HOME="$box/home" TMPDIR="$box/tmp" PATH="${nvim%/*}:/usr/bin:/bin" SHELL=/bin/sh LANG=en_US.UTF-8 \
  XDG_CONFIG_HOME="$box/config" XDG_DATA_HOME="$box/data" XDG_STATE_HOME="$box/state" \
  XDG_CACHE_HOME="$box/cache" XDG_RUNTIME_DIR="$box/run" XDG_CONFIG_DIRS="$box/empty" XDG_DATA_DIRS="$box/empty" \
  SESSION_TEST_BOX="$box" SESSION_TEST_CONFIG="$box/config/nvim" \
  "$nvim" -u NONE -i NONE -n -l "$here/cases.lua"
