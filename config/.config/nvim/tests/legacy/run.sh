#!/bin/sh
set -eu
umask 077

tests=$(CDPATH= cd -P "$(dirname "$0")" && pwd -P)
case "$#:${1:-}" in
  0:) mode=acceptance ;;
  1:--self-test) mode=self-test ;;
  *) echo "用法：$0 [--self-test]" >&2; exit 2 ;;
esac

if [ "$mode" = acceptance ]; then
  config=${EDITOR_LEGACY_CONFIG:?请指定旧版 Neovim 配置副本的目录}
  command -v rg >/dev/null || { echo "全文搜索验收需要 ripgrep（rg）。" >&2; exit 2; }
fi

nvim=$(command -v nvim) || { echo "找不到 nvim。" >&2; exit 2; }
base=${TMPDIR:-/tmp}
if [ -d "${base%/}/opencode" ]; then base=${base%/}/opencode; fi
box=$(mktemp -d "${base%/}/nv.XXXXXX")
box=$(CDPATH= cd -P "$box" && pwd -P)
trap 'rm -rf "$box"' EXIT
trap 'exit 129' HUP
trap 'exit 130' INT
trap 'exit 143' TERM
mkdir -p "$box/home" "$box/cfg" "$box/data" "$box/state" "$box/cache" \
  "$box/run" "$box/tmp" "$box/empty" "$box/bin"
if [ "$mode" = acceptance ]; then cp -RL "$config" "$box/cfg/nvim"; fi

for tool in nvim rg sh; do
  if binary=$(command -v "$tool"); then ln -s "$binary" "$box/bin/$tool"; fi
done
cd "$box"
env -i HOME="$box/home" PATH="$box/bin" SHELL=/bin/sh LANG=en_US.UTF-8 \
  TMPDIR="$box/tmp" XDG_CONFIG_HOME="$box/cfg" XDG_DATA_HOME="$box/data" \
  XDG_CACHE_HOME="$box/cache" XDG_STATE_HOME="$box/state" XDG_RUNTIME_DIR="$box/run" \
  XDG_CONFIG_DIRS="$box/empty" XDG_DATA_DIRS="$box/empty" NVIM_APPNAME=nvim \
  EDITOR_TEST_BOX="$box" EDITOR_TESTS="$tests" EDITOR_TEST_MODE="$mode" \
  "$nvim" -u NONE -i NONE -n -l "$tests/ui.lua"
