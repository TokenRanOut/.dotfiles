local M = {}
local api = vim.api
local text = require("editor.i18n").text
local group_labels = { Changes = "变更", ["Staged Changes"] = "已暂存", ["Merge Changes"] = "合并冲突" }
local panel_labels = {
  ["codediff-explorer"] = { "Git changes", "Git 变更" },
  ["codediff-history"] = { "Git history", "Git 提交历史" },
}

local function layout()
  return vim.o.columns < 130 and "inline" or "side-by-side"
end

local function group_row(ctx)
  local label = text(ctx.label, group_labels[ctx.label] or ctx.label)
  return require("codediff.ui.explorer.formatters").group(vim.tbl_extend("force", ctx, { label = label }))
end

function M.options()
  return {
    diff = {
      layout = layout(), gutter_signs = { insert_text = "+", delete_text = "−" },
      cycle_next_hunk = false, cycle_next_file = false, cycle_hunks_across_files = false,
    },
    explorer = {
      position = "left", width = 30, view_mode = "tree", hidden = true, initial_focus = "modified", focus_on_select = true,
      icons = { folder_closed = "▸", folder_open = "▾" }, formatters = { group = group_row },
    },
    history = { position = "left", width = 30, view_mode = "tree", initial_focus = "history" },
    keymaps = {
      view = {
        discard_hunk = false, diff_get = false, diff_put = false,
        focus_explorer = "<leader>gg", toggle_explorer = "<leader>we",
        prev_hunk = "[c", next_hunk = "]c", prev_file = "[f", next_file = "]f", quit = "q",
        stage_hunk = "<leader>gs", unstage_hunk = "<leader>gu", toggle_stage = "<leader>gS",
      },
    },
  }
end

local function current_file()
  local path = api.nvim_buf_get_name(0)
  if vim.bo.buftype == "" and path ~= "" and not path:match("^%a[%w+.-]*://") and vim.fn.isdirectory(path) == 0 then
    return path
  end
end

local file_anchor

local function open(args, anchor)
  file_anchor = anchor
  if vim.fn.exists(":CodeDiff") ~= 2 then
    vim.notify(text("CodeDiff is not installed.", "尚未安装 CodeDiff。"), vim.log.levels.WARN)
    return
  end
  vim.cmd.CodeDiff({ args = vim.list_extend({ "--" .. layout() }, args) })
end

local function repository(args)
  local path = current_file()
  local dir = path and vim.fs.dirname(path) or require("editor").root()
  open(vim.list_extend({ "--repo", dir }, args))
end

function M.changes()
  repository({})
end

function M.staged()
  repository({ "--staged" })
end

function M.history()
  repository({ "history" })
end

function M.file()
  if panel_labels[vim.bo.filetype] then
    vim.cmd.normal({ args = { "\r" } })
    return
  end
  local path = current_file()
  if not path then
    vim.notify(text("Open a Git file to review its changes.", "请打开要审阅的 Git 文件。"))
    return
  end
  local parent = vim.fs.dirname(path)
  local dir = vim.uv.fs_realpath(parent) or parent
  local root = vim.fs.root(dir, ".git")
  if not root then
    vim.notify(text("This file is outside a Git worktree.", "当前文件不在 Git 工作树中。"))
    return
  end
  local rel = vim.fs.relpath(root, vim.fs.joinpath(dir, vim.fs.basename(path)))
  if vim.bo.modified then
    vim.notify(text("The tree lists saved changes; the working pane shows your editing buffer.",
      "变更树按磁盘和暂存区列出文件；工作窗格显示当前编辑缓冲区。"))
  end
  local spec = ":(literal)" .. rel
  local args = { "--repo", root }
  -- Include staged edits in the file review while keeping the working buffer on the right.
  if vim.system({ "git", "-C", root, "rev-parse", "--verify", "--quiet", "HEAD" }):wait().code == 0 then
    args[#args + 1] = "HEAD"
  end
  open(vim.list_extend(args, { "--", spec }), {
    root = root, rel = rel, spec = spec, cursor = api.nvim_win_get_cursor(0),
    win = api.nvim_get_current_win(), buf = api.nvim_get_current_buf(),
  })
end

-- CodeDiff uses half-open ranges. A deletion at EOF lands on the last real line.
local function start_row(range, lines)
  return math.min(range.start_line, lines)
end

local function contains(range, lines, row)
  local first = start_row(range, lines)
  return row == first or (row > first and row < range.end_line)
end

function M.status()
  local lifecycle = package.loaded["codediff.ui.lifecycle"]
  local s = lifecycle and lifecycle.get_session(api.nvim_get_current_tabpage())
  local win = api.nvim_get_current_win()
  if not s or (win ~= s.modified_win and win ~= s.original_win) then return nil end
  local lines = api.nvim_buf_line_count(0)
  local index, total, added, removed = 0, 0, 0, 0
  if s.single_side then
    -- Whole-file views have an empty changes list, even for nonempty files.
    if lines == 1 and api.nvim_buf_get_lines(0, 0, 1, false)[1] == "" then lines = 0 end
    index, total = 1, 1
    if s.single_side == "modified" then added = lines else removed = lines end
  else
    local changes = s.stored_diff_result and s.stored_diff_result.changes
    if not changes then return text("Comparing…", "正在比较…") end
    total = #changes
    local row = api.nvim_win_get_cursor(win)[1]
    local side = s.layout ~= "inline" and win == s.original_win and "original" or "modified"
    local upcoming
    for i, change in ipairs(changes) do
      if contains(change[side], lines, row) then index = i end
      if not upcoming and change[side].start_line > row then upcoming = start_row(change[side], lines) end
      added = added + change.modified.end_line - change.modified.start_line
      removed = removed + change.original.end_line - change.original.start_line
    end
    if index == 0 then
      local count = text(total == 1 and "%d hunk" or "%d hunks", "%d 处改动"):format(total)
      if upcoming then count = count .. text(" · next L%d", " · 下一处 L%d"):format(upcoming) end
      return count .. (" · +%d −%d"):format(added, removed)
    end
  end
  return text("Hunk %d/%d · +%d −%d", "第 %d/%d 处 · +%d −%d"):format(index, total, added, removed)
end

local function file_selected(event)
  local anchor, tab = file_anchor, event.data.tabpage
  local lifecycle = require("codediff.ui.lifecycle")
  local session = lifecycle.get_session(tab)
  if not session or not session.panel or session.panel.name ~= "explorer" then return end
  -- CodeDiff 4.0.8 passes a hidden explorer's nil winid to nvim_win_is_valid
  -- on [f/]f. Showing the explorer replaces this invalid handle with its window.
  local explorer = lifecycle.get_panel_view(tab)
  if explorer and explorer.is_hidden and not explorer.winid then explorer.winid = -1 end
  if not anchor or event.data.path ~= anchor.rel then return end
  if session.git_root ~= anchor.root
    or not vim.deep_equal(session.panel.data.pathspec, { anchor.spec }) then return end
  file_anchor = nil
  vim.t[tab].editor_review_origin = { win = anchor.win, buf = anchor.buf }
  local selection = session.panel.data.current_selection
  -- FileSelect precedes rendering; CodeDiff's refresh callback runs after its initial hunk jump.
  require("codediff.ui.refresh").request(tab, { type = "refresh" }, function()
    local win = session.modified_win or session.original_win
    if api.nvim_get_current_tabpage() ~= tab or session.panel.data.current_selection ~= selection
      or not win or not api.nvim_win_is_valid(win) then return end
    local buf = api.nvim_win_get_buf(win)
    local lines = api.nvim_buf_line_count(buf)
    local row, col = math.min(anchor.cursor[1], lines), anchor.cursor[2]
    local changes = session.stored_diff_result and session.stored_diff_result.changes
    if not session.single_side and changes and changes[1] then
      local on_change = false
      for _, change in ipairs(changes) do
        if contains(change.modified, lines, row) then
          on_change = true
          break
        end
      end
      if not on_change then row, col = start_row(changes[1].modified, lines), 0 end
    end
    local line = api.nvim_buf_get_lines(buf, row - 1, row, false)[1]
    api.nvim_win_set_cursor(win, { row, math.min(col, #line) })
  end)
end

function M.file_history()
  local path = current_file()
  if not path then
    vim.notify(text("Open a Git file to see its history.", "请打开要查看提交历史的 Git 文件。"))
    return
  end
  -- CodeDiff 4.0.8 expands history paths twice; protect literal glob characters in filenames.
  if path:find("[\\*?%[`${]") then
    open({ "history", "HEAD", vim.fn.fnameescape(vim.fn.fnameescape(path)) })
    return
  end
  open({ "history", "%" })
end

local function panel_title(win)
  local labels = panel_labels[vim.bo[api.nvim_win_get_buf(win)].filetype]
  if labels then
    vim.wo[win].winbar = " " .. text(labels[1], labels[2])
  end
end

local function highlights()
  for group, link in pairs({
    CodeDiffExplorerSelected = "Visual", CodeDiffStatusAdded = "Added",
    CodeDiffStatusModified = "Changed", CodeDiffStatusDeleted = "Removed",
  }) do
    api.nvim_set_hl(0, group, { link = link })
  end
end

function M.setup()
  local group = api.nvim_create_augroup("EditorGitReview", { clear = true })
  require("editor.git.diff_navigation").setup(group)
  api.nvim_create_autocmd("User", { group = group, pattern = "CodeDiffFileSelect", callback = file_selected })
  -- :tabclose can land on the tab to the right rather than the source window.
  api.nvim_create_autocmd("TabLeave", { group = group, callback = function()
    local tab, origin = api.nvim_get_current_tabpage(), vim.t.editor_review_origin
    if not origin then return end
    vim.schedule(function()
      if not api.nvim_tabpage_is_valid(tab) and api.nvim_win_is_valid(origin.win)
        and api.nvim_win_get_buf(origin.win) == origin.buf then
        api.nvim_set_current_win(origin.win)
      end
    end)
  end })
  api.nvim_create_autocmd("BufWinEnter", { group = group, callback = function() panel_title(api.nvim_get_current_win()) end })
  api.nvim_create_autocmd("User", {
    group = group, pattern = { "CodeDiffOpen", "EditorLanguageChanged" },
    callback = function() for _, win in ipairs(api.nvim_list_wins()) do panel_title(win) end end,
  })
  api.nvim_create_autocmd("ColorScheme", { group = group, callback = highlights })
  highlights()
end

return M
