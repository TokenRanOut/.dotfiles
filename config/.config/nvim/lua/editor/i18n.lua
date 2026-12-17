local M = {}
local language = "en"
local directory = vim.fs.joinpath(vim.fn.stdpath("state"), "editor")
local preference = vim.fs.joinpath(directory, "language")
local choices = {
  { id = "en", label = "English" },
  { id = "zh-CN", label = "简体中文" },
}

local function normalize(name)
  if type(name) ~= "string" then return nil end
  name = vim.trim(name):lower()
  if name == "en" then return "en" end
  if name == "zh" or name == "zh-cn" then return "zh-CN" end
end

function M.get()
  return language
end

function M.text(en, zh)
  return language == "zh-CN" and zh or en
end

local function apply(id)
  language = id
  local locales = id == "en" and { "C" } or { "zh_CN.UTF-8", "zh_CN.utf8", "Chinese_China.utf8" }
  for _, locale in ipairs(locales) do
    if pcall(vim.cmd.language, { args = { "messages", locale } }) then break end
  end
end

function M.set(name)
  local id = normalize(name)
  if not id then
    vim.notify(M.text("Choose en or zh-CN.", "请选择 en 或 zh-CN。"), vim.log.levels.WARN)
    return false
  end

  local temp = preference .. "." .. vim.fn.getpid()
  local ok, err = pcall(function()
    vim.fn.mkdir(directory, "p")
    assert(vim.fn.writefile({ id }, temp) == 0)
    assert(vim.uv.fs_rename(temp, preference))
  end)
  if not ok then
    vim.uv.fs_unlink(temp)
    vim.notify(M.text("Could not save the interface language: ", "无法保存界面语言：") .. tostring(err), vim.log.levels.ERROR)
    return false
  end

  apply(id)
  vim.api.nvim_exec_autocmds("User", { pattern = "EditorLanguageChanged", modeline = false, data = { language = id } })
  vim.cmd.redrawstatus()
  return true
end

function M.choose()
  vim.ui.select(choices, {
    prompt = "Interface Language / 界面语言", kind = "editor_language",
    format_item = function(item) return item.label .. (item.id == language and "  ✓" or "") end,
  }, function(item)
    if item then M.set(item.id) end
  end)
end

function M.setup()
  local saved = vim.fn.filereadable(preference) == 1 and vim.fn.readfile(preference, "", 1)[1]
  apply(normalize(saved) or "en")
  require("editor.actions").register({
    id = "interface.language", en = "Interface Language / 界面语言", zh = "Interface Language / 界面语言",
    keys = "<leader>ul",
    command = { name = "EditorLanguage", nargs = "?", complete = function(prefix)
      return vim.tbl_filter(function(id) return vim.startswith(id, prefix) end, { "en", "zh-CN" })
    end },
    run = function(ctx)
      local args = ctx.ex and ctx.ex.args or ""
      if args == "" then M.choose() else M.set(args) end
    end,
  })
end

return M
