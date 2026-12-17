local M = {}
local api = vim.api
local project_context = require("editor.project.context")

function M.launch_cwd(project, cwd)
  local root = project.build_root or project.worktree or project.session_directory
  if type(cwd) ~= "string" or cwd == "" then return root end
  if cwd == "${workspaceFolder}" then return root end
  cwd = vim.fs.normalize(cwd)
  local absolute = cwd:match("^/") or cwd:match("^%a:[/\\]")
  return project_context.normalize(absolute and cwd or vim.fs.joinpath(root, cwd))
end

function M.current(buf, win)
  win = win or api.nvim_get_current_win()
  buf = buf and buf ~= 0 and buf or api.nvim_win_get_buf(win)
  local project = require("editor.workspace").current(buf)
  if api.nvim_win_get_buf(win) ~= project.buf then win = vim.fn.bufwinid(project.buf) end
  win = win ~= -1 and win or nil
  return {
    project = project, buf = project.buf, win = win,
    tab = win and api.nvim_win_get_tabpage(win) or api.nvim_get_current_tabpage(),
    file = api.nvim_buf_get_name(project.buf), filetype = vim.bo[project.buf].filetype,
    row = win and api.nvim_win_get_cursor(win)[1] - 1 or 0,
    col = win and api.nvim_win_get_cursor(win)[2] or 0,
    cwd = M.launch_cwd(project),
  }
end

local function pack(...)
  return { n = select("#", ...), ... }
end

local function directory(path)
  api.nvim_cmd({ cmd = "call", args = { "chdir(" .. vim.fn.string(path) .. ")" }, mods = { noautocmd = true } }, {})
end

local function buffer(buf)
  if api.nvim_get_current_buf() == buf then return end
  api.nvim_cmd({ cmd = "buffer", args = { tostring(buf) },
    mods = { noautocmd = true, hide = true, keepalt = true, keepjumps = true } }, {})
end

function M.with_launch(launch, fn, ...)
  assert(api.nvim_buf_is_valid(launch.buf), "Select an existing launch buffer")
  assert(vim.fn.isdirectory(launch.cwd) == 1, "Select an existing launch directory")
  local win = launch.win and api.nvim_win_is_valid(launch.win) and launch.win or api.nvim_get_current_win()
  local args, focus = pack(...)
  local result = api.nvim_win_call(win, function()
    local previous, view, cwd = api.nvim_get_current_buf(), vim.fn.winsaveview()
    local ok, values = xpcall(function()
      buffer(launch.buf)
      cwd = vim.fn.getcwd()
      directory(launch.cwd)
      local row = math.min(launch.row + 1, api.nvim_buf_line_count(launch.buf))
      api.nvim_win_set_cursor(win, { row, launch.col or 0 })
      return pack(fn(unpack(args, 1, args.n)))
    end, debug.traceback)
    focus = api.nvim_get_current_win()
    api.nvim_win_call(win, function()
      if cwd then directory(cwd) end
      buffer(previous)
      vim.fn.winrestview(view)
    end)
    if not ok then error(values, 0) end
    return values
  end)
  if focus ~= win and api.nvim_win_is_valid(focus) then api.nvim_set_current_win(focus) end
  return unpack(result, 1, result.n)
end

-- VS Code inputs resume their own coroutine. Only its initial resume needs the
-- launch window; restore the editor before waiting for any UI callbacks.
local function call_configuration(launch, fn, ...)
  local waiting
  local worker = coroutine.create(function(...)
    local ok, result = xpcall(fn, debug.traceback, ...)
    if waiting then
      assert(coroutine.resume(waiting, ok, result))
    else
      return ok, result
    end
  end)
  local resumed, ok, result = M.with_launch(launch, coroutine.resume, worker, ...)
  assert(resumed, ok)
  if coroutine.status(worker) == "suspended" then
    waiting = assert(coroutine.running())
    ok, result = coroutine.yield()
  end
  if not ok then error(result, 0) end
  return result
end

function M.configuration(config, launch)
  local file = launch.file
  local relative = vim.fs.relpath(launch.cwd, file) or file
  local variables = {
    workspaceFolder = launch.cwd, workspaceFolderBasename = vim.fs.basename(launch.cwd),
    file = file, fileDirname = vim.fs.dirname(file) or launch.cwd, fileBasename = vim.fs.basename(file),
    fileBasenameNoExtension = vim.fs.basename(file):gsub("%.[^.]+$", ""),
    fileExtname = file:match("(%.[^./]+)$") or "", relativeFile = relative,
    relativeFileDirname = vim.fs.dirname(relative) or ".",
  }
  local function bind(value)
    local dap = package.loaded.dap
    if dap and value == dap.ABORT then return value end
    if type(value) == "string" then
      return (value:gsub("%${([%w]+)}", variables))
    end
    if type(value) == "function" then
      return function(...)
        local result = M.with_launch(launch, value, ...)
        if type(result) == "thread" then
          return coroutine.create(function(dap_run)
            -- Bind resumed values before DAP expands them in the active window.
            local resolved = coroutine.create(function(item)
              local bound = bind(item)
              vim.schedule(function() assert(coroutine.resume(dap_run, bound)) end)
            end)
            local ok, err = M.with_launch(launch, coroutine.resume, result, resolved)
            assert(ok, err)
          end)
        end
        return bind(result)
      end
    end
    if type(value) == "table" then
      local bound = {}
      for key, item in pairs(value) do bound[key] = bind(item) end
      return setmetatable(bound, getmetatable(value))
    end
    return value
  end
  local bound = bind(config)
  bound.cwd = bound.cwd or launch.cwd
  if type(bound.cwd) == "string" and not bound.cwd:find("${", 1, true) then
    bound.cwd = M.launch_cwd(launch.project, bound.cwd)
  end
  local mt = getmetatable(config)
  if mt and mt.__call then
    local callable = vim.tbl_extend("force", {}, mt)
    callable.__call = function(self, ...)
      return M.configuration(call_configuration(launch, mt.__call, self, ...), launch)
    end
    setmetatable(bound, callable)
  end
  bound.__editor_launch = launch
  return bound
end

return M
