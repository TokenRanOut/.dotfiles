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
ln -s "$(command -v cc || command -v gcc || command -v clang)" "$box/minimal/cc"
ln -s "$(command -v tar)" "$box/minimal/tar"
for tool in brew sudo apt-get; do
    printf '%s\n' '#!/bin/sh' 'echo "$*" >>"$HOME/packages"' 'case "$*" in *install*) exit 99;; esac' >"$box/minimal/$tool"
    chmod +x "$box/minimal/$tool"
done
(export PATH="$box/minimal"; reject install nvim)
grep -Eq 'install (.* )?neovim git ripgrep stow curl (tree-sitter-cli|gzip coreutils) (fd|fd-find)$' "$HOME/packages"
test ! -d "$XDG_CONFIG_HOME/nvim"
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
plugins=$XDG_DATA_HOME/nvim/lazy
# Match pinned commits rather than the installer's random staging directories.
real_git=$(command -v git)
persistent=$(git -C "$box/lazy.nvim.git" rev-parse HEAD)
transient=$(git -C "$box/snacks.nvim.git" rev-parse HEAD)
invalid=$(git -C "$box/aerial.nvim.git" rev-parse HEAD)
export real_git persistent transient invalid
mkdir "$HOME/fetches"
cat >"$box/bin/git" <<'EOF'
#!/bin/sh
case " $* " in
    *" fetch "*)
        for commit do :; done
        log=$HOME/fetches/$commit
        echo "$*" >>"$log"
        if [ ! -f "$HOME/recovered" ]; then
            case "$commit" in
                "$invalid")
                    echo "fatal: remote error: upload-pack: not our ref $commit" >&2
                    exit 128 ;;
                "$transient")
                    if [ -f "$HOME/interrupted" ]; then exec "$real_git" "$@"; fi
                    touch "$HOME/interrupted" ;;
                "$persistent") ;;
                *) exec "$real_git" "$@" ;;
            esac
            echo "error: RPC failed; curl 56 GnuTLS recv error (-9): Error decoding the received TLS packet." >&2
            exit 128
        fi ;;
esac
exec "$real_git" "$@"
EOF
chmod +x "$box/bin/git"
reject install nvim
if grep -F 'stack traceback' "$box/output"; then exit 1; fi
grep -Fq 'Failed: 2' "$box/output"
grep -Fq 'dotfile install nvim' "$box/output"
test -L "$XDG_CONFIG_HOME/nvim/init.lua" || { tail -30 "$box/output"; exit 1; }
test ! -L "$XDG_CONFIG_HOME/nvim"
test ! -e "$XDG_CONFIG_HOME/init.lua"
test ! -e "$XDG_CONFIG_HOME/other"
test ! -e "$HOME/.sheldon"
test ! -e "$HOME/.script"
test ! -e "$plugins/lazy.nvim"
test ! -e "$plugins/aerial.nvim"
test "$(git -C "$plugins/snacks.nvim" rev-parse HEAD)" = "$transient"
check_fetches() {
    fetch="fetch --depth=1 origin $1"
    {
        echo "$fetch"
        for retry in 1 2 3; do
            if [ "$retry" -le "$2" ]; then echo "-c http.version=HTTP/1.1 $fetch"; fi
        done
    } | diff -u - "$HOME/fetches/$1"
}
check_fetches "$persistent" 3
check_fetches "$transient" 1
check_fetches "$invalid" 0
touch "$HOME/recovered"
rm "$HOME"/fetches/*
dotfile install nvim
check_fetches "$persistent" 0
check_fetches "$invalid" 0
rm "$HOME/fetches/$persistent" "$HOME/fetches/$invalid"
dotfile install nvim
rmdir "$HOME/fetches"
dotfile doctor nvim >"$box/output" 2>&1 || { cat "$box/output"; exit 1; }
grep -Fq '[OK] Neovim startup and IntelliJ setup' "$box/output"
# A lazy config error can arrive after setup has registered all its autocmds.
idea=$plugins/intellij-server.nvim/lua/intellij-server/init.lua
mv "$idea" "$box/intellij.lua"
cat >"$idea" <<'EOF'
local plugin = dofile(vim.env.TMPDIR .. "/intellij.lua")
local setup = plugin.setup
plugin.setup = function(opts)
  setup(opts)
  assert(vim.env.XDG_STATE_HOME ~= vim.env.TMPDIR .. "/state")
  assert(vim.env.XDG_CACHE_HOME ~= vim.env.TMPDIR .. "/cache")
  assert(require("lazy.core.config").options.install.missing == false)
  if vim.env.TEST_CLEAR_INTELLIJ_HOOK then
    vim.api.nvim_clear_autocmds({ group = "IntellijServerAttach" })
  else
    error("fixture: IntelliJ setup failed")
  end
end
return plugin
EOF
reject doctor nvim
grep -Fq 'fixture: IntelliJ setup failed' "$box/output" || { cat "$box/output"; exit 1; }
TEST_CLEAR_INTELLIJ_HOOK=1 reject doctor nvim
grep -Fq 'Missing IntelliJ LspAttach autocmd' "$box/output"
mv "$box/intellij.lua" "$idea"
cmp "$lock" "$box/expected"
printf '#!/bin/sh\necho "tree-sitter 0.25.9"\n' >"$box/bin/tree-sitter"
chmod +x "$box/bin/tree-sitter"
reject doctor nvim
grep -Fq 'Tree-sitter CLI >= 0.26.1' "$box/output"
rm "$box/bin/tree-sitter"
test -L "$XDG_CONFIG_HOME/nvim/editor-lock.json"
target=$plugins/snacks.nvim
# Simulate an older checkout whose object store lacks the pinned commit.
mv "$target" "$box/original"
cp -R "$plugins/lazy.nvim" "$target"
git -C "$target" remote set-url origin "$box/snacks.nvim.git"
reject doctor nvim
reject install nvim
test "$(git -C "$target" rev-parse HEAD)" = "$(git -C "$box/lazy.nvim.git" rev-parse HEAD)"
touch "$target/local-edit"
reject sync nvim
test -f "$target/local-edit"
rm "$target/local-edit"
mkdir "$HOME/fetches"
rm "$HOME/recovered" "$HOME/interrupted"
dotfile sync nvim
check_fetches "$transient" 1
rm "$box/bin/git"
dotfile doctor nvim
dotfile stow
test -L "$XDG_CONFIG_HOME/other/unrelated"
dotfile install nvim
test -L "$XDG_CONFIG_HOME/other/unrelated"
cmp "$lock" "$box/expected"
echo "Neovim bootstrap passed"
