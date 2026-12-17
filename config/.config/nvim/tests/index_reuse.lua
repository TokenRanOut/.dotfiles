-- Run with: nvim -u NONE -i NONE -n -l tests/index_reuse.lua
local script = assert(vim.uv.fs_realpath(debug.getinfo(1, "S").source:sub(2)))
vim.opt.runtimepath:prepend(vim.fs.dirname(vim.fs.dirname(script)))
local source = require("editor.language.index_reuse").source

local box = vim.fn.tempname()
assert(vim.fn.mkdir(box, "p") == 1)
box = assert(vim.uv.fs_realpath(box))
local main, linked = box .. "/main tree", box .. "/linked tree"
local nested = "/services/backend"

local function git(...)
  local cmd = { "git", "-C", main, ... }
  local result = vim.system(cmd, {
    text = true,
    env = { GIT_CONFIG_GLOBAL = "/dev/null", GIT_CONFIG_NOSYSTEM = "1" },
  }):wait()
  assert(result.code == 0, result.stderr)
end

local function expect(label, root, expected)
  local actual = source(root)
  assert(actual == expected, ("%s: expected %s, got %s"):format(label, vim.inspect(expected), vim.inspect(actual)))
end

local ok, err = xpcall(function()
  assert(vim.fn.mkdir(main .. nested, "p") == 1)
  assert(vim.fn.writefile({ "<project/>" }, main .. "/pom.xml") == 0)
  assert(vim.fn.writefile({ "<project/>" }, main .. nested .. "/pom.xml") == 0)
  git("init", "--quiet")
  git("add", "pom.xml", "services")
  git("-c", "user.name=Fixture", "-c", "user.email=fixture@example.invalid", "commit", "-qm", "fixture")
  git("worktree", "add", "--quiet", "--detach", linked, "HEAD")

  vim.g.editor_lsp_index_reuse = nil
  expect("default mode, linked worktree", linked, main)
  expect("main worktree", main, nil)
  vim.g.editor_lsp_index_reuse = "auto"
  expect("nested build root", linked .. nested, main .. nested)
  local only_linked = linked .. "/new-module"
  assert(vim.fn.mkdir(only_linked) == 1)
  assert(vim.fn.writefile({ "<project/>" }, only_linked .. "/pom.xml") == 0)
  expect("missing source build root", only_linked, nil)
  vim.g.editor_lsp_index_reuse = "off"
  expect("reuse disabled", linked .. nested, nil)
end, debug.traceback)

assert(vim.fn.delete(box, "rf") == 0)
assert(ok, err)
print("index_reuse: 5 cases passed")
