local M = {}
local api = vim.api
local kinds = { "add", "change", "delete", "topdelete", "changedelete", "untracked" }
local deletion_ns = api.nvim_create_namespace("EditorGitDeletionLines")
local boundaries = {}

local function draw_deletions(buf)
  api.nvim_buf_clear_namespace(buf, deletion_ns, 0, -1)
  local rule = { { { string.rep("─", vim.o.columns), "EditorGitDeletionRule" } } }
  for boundary in pairs(boundaries[buf] or {}) do
    api.nvim_buf_set_extmark(buf, deletion_ns, math.max(0, boundary - 1), 0, {
      virt_lines = rule, virt_lines_above = boundary == 0, strict = false,
    })
  end
end

local function update_deletions(buf, cache)
  local rows = {}
  for _, hunks in ipairs({ cache.hunks or {}, cache.hunks_staged or {} }) do
    for _, h in ipairs(hunks) do
      if h.removed.count > h.added.count then
        local boundary = h.added.start + math.max(0, h.added.count - 1)
        rows[boundary] = true
      end
    end
  end
  boundaries[buf] = next(rows) and rows or nil
  draw_deletions(buf)
end

local function signs(letter)
  local result = {}
  for _, kind in ipairs(kinds) do result[kind] = { text = letter } end
  return result
end

local function highlights()
  local light = vim.o.background == "light"
  api.nvim_set_hl(0, "EditorGitDeletionRule", { fg = light and "#ae2230" or "#ff6573" })
  for prefix, palette in pairs({
    GitSigns = { bg = light and "#ffdda0" or "#554019", fg = light and "#784600" or "#ffce68" },
    GitSignsStaged = { bg = light and "#b3e6da" or "#164b44", fg = light and "#005e52" or "#77efd5" },
  }) do
    for _, kind in ipairs(kinds) do
      local group = prefix .. kind:gsub("^%l", string.upper)
      api.nvim_set_hl(0, group, { fg = palette.fg, bold = true })
      local pure_delete = kind == "delete" or kind == "topdelete"
      api.nvim_set_hl(0, group .. "Ln", pure_delete and { link = "NONE" } or { bg = palette.bg })
    end
  end
end

function M.setup()
  require("gitsigns").setup({
    attach_to_untracked = true, linehl = true, signs = signs("U"), signs_staged = signs("S"),
  })
  highlights()
  local group = api.nvim_create_augroup("EditorGitMarkers", { clear = true })
  api.nvim_create_autocmd("ColorScheme", { group = group, callback = highlights })
  api.nvim_create_autocmd("VimResized", { group = group, callback = function()
    for buf in pairs(boundaries) do draw_deletions(buf) end
  end })
  local manager = require("gitsigns.manager")
  manager.on_detach(function(buf)
    boundaries[buf] = nil
    if api.nvim_buf_is_valid(buf) then
      vim.b[buf].editor_git_hunks, vim.b[buf].editor_git_staged = nil, nil
    end
    if api.nvim_buf_is_loaded(buf) then api.nvim_buf_clear_namespace(buf, deletion_ns, 0, -1) end
  end)
  manager.on_update(function(ctx)
    local cache = ctx.bcache
    update_deletions(ctx.bufnr, cache)
    vim.b[ctx.bufnr].editor_git_hunks = #(cache.hunks or {}) + #(cache.hunks_staged or {})
    -- Compare index to HEAD even when later edits cover the same staged lines.
    vim.b[ctx.bufnr].editor_git_staged = cache.compare_text_head ~= nil
      and not vim.deep_equal(cache.compare_text, cache.compare_text_head)
  end)
end

function M.status()
  local stat = vim.b.gitsigns_status_dict
  if not stat or vim.bo.buftype ~= "" then return "" end
  local pending = (stat.added or 0) + (stat.changed or 0) + (stat.removed or 0) > 0
  local text = require("editor.i18n").text
  local count = vim.b.editor_git_hunks or 0
  local suffix = count > 0 and text(count == 1 and " · %d hunk" or " · %d hunks", " · %d 处"):format(count) or ""
  if vim.b.editor_git_staged then
    if pending then return text("Unstaged + staged", "待暂存 · 已暂存待提交") .. suffix end
    return text("Staged · to commit", "已暂存 · 待提交") .. suffix
  end
  return pending and text("Unstaged", "待暂存") .. suffix or ""
end

return M
