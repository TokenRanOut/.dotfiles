#!/bin/sh
# Exercise the public CLI against local mirrors, with no network or user state.
set -eu
root=$(CDPATH= cd -P "$(dirname "$0")/../../../.." && pwd -P)
store=${EDITOR_TEST_PLUGIN_STORE:-${XDG_DATA_HOME:-$HOME/.local/share}/nvim/lazy}
base=${TMPDIR:-/tmp}
if [ -d "$base/opencode" ]; then base=$base/opencode; fi
box=$(mktemp -d "$base/nvim-bootstrap.XXXXXX")
trap 'rm -rf "$box"' EXIT
export HOME="$box/home" XDG_CONFIG_HOME="$box/home/.config" XDG_DATA_HOME="$box/data"
export XDG_STATE_HOME="$box/state" XDG_CACHE_HOME="$box/cache" TMPDIR="$box"
export GIT_CONFIG_NOSYSTEM=1 GIT_ALLOW_PROTOCOL=file GIT_NO_LAZY_FETCH=1
unset NVIM_APPNAME NVIM GIT_CONFIG_GLOBAL GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE
repo=$HOME/.dotfiles
mkdir -p "$repo/config/.config" "$repo/setup/.setup/installer" "$repo/script/.script/bin"
cp -R "$root/config/.config/nvim" "$repo/config/.config/"
cp "$root/setup/.setup/setup.sh" "$repo/setup/.setup/"
cp "$root/setup/.setup/installer/nvim.sh" "$repo/setup/.setup/installer/"
cp "$root/setup/.setup/installer/nvim.lua" "$repo/setup/.setup/installer/"
cp "$root/script/.script/bin/dotfile" "$repo/script/.script/bin/"
mkdir -p "$repo/config/.config/other" "$box/bin"
touch "$repo/config/.config/other/unrelated"
# A missing dependency must never invoke a real package manager in this test.
for tool in sudo brew; do
    printf '#!/bin/sh\nexit 99\n' >"$box/bin/$tool"
    chmod +x "$box/bin/$tool"
done
export PATH="$box/bin:$PATH"
cd "$HOME"
dotfile() { bash "$repo/script/.script/bin/dotfile" "$@"; }
reject() {
    if dotfile "$@" >"$box/output" 2>&1; then
        echo "Unexpected success: $*" >&2
        exit 1
    fi
}
reject nvim install
reject nvim sync
reject nvim doctor
reject install invalid
reject sync
reject doctor nvim extra
reject doctor nvim
reject sync nvim
test ! -d "$XDG_DATA_HOME/nvim/lazy"
# Simulate a machine with only Bash and a package manager. Stop before Stow.
mkdir "$box/minimal"
ln -s "$(command -v bash)" "$box/minimal/bash"
for tool in brew sudo apt-get; do
    printf '%s\n' '#!/bin/sh' 'echo "$*" >>"$HOME/packages"' 'case "$*" in *install*) exit 99;; esac' >"$box/minimal/$tool"
    chmod +x "$box/minimal/$tool"
done
(export PATH="$box/minimal"; reject install nvim)
grep -Eq 'install (.* )?neovim git ripgrep stow (fd|fd-find)$' "$HOME/packages"
test ! -d "$XDG_CONFIG_HOME/nvim"
reject install nvim
test -L "$XDG_CONFIG_HOME/nvim/init.lua" || { tail -30 "$box/output"; exit 1; }
test ! -L "$XDG_CONFIG_HOME/nvim"
test ! -e "$XDG_CONFIG_HOME/init.lua"
test ! -e "$XDG_CONFIG_HOME/other"
test ! -e "$HOME/.sheldon"
test ! -e "$HOME/.script"
test ! -d "$XDG_DATA_HOME/nvim/lazy/lazy.nvim"
lock=$repo/config/.config/nvim/editor-lock.json
# Snapshot files in the sandbox: a sparse checkout may lack upstream objects.
export GIT_AUTHOR_NAME=Fixture GIT_COMMITTER_NAME=Fixture
export GIT_AUTHOR_EMAIL=test@example.org GIT_COMMITTER_EMAIL=test@example.org
for name in $(sed -n 's/^  "\([^"]*\)": .*/\1/p' "$lock"); do
    src=$store/$name
    url=$(git -C "$src" config --get remote.origin.url)
    mirror=$box/$name.git
    git init -q "$mirror"
    rsync -a --safe-links --exclude=.git "$src/" "$mirror/"
    git -C "$mirror" add -f .
    git -C "$mirror" commit -qm fixture
    head=$(git -C "$mirror" rev-parse HEAD)
    sed "/^  \"$name\":/s/\"commit\": \"[0-9a-f]*\"/\"commit\": \"$head\"/" "$lock" >"$box/lock"
    mv "$box/lock" "$lock"
    git config --global "url.file://$mirror.insteadOf" "$url"
done
cp "$lock" "$box/expected"
dotfile install nvim
dotfile install nvim
dotfile doctor nvim
test -L "$XDG_CONFIG_HOME/nvim/editor-lock.json"
plugins=$XDG_DATA_HOME/nvim/lazy
target=$plugins/snacks.nvim
git -C "$target" fetch -q "$box/lazy.nvim.git" HEAD
git -C "$target" checkout -q --detach FETCH_HEAD
reject doctor nvim
reject install nvim
test "$(git -C "$target" rev-parse HEAD)" = "$(git -C "$box/lazy.nvim.git" rev-parse HEAD)"
touch "$target/local-edit"
reject sync nvim
test -f "$target/local-edit"
rm "$target/local-edit"
dotfile sync nvim
dotfile doctor nvim
dotfile stow
test -L "$XDG_CONFIG_HOME/other/unrelated"
dotfile install nvim
test -L "$XDG_CONFIG_HOME/other/unrelated"
cmp "$lock" "$box/expected"
echo "Neovim bootstrap passed"
