local box, tests = assert(vim.env.EDITOR_TEST_BOX), assert(vim.env.EDITOR_TESTS)
local cases = dofile(tests .. "/cases.lua")
local self_test = vim.env.EDITOR_TEST_MODE == "self-test"
local height = 34

local function fixture(root)
  for _, dir in ipairs({ "east", "west", ".nvim" }) do
    assert(vim.fn.mkdir(root .. "/" .. dir, "p") == 1)
  end
  local anchor = {}
  for i = 1, 180 do
    anchor[i] = ("anchor %03d %s"):format(i, ("0123456789"):rep(32))
  end
  assert(vim.fn.writefile(anchor, root .. "/anchor.txt") == 0)
  assert(vim.fn.writefile({ '{"name":"editor-acceptance","private":true}' }, root .. "/package.json") == 0)
  local task = { name = "Fixture check", group = "test", cmd = { "sh", "check.sh" } }
  assert(vim.fn.writefile({ vim.json.encode({ task }) }, root .. "/.nvim/tasks.json") == 0)
  assert(vim.fn.writefile({ "printf '%s\\n' 'west/same.txt:37:10: fixture failure' >&2", "exit 7" },
    root .. "/check.sh") == 0)
  for _, dir in ipairs({ "east", "west" }) do
    local lines = {}
    for i = 1, 60 do lines[i] = ("%s fixture line %02d"):format(dir, i) end
    local match = dir == "east" and 13 or 24
    lines[match] = "search this: AcceptanceNeedle " .. dir .. "-match"
    if dir == "west" then lines[37] = "failure: expected green, got red" end
    assert(vim.fn.writefile(lines, root .. "/" .. dir .. "/same.txt") == 0)
  end
end

local function run(case, width, index)
  local dir = box .. "/c" .. index
  local root = dir .. "/project"
  fixture(root)
  local result, problem, exited
  local resized, flushed = false, false
  local function receive(message)
    local kind, method, args = unpack(message)
    if kind == 1 and args ~= vim.NIL then
      problem = "UI attach: " .. vim.inspect(args)
    elseif kind == 2 and method == "editor_test_done" then
      result = args
    elseif kind == 2 and method == "redraw" then
      for _, event in ipairs(args) do
        if event[1] == "grid_resize" then
          for i = 2, #event do
            local grid, cols, rows = unpack(event[i])
            if grid == 1 then resized = cols == width and rows == height end
          end
        elseif event[1] == "flush" then
          flushed = true
        end
      end
    end
  end
  local decoder = vim.mpack.Unpacker()
  local function stdout(err, chunk)
    if err then problem = err; return end
    if not chunk then return end
    local ok, why = pcall(function()
      local pos = 1
      while pos <= #chunk do
        local message
        message, pos = decoder(chunk, pos)
        if message then receive(message) end
      end
    end)
    if not ok then problem = tostring(why) end
  end

  local init = self_test and "NONE" or (vim.env.XDG_CONFIG_HOME .. "/nvim/init.lua")
  local job = vim.system({
    vim.v.progpath, "--embed", "-u", init, "-i", "NONE", "-n",
    "-c", "lua dofile(vim.env.EDITOR_TESTS .. '/child.lua')", "--", root .. "/anchor.txt",
  }, {
    cwd = root, stdin = true, stdout = stdout,
    env = {
      XDG_STATE_HOME = dir .. "/state", XDG_DATA_HOME = dir .. "/data", XDG_CACHE_HOME = dir .. "/cache",
      EDITOR_TEST_CASE = case.name, EDITOR_TEST_ROOT = root, EDITOR_TEST_WIDTH = tostring(width),
    },
  }, function(status) exited = status end)

  local function send(message) job:write(vim.mpack.encode(message)) end
  send({ 0, 1, "nvim_ui_attach", { width, height, { rgb = true, ext_linegrid = true } } })
  local ready = vim.wait(15000, function() return result or problem or exited end, 10)
  if result and not exited then
    send({ 2, "nvim_command", { "qa!" } })
  elseif not exited then
    job:kill(9)
  end
  local status = job:wait(1500)
  if not ready then problem = "启动或用例超时（15 秒）" end
  if not result and not problem then problem = "子进程提前退出" end
  if not problem and not result[1] then problem = result[2] end
  if not problem and not (resized and flushed) then problem = "未收到指定尺寸的 UI grid_resize 和 flush" end
  if not problem and status.code ~= 0 then problem = "子进程退出码 " .. status.code end
  if problem and status.stderr and status.stderr ~= "" then problem = problem .. "\n" .. status.stderr end
  return problem
end

local index, failed = 0, 0
for _, width in ipairs({ 80, 140 }) do
  for _, case in ipairs(cases) do
    if (case.name == "ui") == self_test then
      index = index + 1
      local problem = run(case, width, index)
      io.stdout:write(("%s %3d 列 | %s\n"):format(problem and "FAIL" or "PASS", width, case.name))
      io.stdout:flush()
      if problem then failed = failed + 1; io.stderr:write(problem .. "\n") end
    end
  end
end
local title = self_test and "UI 自检" or "默认入口验收"
print(("%s：%d/%d 通过"):format(title, index - failed, index))
if failed > 0 then os.exit(1) end
