local M = {}
local text = require("editor.i18n").text
local analysis = require("editor.analysis")
local context = require("editor.project.context")

local function select_row(rows, prompt, done)
  vim.ui.select(rows, {
    prompt = prompt, format_item = function(row) return row.label end,
  }, function(row) if row then done(row) end end)
end

local function apply(lang, name, scope, root)
  analysis.select_backend({ language = lang, name = name, scope = scope, worktree = root }, function(ok, reason)
    local message = ok and text("Language server updated", "语言服务已更新")
      or text("Language server switch failed", "切换语言服务失败")
    if scope == "enable" then
      message = name .. ": " .. (ok and text("Enabled", "已启用") or text("Enable failed", "启用失败"))
    end
    vim.notify(reason and (message .. ": " .. reason) or message, ok and vim.log.levels.INFO or vim.log.levels.WARN)
  end)
end

local function choose_scope(lang, name, root)
  if not root then return apply(lang, name, "global", root) end
  select_row({
    { name = "global", label = text("Global default", "全局默认") },
    { name = "worktree", label = text("This worktree", "当前工作树") .. ": " .. root },
  }, text("Save preference for", "保存偏好的范围"), function(row) apply(lang, name, row.name, root) end)
end

local function choose_backend(lang, root, buf)
  local decision = analysis.selection(buf, lang)
  local current, source = decision.preferred, decision.source
  local sources = {
    global = text("global", "全局"), worktree = text("worktree", "工作树"), auto = text("automatic", "自动"),
  }
  local automatic = text("Automatic", "自动选择")
  local candidates = decision.candidates
  local single = #candidates == 1
  local rows = { { name = "auto", label = automatic } }
  local current_label = current == "auto" and automatic or current
  local install_java
  for _, candidate in ipairs(candidates) do
    local label = candidate.label
    if current == candidate.name then current_label = label end
    if candidate.running then
      if current == "auto" then current_label = automatic .. " · " .. candidate.label end
      label = label .. text(" · running", " · 运行中")
    end
    if candidate.name == "jdtls" and not candidate.available then install_java = true end
    if not candidate.available then label = label .. " · " .. (candidate.reason or text("Unavailable", "尚未就绪")) end
    local known = candidate.status
    if known then label = label .. " · " .. known end
    rows[#rows + 1] = { name = candidate.name, label = label, disabled = not candidate.available }
  end
  if single then table.remove(rows, 1) end
  if root and not single then rows[#rows + 1] = { name = "inherit", label = text("Follow global default", "此工作树跟随全局默认") } end
  if install_java then rows[#rows + 1] = { cmd = "MasonInstall jdtls", label = text("Install JDT LS", "安装 JDT LS") } end
  rows[#rows + 1] = { cmd = "Mason", label = text("Install servers with Mason", "使用 Mason 安装语言服务") }
  if lang == "java" or lang == "kotlin" then
    rows[#rows + 1] = { cmd = "IntellijServerLicense status", label = text("IntelliJ license status", "查看 IntelliJ 授权状态") }
    rows[#rows + 1] = { cmd = "IntellijServerLicense login", label = text("Sign in to JetBrains Account", "登录 JetBrains 账户") }
  end
  local prompt = ("%s · %s: %s (%s)"):format(lang, text("Current", "当前"), current_label, sources[source])
  select_row(rows, prompt, function(row)
    if row.cmd then return vim.cmd(row.cmd) end
    if single then return apply(lang, row.name, "enable", root) end
    if row.disabled then return vim.notify(row.label, vim.log.levels.WARN) end
    if row.name == "inherit" then return apply(lang, row.name, "worktree", root) end
    choose_scope(lang, row.name, root)
  end)
end

function M.open()
  local buf = vim.api.nvim_get_current_buf()
  local ft, root = vim.bo[buf].filetype, context.worktree(buf)
  local basename = vim.fs.basename(vim.api.nvim_buf_get_name(buf)):lower()
  if ft ~= "" and basename ~= "readme" and not vim.startswith(basename, "readme.") and #analysis.selection(buf).candidates > 0 then
    return choose_backend(ft, root, buf)
  end

  local rows = {}
  for _, lang in ipairs(analysis.languages(buf)) do
    rows[#rows + 1] = { name = lang, label = lang }
  end
  if #rows == 1 then return choose_backend(rows[1].name, root, buf) end
  select_row(rows, text("Choose project language", "选择项目语言"), function(row) choose_backend(row.name, root, buf) end)
end

return M
