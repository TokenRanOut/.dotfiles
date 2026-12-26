#!/bin/bash

set -e
export PATH="$HOME/.local/bin:$PATH"

# Some distributions still ship a CLI older than nvim-treesitter requires.
install_linux_tree_sitter() (
    set -eu
    local current arch digest box
    current=$(tree-sitter --version 2>/dev/null || true)
    if [[ $current =~ ^tree-sitter\ ([0-9]+)\.([0-9]+)\.([0-9]+) ]] &&
        (( BASH_REMATCH[1] > 0 || BASH_REMATCH[2] > 26 || (BASH_REMATCH[2] == 26 && BASH_REMATCH[3] >= 1) )); then
        return 0
    fi
    case "$(uname -m)" in
        x86_64) arch=x64; digest=7e2749220beb2aa6cfdde777b71539bd6dfbbcaf6ad5ecf5c2fe19eeeabb2c6e ;;
        aarch64|arm64) arch=arm64; digest=e6f441fac912f570d5acb20102207d72ed7dd45ce4f14db6396e1a72efbbb1e5 ;;
        *) echo "Install Tree-sitter CLI >= 0.26.1 for $(uname -m) first." >&2; exit 1 ;;
    esac
    local target="$HOME/.local/bin/tree-sitter"
    if [[ -e $target || -L $target ]]; then
        echo "Upgrade $target to Tree-sitter CLI >= 0.26.1 first." >&2
        exit 1
    fi
    mkdir -p "$HOME/.local/bin"
    box=$(mktemp -d)
    trap 'rm -rf "$box"' EXIT
    curl -fsSL --proto '=https' --retry 2 --connect-timeout 15 --max-time 120 \
        "https://github.com/tree-sitter/tree-sitter/releases/download/v0.27.3/tree-sitter-linux-$arch.gz" \
        -o "$box/cli.gz"
    echo "$digest  $box/cli.gz" | sha256sum -c -
    gzip -dc "$box/cli.gz" >"$box/tree-sitter"
    chmod +x "$box/tree-sitter"
    "$box/tree-sitter" --version
    mv -n "$box/tree-sitter" "$target"
)

if ! command -v nvim >/dev/null; then
    echo "Neovim 0.12+ is required. Run dotfile install nvim." >&2
    exit 1
fi
version=$(nvim --version) || exit 1
if [[ ! $version =~ ^NVIM\ v([0-9]+)\.([0-9]+) ]] ||
    (( BASH_REMATCH[1] == 0 && BASH_REMATCH[2] < 12 )); then
    echo "Neovim 0.12+ is required. Found ${version%%$'\n'*}. Upgrade and retry." >&2
    exit 1
fi

if [[ $1 == install && $OSTYPE == linux-gnu* ]]; then
    install_linux_tree_sitter
fi
# A caller's Git worktree/index must never redirect plugin operations.
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_COMMON_DIR GIT_OBJECT_DIRECTORY
export GIT_TERMINAL_PROMPT=0
bootstrap=(nvim --headless -u NONE -i NONE -n -l "$HOME/.dotfiles/setup/.setup/installer/nvim.lua" "$1")
if [[ $1 != doctor ]]; then exec "${bootstrap[@]}"; fi

box=$(mktemp -d "${TMPDIR:-/tmp}/nvim-doctor.XXXXXX")
trap 'rm -rf "$box"' EXIT
export XDG_STATE_HOME="$box/state" XDG_CACHE_HOME="$box/cache"
unset NVIM NVIM_LISTEN_ADDRESS NVIM_LOG_FILE VIMINIT EXINIT
cd "$box"
"${bootstrap[@]}"

# Only start the editor after the links and pinned checkouts have passed.
cat >doctor.lua <<'LUA'
vim.g.editor_doctor = true
vim.g.editor_auto_input_source = false
local errors, notify = {}, vim.notify
vim.notify = function(message, level, ...)
  if level == vim.log.levels.ERROR then
    errors[#errors + 1] = tostring(message)
    return
  end
  return notify(message, level, ...)
end

local function check()
  local backends = require("editor.language.backends")
  for _, lang in ipairs({ "java", "kotlin" }) do
    local names = vim.tbl_map(function(item) return item.name end, backends.candidates(lang))
    assert(vim.tbl_contains(names, "intellij-server"), "Missing IntelliJ candidate: " .. lang)
  end
  require("lazy").load({ plugins = { "intellij-server.nvim" } })
  for _, lang in ipairs({ "java", "kotlin" }) do
    local ft = vim.api.nvim_get_autocmds({ group = "IntellijServer", event = "FileType", pattern = lang })
    assert(#ft > 0, "Missing IntelliJ FileType autocmd: " .. lang)
  end
  local hooks = vim.api.nvim_get_autocmds({ group = "IntellijServerAttach", event = "LspAttach" })
  assert(#hooks > 0, "Missing IntelliJ LspAttach autocmd")
end

vim.api.nvim_create_autocmd("VimEnter", { once = true, callback = vim.schedule_wrap(function()
  local ok, err = pcall(check)
  if not ok then errors[#errors + 1] = tostring(err) end
  -- lazy.nvim schedules configuration errors after load() returns.
  vim.schedule(function()
    if vim.v.errmsg ~= "" then errors[#errors + 1] = vim.v.errmsg end
    if #errors > 0 then
      io.stderr:write("[ERROR] Neovim startup: ", table.concat(errors, "\n"), "\n")
      vim.cmd("cquit 1")
    end
    io.stdout:write("[OK] Neovim startup and IntelliJ setup\n")
    vim.cmd("qa!")
  end)
end) })
LUA
nvim --headless -i NONE -n --cmd 'luafile doctor.lua' </dev/null
echo "Neovim doctor complete."
