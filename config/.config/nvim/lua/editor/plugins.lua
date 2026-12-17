local M = {}
local path = vim.fs.joinpath(vim.fn.stdpath("data"), "lazy", "lazy.nvim")
local lockfile = vim.fs.joinpath(vim.fn.stdpath("config"), "editor-lock.json")
local text = require("editor.i18n").text
local loaded = false

function M.available()
  return vim.uv.fs_stat(path .. "/lua/lazy/init.lua") ~= nil
end

function M.load(features)
  if loaded then return true end
  if not M.available() then return false end
  vim.opt.runtimepath:prepend(path)
  local specs = {}
  for _, feature in ipairs(features) do vim.list_extend(specs, feature.plugins) end
  require("lazy").setup({
    spec = specs, local_spec = false, concurrency = 5, git = { timeout = 900 },
    lockfile = lockfile,
    checker = { enabled = false }, change_detection = { enabled = false }, rocks = { enabled = false },
    install = { missing = true, colorscheme = { "graphite" } }, ui = { border = "rounded" },
    performance = { rtp = { reset = false } },
  })
  loaded = true
  return true
end

function M.install(features, wait)
  if not M.available() then
    if vim.fn.executable("git") ~= 1 then
      vim.notify(text("Git is required to install editor plugins.", "安装编辑器插件需要 Git。"), vim.log.levels.ERROR)
      return
    end
    local lock = vim.json.decode(table.concat(vim.fn.readfile(lockfile), "\n"))
    local commit = assert(lock["lazy.nvim"].commit)
    vim.fn.mkdir(vim.fs.dirname(path), "p")
    local result = vim.system({ "git", "clone", "--filter=blob:none", "--no-checkout",
      "https://github.com/folke/lazy.nvim.git", path }, { text = true }):wait()
    if result.code ~= 0 then vim.notify(result.stderr, vim.log.levels.ERROR); return end
    local checkout = vim.system({ "git", "-C", path, "checkout", "--detach", commit }, { text = true }):wait()
    if checkout.code ~= 0 then
      vim.fn.delete(path, "rf")
      vim.notify(checkout.stderr, vim.log.levels.ERROR)
      return
    end
  end
  M.load(features)
  require("lazy").install({ wait = wait, show = not wait, lockfile = true })
end

return M
