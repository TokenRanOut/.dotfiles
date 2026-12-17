#!/bin/sh
set -eu
umask 077

tests=$(CDPATH= cd -P "$(dirname "$0")" && pwd -P)
config=${tests%/tests}
mode=acceptance
case "$#:${1:-}" in
  0:) ;;
  1:--self-test) mode=self-test ;;
  1:--list) mode=list ;;
  2:--case) [ -n "$2" ] || exit 2 ;;
  *) echo "用法：$0 [--self-test | --list | --case 名称]" >&2; exit 2 ;;
esac

need() { command -v "$1" || { echo "缺少命令：$1" >&2; exit 2; }; }
nvim=$(need nvim)
base=${TMPDIR:-/tmp}
if [ -d "${base%/}/opencode" ]; then base=${base%/}/opencode; fi
box=$(mktemp -d "${base%/}/nv.XXXXXX")
box=$(CDPATH= cd -P "$box" && pwd -P)
trap 'rm -rf "$box"' 0
trap 'exit 129' HUP
trap 'exit 130' INT
trap 'exit 143' TERM
mkdir -p "$box/home" "$box/cfg" "$box/data" "$box/state" "$box/cache" \
  "$box/run" "$box/tmp" "$box/empty" "$box/bin"
ln -s "$nvim" "$box/bin/nvim"
ln -s /bin/sh "$box/bin/sh"
store= rsync= git=
if [ "$mode" = acceptance ]; then
  for tool in rg fd sleep; do
    if [ "$tool" = fd ] && ! command -v fd >/dev/null 2>&1; then
      binary=$(need fdfind)
    else
      binary=$(need "$tool")
    fi
    ln -s "$binary" "$box/bin/$tool"
  done
  git=$(need git)
  rsync=$(need rsync)
  ln -s "$git" "$box/bin/git"
  ln -s "$rsync" "$box/bin/rsync"
  store=${EDITOR_TEST_PLUGIN_STORE:-${XDG_DATA_HOME:-$HOME/.local/share}/nvim/lazy}
  [ -d "$store" ] || { echo "找不到本地插件目录：$store" >&2; exit 2; }
  store=$(CDPATH= cd -P "$store" && pwd -P)
  mkdir -p "$box/cfg/nvim"
  "$rsync" -a --safe-links --exclude=/tests --exclude=/.git "$config/" "$box/cfg/nvim/"
fi
cp -R "$tests" "$box/tests"

cd "$box"
env -i HOME="$box/home" PATH="$box/bin" SHELL=/bin/sh LANG=en_US.UTF-8 \
  TMPDIR="$box/tmp" XDG_CONFIG_HOME="$box/cfg" XDG_DATA_HOME="$box/data" \
  XDG_CACHE_HOME="$box/cache" XDG_STATE_HOME="$box/state" XDG_RUNTIME_DIR="$box/run" \
  XDG_CONFIG_DIRS="$box/empty" XDG_DATA_DIRS="$box/empty" NVIM_APPNAME=nvim \
  EDITOR_TEST_BOX="$box" EDITOR_TESTS="$box/tests" EDITOR_TEST_MODE="$mode" \
  EDITOR_TEST_FILTER="${2:-}" EDITOR_TEST_PLUGIN_STORE="$store" EDITOR_TEST_RSYNC="$rsync" EDITOR_TEST_GIT="$git" \
  "$nvim" -u NONE -i NONE -n -l "$box/tests/ui.lua"
