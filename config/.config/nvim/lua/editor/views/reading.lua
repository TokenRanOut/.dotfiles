local M = {}
local api = vim.api
M.kinds = { explorer = true, outline = true, diagnostics = true, quickfix = true, review = true }
M.tools = { diagnostics = true, quickfix = true }
local review_ids = setmetatable({}, { __mode = "k" })
local next_review_id = 0

local function explorer(root)
  if not _G.Snacks then return end
  for _, files in ipairs(Snacks.picker.get({ source = "explorer" })) do
    if not root or files.opts.cwd == root then return files end
  end
end

local function review()
  local lifecycle = package.loaded["codediff.ui.lifecycle"]
  return lifecycle and lifecycle.get_session(api.nvim_get_current_tabpage())
end

local function review_id(session)
  if not session then return end
  if not review_ids[session] then
    next_review_id = next_review_id + 1
    review_ids[session] = next_review_id
  end
  return review_ids[session]
end

function M.normalize(ref)
  if ref.kind == "explorer" then
    local files = explorer()
    ref.root = ref.root or files and files.opts.cwd or require("editor").root()
  elseif ref.kind == "diagnostics" then ref.mode = ref.mode or "diagnostics"
  elseif ref.kind == "quickfix" then ref.id = ref.id or vim.fn.getqflist({ id = 0 }).id
  elseif ref.kind == "review" then
    ref.session_id = ref.session_id or review_id(review())
    ref.tab = ref.tab or api.nvim_get_current_tabpage()
  end
  return ref
end

function M.key(ref)
  return ref.kind .. ":" .. tostring(ref.root or ref.mode or ref.id or ref.session_id or "")
end

function M.current(win)
  local buf = api.nvim_win_get_buf(win)
  local ft = vim.bo[buf].filetype
  if ft == "aerial" then return { kind = "outline" } end
  if ft == "qf" and vim.fn.getwininfo(win)[1].loclist == 0 then
    return { kind = "quickfix", id = vim.fn.getqflist({ id = 0 }).id }
  end
  if ft == "trouble" then
    local value = vim.w[win].trouble
    if value then return { kind = "diagnostics", mode = value.mode } end
  end
  if ft == "codediff-explorer" or ft == "codediff-history" then
    local session = review()
    if session then return { kind = "review", session_id = review_id(session), tab = api.nvim_get_current_tabpage() } end
  end
  if ft == "snacks_picker_list" and _G.Snacks then
    for _, files in ipairs(Snacks.picker.get({ source = "explorer" })) do
      if files.list.win.win == win then return { kind = "explorer", root = files.opts.cwd } end
    end
  end
end

function M.find(ref)
  if ref.kind == "explorer" then
    local files = explorer(ref.root)
    return files and files.list.win.win
  end
  if ref.kind == "review" and (ref.tab ~= api.nvim_get_current_tabpage() or review_id(review()) ~= ref.session_id) then return end
  if ref.kind == "quickfix" and vim.fn.getqflist({ id = 0 }).id ~= ref.id then return end
  local filetypes = { outline = "aerial", diagnostics = "trouble", quickfix = "qf" }
  for _, win in ipairs(api.nvim_tabpage_list_wins(0)) do
    local ft = vim.bo[api.nvim_win_get_buf(win)].filetype
    local matches = filetypes[ref.kind] == ft
      or ref.kind == "review" and (ft == "codediff-explorer" or ft == "codediff-history")
    if matches then
      local value = M.current(win)
      if value and M.key(value) == M.key(ref) then return win end
    end
  end
end

local function select_quickfix(id)
  if id == 0 then return true end
  local target = vim.fn.getqflist({ id = id, nr = 0 })
  if target.nr == 0 then return false end
  local offset = target.nr - vim.fn.getqflist({ nr = 0 }).nr
  if offset > 0 then vim.cmd("silent cnewer " .. offset)
  elseif offset < 0 then vim.cmd("silent colder " .. -offset) end
  return true
end

local function toggle_review(ref)
  local session = review()
  if not session or ref.tab ~= api.nvim_get_current_tabpage() or review_id(session) ~= ref.session_id then return false end
  local lifecycle = require("codediff.ui.lifecycle")
  local view = lifecycle.get_panel_view(ref.tab)
  if not view then return false end
  local module = session.panel.name == "history" and "codediff.ui.history.render" or "codediff.ui.explorer"
  require(module).toggle_visibility(view)
  return true
end

function M.show(ref, opts)
  if ref.kind == "explorer" then
    local files = explorer()
    if files then
      files:set_cwd(ref.root)
      files:find()
    else
      Snacks.explorer({ cwd = ref.root, enter = opts.focus ~= false })
    end
  elseif ref.kind == "outline" then
    require("aerial").open({ direction = "left", focus = opts.focus ~= false })
  elseif ref.kind == "diagnostics" then
    require("trouble").open({ mode = ref.mode, focus = opts.focus ~= false })
  elseif ref.kind == "quickfix" then
    if not select_quickfix(ref.id) then return false end
    vim.cmd("botright copen")
  elseif ref.kind == "review" then
    if not toggle_review(ref) then return false end
  end
  return ref
end

function M.hide(ref, win)
  if ref.kind == "explorer" then explorer(ref.root):close()
  elseif ref.kind == "outline" then api.nvim_win_call(win, function() require("aerial").close() end)
  elseif ref.kind == "diagnostics" then require("trouble").close({ mode = ref.mode })
  elseif ref.kind == "quickfix" then vim.cmd("cclose")
  elseif ref.kind == "review" then toggle_review(ref) end
end

return M
