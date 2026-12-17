local M = {}
local api = vim.api
local pending = {}
local configured = false

local function list_context(win)
  local buf = api.nvim_win_get_buf(win)
  if vim.bo[buf].filetype ~= "qf" then return end
  local owner = vim.fn.getloclist(win, { filewinid = 0 }).filewinid
  local list = owner ~= 0 and vim.fn.getloclist(win, { id = 0 }) or vim.fn.getqflist({ id = 0 })
  return { id = list.id, owner = owner, index = api.nvim_win_get_cursor(win)[1] }
end

local function source_visible(source)
  if source.tab ~= api.nvim_get_current_tabpage() or not api.nvim_win_is_valid(source.win)
    or api.nvim_win_get_buf(source.win) ~= source.buf then return false end
  if source.list then
    local list = list_context(source.win)
    if not list or list.id ~= source.list.id or list.owner ~= source.list.owner then return false end
  end
  return true
end

function M.valid(source)
  return source_visible(source) and (not source.diff or require("editor.git.diff_navigation").valid(source.diff))
end

local function destination_visible(request)
  local destination = request.destination
  if not api.nvim_win_is_valid(destination.win) then return false end
  if destination.win ~= request.source.win and not source_visible(request.source) then return false end
  local buf = api.nvim_win_get_buf(destination.win)
  if api.nvim_buf_get_name(buf) == destination.path then destination.arrived = true; return true end
  return not destination.arrived and buf == destination.before
end

local function request_valid(request)
  if not request.active or request.tab ~= api.nvim_get_current_tabpage() then return false end
  if request.destination then return destination_visible(request) end
  return M.valid(request.source)
end

local function finish(request)
  request.active = false
  if pending[request.tab] == request then pending[request.tab] = nil end
end

local function cancel(tab)
  local request = pending[tab]
  if not request then return end
  finish(request)
  request.canceled = true
  if request.cancel then
    local stop = request.cancel
    request.cancel = nil
    stop()
  end
end

local function begin(source)
  cancel(source.tab)
  local request = { active = true, tab = source.tab, source = source }
  pending[source.tab] = request
  local operation = {}
  function operation.valid()
    return request_valid(request)
  end
  function operation.finish()
    finish(request)
  end
  function operation.on_cancel(callback)
    if request.canceled and callback then callback()
    elseif request.active then request.cancel = callback end
  end
  function operation.apply(destination, action)
    if not operation.valid() then finish(request); return false end
    request.destination = { win = destination.win, path = destination.path, before = api.nvim_win_get_buf(destination.win) }
    request.applying = true
    local ok, result = pcall(action)
    request.applying = false
    if not ok then finish(request); error(result) end
    return true
  end
  return operation
end

local function setup()
  if configured then return end
  configured = true
  api.nvim_create_autocmd({ "BufWinEnter", "WinClosed", "TabEnter", "TabLeave" }, {
    group = api.nvim_create_augroup("EditorNavigation", { clear = true }),
    callback = function(ev)
      for tab, request in pairs(pending) do
        if not request.applying and (ev.event == "TabLeave" and tab == api.nvim_get_current_tabpage()
          or ev.event == "WinClosed" and request.source.win == tonumber(ev.match)
          or not request_valid(request)) then cancel(tab) end
      end
    end,
  })
end

-- Capture before transient UI so asynchronous targets retain their source.
function M.capture(win)
  setup()
  win = win or api.nvim_get_current_win()
  local source = {
    win = win, buf = api.nvim_win_get_buf(win), tab = api.nvim_win_get_tabpage(win),
    cursor = api.nvim_win_get_cursor(win), list = list_context(win),
    view = api.nvim_win_call(win, vim.fn.winsaveview),
    word = api.nvim_win_call(win, function()
      local col = api.nvim_win_get_cursor(0)[2]
      return vim.fn.match(api.nvim_get_current_line(), [[\k]], col) == col and vim.fn.expand("<cword>") or ""
    end),
  }
  source.panel = source.list ~= nil or require("editor.views").current(win) ~= nil
  source.diff = require("editor.git.diff_navigation").capture(win, source.panel)
  return source
end

function M.snapshot()
  return {
    pending = pending[api.nvim_get_current_tabpage()] ~= nil,
    diff = require("editor.git.diff_navigation").snapshot(),
  }
end

-- Resources name a file, buffer or URI; locations carry byte cursors or native quickfix entries.
function M.target(item)
  local resource = item.resource or { path = item.path or item.file, buf = item.buf, uri = item.uri }
  resource = vim.tbl_extend("force", {}, resource)
  if resource.path and resource.path:match("^%a[%w+.-]*:") then
    resource.uri, resource.path = resource.path, nil
  end
  if resource.uri and resource.uri:match("^file:") then
    resource.path, resource.uri = vim.uri_to_fname(resource.uri), nil
  end
  if resource.path then resource.path = vim.uv.fs_realpath(resource.path) or vim.fn.fnamemodify(resource.path, ":p") end
  if resource.buf == 0 then resource.buf = api.nvim_get_current_buf() end
  local location = item.location or { cursor = item.cursor or item.pos, quickfix = item.quickfix }
  if not (location.cursor or location.quickfix or location.resolve) then location = { cursor = { 1, 0 } } end
  return { resource = resource, location = location }
end

function M.path(target)
  local resource = target.resource
  if resource.path then return resource.path end
  if resource.buf and api.nvim_buf_is_valid(resource.buf) then
    local path = api.nvim_buf_get_name(resource.buf)
    if path ~= "" and not path:match("^%a[%w+.-]*:") then return path end
  end
end

function M.resolve(target)
  local location = target.location
  local qf = location.quickfix
  if not qf then return location.cursor or api.nvim_win_get_cursor(0) end
  if qf.pattern and qf.pattern ~= "" then
    local view = vim.fn.winsaveview()
    api.nvim_win_set_cursor(0, { 1, 0 })
    local found = vim.fn.searchpos(qf.pattern, "cnW")
    vim.fn.winrestview(view)
    if found[1] == 0 then
      local text = require("editor.i18n").text
      vim.notify(text("Quickfix pattern has no match: ", "Quickfix 模式没有匹配项：") .. qf.pattern, vim.log.levels.WARN)
      return
    end
    return { found[1], found[2] - 1 }
  end
  local row = (qf.lnum or 0) > 0 and qf.lnum or api.nvim_win_get_cursor(0)[1]
  row = math.min(row, api.nvim_buf_line_count(0))
  local col = qf.col or 0
  if col > 0 then
    if qf.vcol and qf.vcol ~= 0 then col = vim.fn.virtcol2col(0, row, col) end
    return { row, math.max(0, col - 1) }
  end
  local line = api.nvim_buf_get_lines(0, row - 1, row, false)[1]
  return { row, math.max(0, vim.fn.match(line, [[\S]])) }
end

local function place_cursor(cursor)
  local row = math.max(1, math.min(cursor[1], api.nvim_buf_line_count(0)))
  local line = api.nvim_buf_get_lines(0, row - 1, row, false)[1]
  api.nvim_win_set_cursor(0, { row, math.max(0, math.min(#line, cursor[2])) })
end

-- Resolve a target to its byte cursor without leaving its buffer or view selected.
function M.position(target)
  target = M.target(target)
  local resource = target.resource
  local buf = resource.buf
  if not buf or not api.nvim_buf_is_valid(buf) then
    buf = resource.uri and vim.uri_to_bufnr(resource.uri) or resource.path and vim.fn.bufadd(resource.path)
  end
  if not buf then return end
  vim.fn.bufload(buf)
  return api.nvim_buf_call(buf, function()
    local cursor = M.resolve(target)
    if not cursor then return end
    local view = vim.fn.winsaveview()
    place_cursor(cursor)
    local position = api.nvim_win_get_cursor(0)
    vim.fn.winrestview(view)
    return position
  end)
end

function M.place(target)
  local cursor = M.resolve(target)
  if not cursor then return false end
  place_cursor(cursor)
  vim.cmd("normal! zv")
  return true
end

local function record_tag(source, tag)
  if not tag or tag == "" then return end
  local from = { source.buf, source.cursor[1], source.cursor[2] + 1, 0 }
  vim.fn.settagstack(0, { items = { { tagname = tag, from = from } } }, "t")
end

local function confirm_list_selection(source, target)
  local list = source.list
  if not list or not target.location.quickfix then return end
  local selection = { id = list.id, idx = list.index }
  if list.owner ~= 0 then vim.fn.setloclist(list.owner, {}, "a", selection)
  else vim.fn.setqflist({}, "a", selection) end
end

local function open_target(target, source, opts, operation)
  local resource = target.resource
  if not (resource.path or resource.uri or resource.buf and api.nvim_buf_is_valid(resource.buf)) then
    operation.finish()
    return false
  end
  api.nvim_set_current_win(source.win)
  local in_diff = source.diff and not opts.side and M.path(target)
  local link_panel = source.panel and require("editor.navigation.focus").begin(source) or function() end
  local function done()
    if in_diff then confirm_list_selection(source, target) end
    record_tag(source, opts.tag)
    link_panel()
  end
  if in_diff then
    local opened = require("editor.git.diff_navigation").open(target, source.diff, operation, done)
    if not opened then operation.finish() end
    return opened
  end
  operation.finish()
  if source.diff and not opts.side then opts = vim.tbl_extend("force", opts, { side = "vsplit" }) end
  local opened = require("editor.navigation.edit").open(target, source, opts)
  if opened then done() end
  return opened
end

local function await(operation, receive, apply)
  local completed = false
  local stop = receive(function(result)
    if completed then return end
    completed = true
    operation.on_cancel(nil)
    if not operation.valid() then operation.finish(); return end
    apply(result)
  end)
  if not completed then operation.on_cancel(stop) end
  return true
end

-- Apply a deferred result while its captured navigation source remains valid.
function M.await(source, receive, apply)
  if not M.valid(source) then return false end
  local operation = begin(source)
  return await(operation, receive, function(result)
    operation.finish()
    apply(result)
  end)
end

function M.open(target, source, opts)
  source, opts = source or M.capture(), opts or {}
  if not M.valid(source) then return false end
  local operation = begin(source)
  target = M.target(target)
  local resolve = target.location.resolve
  if not resolve then return open_target(target, source, opts, operation) end
  return await(operation, resolve, function(resolved)
    if not resolved then operation.finish(); return end
    local result = resolved.resource and resolved or { resource = target.resource, location = resolved }
    open_target(M.target(result), source, opts, operation)
  end)
end

local function traverse(step)
  cancel(api.nvim_get_current_tabpage())
  if require("editor.navigation.focus").traverse(step < 0) then return end
  local source = M.capture()
  local operation = begin(source)
  if require("editor.git.diff_navigation").traverse(step, source.diff, operation) then return end
  operation.finish()
  local key = step < 0 and "<C-o>" or "<C-i>"
  vim.cmd.normal({ args = { tostring(vim.v.count1) .. vim.keycode(key) }, bang = true })
end

function M.back() return traverse(-1) end
function M.forward() return traverse(1) end

function M.confirm(target_for_item)
  local source = M.capture()
  return function(picker, item, action)
    if not item or not M.valid(source) then return end
    local side = action and vim.tbl_contains({ "split", "vsplit", "tab" }, action.cmd) and action.cmd or nil
    local target = item.editor_target or target_for_item and target_for_item(item) or M.target({
      resource = { path = item.file and Snacks.picker.util.path(item), buf = item.buf },
      location = { cursor = item.pos },
    })
    if not target then return end
    local tag = picker.opts and picker.opts.jump and picker.opts.jump.tagstack
    picker:close()
    vim.schedule(function()
      M.open(target, source, { side = side, tag = tag and source.word or nil })
    end)
  end
end

return M
