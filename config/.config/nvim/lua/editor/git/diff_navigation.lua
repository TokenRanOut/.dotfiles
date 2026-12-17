local M = {}
local api = vim.api
local text = require("editor.i18n").text
local active
local protect
local states = setmetatable({}, { __mode = "k" })
local captures = setmetatable({}, { __mode = "k" })
local next_id = 0

local function state(s)
  if not states[s] then
    next_id = next_id + 1
    states[s] = { id = next_id }
  end
  return states[s]
end

local function current()
  local lifecycle = package.loaded["codediff.ui.lifecycle"]
  local tab = api.nvim_get_current_tabpage()
  local s = lifecycle and lifecycle.get_session(tab)
  if s and s.panel and s.panel.name == "explorer" and s.git_root and not s.merge
    and s.modified_win == api.nvim_get_current_win() and vim.bo.buftype == ""
    and s.modified and s.modified.absolute == api.nvim_buf_get_name(0) then
    return s, tab
  end
end

local function position(s)
  return { path = s.modified.absolute, cursor = api.nvim_win_get_cursor(s.modified_win) }
end

local function visit(s, tab, target, operation, landed)
  local navigation = require("editor.navigation")
  target = navigation.target(target)
  local path = navigation.path(target)
  local function valid()
    local matches = operation.valid() and require("codediff.ui.lifecycle").get_session(tab) == s
    if not matches then operation.finish() end
    return matches
  end
  local function at_source(source)
    if not valid() then return false end
    if current() == s and s.modified.absolute == source.path then return true end
    operation.finish()
    return false
  end
  local function failed(err)
    operation.finish()
    vim.notify(tostring(err), vim.log.levels.WARN)
  end
  local function land()
    if not valid() then return end
    if api.nvim_get_current_win() ~= s.modified_win or api.nvim_buf_get_name(0) ~= path then operation.finish(); return end
    if not navigation.place(target) then operation.finish(); return end
    protect()
    landed()
    operation.finish()
  end
  if path == s.modified.absolute then return land() end
  local rel = vim.fs.relpath(s.git_root, path)
  if not rel or vim.fn.filereadable(path) ~= 1 then
    operation.finish()
    return vim.notify(text("This target is outside the review worktree.", "此目标位于当前审阅工作树之外。"))
  end
  local spec = { ":(literal)" .. rel }
  local source = position(s)
  local git = require("codediff.core.git")
  local function read_status(done)
    local base = s.panel.data.base_revision
    if base then return git.get_diff_revision(base, s.git_root, done, spec) end
    return git.get_status(s.git_root, done, spec)
  end
  read_status(function(err, status)
    vim.schedule(function()
      if not at_source(source) then return end
      if err then return failed(err) end
      local file = (status.unstaged or {})[1] or (status.staged or {})[1]
      local selection = vim.tbl_extend("force", file or {}, { path = rel, group = "unstaged" })
      local panel = require("codediff.ui.refresh.panel")
      -- Compare a staged-only target to HEAD while keeping its working file on the right.
      local revisions = status.unstaged[1] and status or { staged = {} }
      local data = vim.tbl_extend("force", s.panel.data, { status_result = revisions })
      local config = panel.comparison({ name = "explorer", data = data }, selection)
      panel.resolve(config, function(problem, resolved)
        vim.schedule(function()
          if not at_source(source) then return end
          if problem then return failed(problem) end
          local applied = operation.apply({ win = s.modified_win, path = path }, function()
            if s.panel.data.pathspec then s.panel.data.pathspec = spec end
            panel.set_selection(s.panel, status.unstaged[1] and selection or nil)
            require("codediff.ui.view").show(tab, resolved, false)
          end)
          if not applied then return end
          require("codediff.ui.refresh").request(tab, { type = "refresh" }, land)
        end)
      end)
    end)
  end)
end

function M.capture(win, panel)
  local lifecycle = package.loaded["codediff.ui.lifecycle"]
  local tab = api.nvim_win_get_tabpage(win)
  local s = lifecycle and lifecycle.get_session(tab)
  if s and s.panel and s.panel.name == "explorer" and s.git_root and not s.merge
    and s.modified and s.modified.absolute and s.modified_win and api.nvim_win_is_valid(s.modified_win)
    and vim.bo[api.nvim_win_get_buf(s.modified_win)].buftype == ""
    and (win == s.modified_win or panel) then
    local context = { session_id = state(s).id, tab = tab }
    captures[context] = { session = s, tab = tab, origin = position(s) }
    return context
  end
end

function M.valid(context)
  local source = captures[context]
  if not source then return false end
  local s, tab = source.session, source.tab
  return require("codediff.ui.lifecycle").get_session(tab) == s and s.modified ~= nil
    and s.modified.absolute == source.origin.path and s.modified_win ~= nil and api.nvim_win_is_valid(s.modified_win)
end

function M.snapshot()
  local lifecycle = package.loaded["codediff.ui.lifecycle"]
  local s = lifecycle and lifecycle.get_session(api.nvim_get_current_tabpage())
  if not s then return end
  local own = state(s)
  return { session_id = own.id, history = vim.deepcopy(own.history or { index = 1 }) }
end

function M.open(target, context, operation, done)
  if not M.valid(context) then return false end
  local source = captures[context]
  local s, tab, origin = source.session, source.tab, source.origin
  if not require("editor.navigation").path(target) then return false end
  api.nvim_set_current_win(s.modified_win)
  visit(s, tab, target, operation, function()
    vim.w[s.modified_win].editor_result_back = nil
    local own = state(s)
    local h = own.history or { index = 1 }
    for i = #h, h.index + 1, -1 do h[i] = nil end
    h[h.index] = origin
    h.index = h.index + 1
    h[h.index], own.history = position(s), h
    done()
  end)
  return true
end

function M.traverse(step, context, operation)
  if not context or not M.valid(context) then return false end
  local s, tab = current()
  local h = s and state(s).history
  local index = h and h.index + step * vim.v.count1
  local target = index and h[index]
  local valid = target and (target.path == s.modified.absolute
    or vim.fs.relpath(s.git_root, target.path) and vim.fn.filereadable(target.path) == 1)
  if not valid then return false end
  h[h.index] = position(s)
  visit(s, tab, target, operation, function() h.index = index end)
  return true
end

local function release()
  if not active then return end
  local saved = active
  active = nil
  if not api.nvim_buf_is_valid(saved.buf) then return end
  vim.bo[saved.buf].modifiable = saved.modifiable
  api.nvim_buf_call(saved.buf, function()
    for key, old in pairs(saved.maps) do
      vim.keymap.del("n", key, { buffer = saved.buf })
      if old.buffer == 1 then vim.fn.mapset("n", false, old) end
    end
  end)
end

protect = function()
  local s = current()
  if not s then return end
  local buf = api.nvim_get_current_buf()
  if active and active.buf == buf then return end
  release()
  active = { buf = buf, modifiable = vim.bo.modifiable, maps = {} }
  vim.bo.modifiable = false
  for key, step in pairs({ ["<C-o>"] = -1, ["<C-i>"] = 1 }) do
    active.maps[key] = vim.fn.maparg(key, "n", false, true)
    local navigation = require("editor.navigation")
    vim.keymap.set("n", key, step < 0 and navigation.back or navigation.forward, { buffer = buf, silent = true })
  end
end

function M.setup(group)
  api.nvim_create_autocmd({ "BufLeave", "WinLeave" }, { group = group, callback = release })
  api.nvim_create_autocmd({ "WinEnter", "BufEnter" }, { group = group, callback = function()
    protect()
    vim.schedule(protect)
  end })
  api.nvim_create_autocmd("User", { group = group, pattern = "CodeDiffFileSelect", callback = function(ev)
    require("codediff.ui.refresh").request(ev.data.tabpage, { type = "refresh" }, protect)
  end })
end

return M
