local M = {}
local api = vim.api
local text = require("editor.i18n").text
M.kinds = {
  tasks = true, ["task-output"] = true, debug = true, terminal = true,
  ["neotest-summary"] = true, ["neotest-output-panel"] = true,
}
M.tools = M.kinds

local function task(id)
  for _, value in ipairs(require("overseer").list_tasks({ include_ephemeral = true })) do
    if value.id == id then return value end
  end
end

local function terminal(instance)
  for _, value in pairs(Snacks.terminal.list()) do
    if value.id == instance then return value end
  end
end

function M.normalize(ref)
  if ref.kind == "task-output" then assert(ref.task_id, "Task output requires task_id") end
  if ref.kind == "terminal" and not ref.instance then
    ref.cwd = ref.cwd or require("editor").root()
    local value = Snacks.terminal.get(ref.cmd, { cwd = ref.cwd, count = ref.count, create = false })
    if value then return { kind = "terminal", instance = value.id } end
  end
  return ref
end

function M.key(ref)
  local identity = ref.task_id or ref.instance
  if ref.kind == "terminal" and not identity then
    identity = Snacks.terminal.tid(ref.cmd, { cwd = ref.cwd, count = ref.count })
  end
  return ref.kind .. ":" .. tostring(identity or "")
end

function M.current(win)
  local buf = api.nvim_win_get_buf(win)
  local ft = vim.bo[buf].filetype
  if vim.w[win].dapview_win then return { kind = "debug" } end
  if ft == "OverseerList" then return { kind = "tasks" } end
  if ft == "OverseerOutput" then
    for _, value in ipairs(require("overseer").list_tasks({ include_ephemeral = true })) do
      if value:get_bufnr() == buf then return { kind = "task-output", task_id = value.id } end
    end
  end
  if ft == "neotest-summary" or ft == "neotest-output-panel" then return { kind = ft } end
  if ft == "snacks_terminal" then
    for _, value in pairs(Snacks.terminal.list()) do
      if value.buf == buf then return { kind = "terminal", instance = value.id } end
    end
  end
end

function M.find(ref)
  local buf
  if ref.kind == "task-output" then
    local value = task(ref.task_id)
    buf = value and value:get_bufnr()
    if not buf then return end
  elseif ref.kind == "terminal" then
    local value = ref.instance and terminal(ref.instance)
    if not value then return end
    buf = value.buf
  end
  local ft = ref.kind == "tasks" and "OverseerList" or ref.kind
  for _, win in ipairs(api.nvim_tabpage_list_wins(0)) do
    local current = api.nvim_win_get_buf(win)
    if api.nvim_win_get_config(win).relative == "" and (buf and current == buf
      or ref.kind == "debug" and vim.w[win].dapview_win
      or not buf and ref.kind ~= "debug" and vim.bo[current].filetype == ft) then return win end
  end
end

local function terminal_options(ref)
  return {
    cwd = ref.cwd, count = ref.count,
    win = {
      position = "bottom", height = 0.25,
      wo = { winbar = " %{v:lua.require'editor.i18n'.text('Terminal','终端')}" },
      keys = { ["<leader>wh"] = { "<leader>wh", function()
        require("editor.views").hide()
      end, mode = "n", desc = text("Hide terminal", "隐藏终端") } },
    },
  }
end

function M.show(ref, opts)
  if ref.kind == "tasks" then
    require("overseer").open({ enter = opts.focus ~= false })
  elseif ref.kind == "task-output" then
    local value = task(ref.task_id)
    if not value then
      vim.notify(text("This task output has been disposed.", "此任务输出已释放。"))
      return false
    end
    value:open_output("horizontal")
  elseif ref.kind == "debug" then
    local view = require("dap-view")
    if not M.find(ref) then view.open() end
    if opts.section then view.jump_to_view(opts.section) end
  elseif ref.kind == "neotest-summary" then
    require("neotest").summary.open({ enter = opts.focus ~= false })
  elseif ref.kind == "neotest-output-panel" then
    require("neotest").output_panel.open()
  elseif ref.kind == "terminal" then
    local value
    if ref.instance then
      value = terminal(ref.instance)
      if not value then
        vim.notify(text("This terminal has exited.", "此终端已退出。"))
        return false
      end
      value:show()
    else
      value = Snacks.terminal.get(ref.cmd, terminal_options(ref))
    end
    if opts.focus ~= false then value:focus() end
    return { kind = "terminal", instance = value.id }
  end
  return ref
end

function M.hide(ref, win)
  if ref.kind == "tasks" then require("overseer").close()
  elseif ref.kind == "task-output" then api.nvim_win_close(win, true)
  elseif ref.kind == "debug" then require("dap-view").close(true)
  elseif ref.kind == "neotest-summary" then require("neotest").summary.close()
  elseif ref.kind == "neotest-output-panel" then require("neotest").output_panel.close()
  elseif ref.kind == "terminal" then terminal(ref.instance):hide() end
end

function M.show_build_log()
  return vim.cmd.IntellijServerBuildLog()
end

return M
