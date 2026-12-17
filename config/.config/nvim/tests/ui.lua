local box, tests = assert(vim.env.EDITOR_TEST_BOX), assert(vim.env.EDITOR_TESTS)
local mode = vim.env.EDITOR_TEST_MODE
local cases = dofile(tests .. "/cases.lua")
local fixture = dofile(tests .. "/fixture.lua")
local height = 34

if mode == "list" then
  for _, case in ipairs(cases) do
    if case.id ~= "ui" then print(("%-16s %s"):format(case.id, case.label)) end
  end
  return
end

local filter = vim.env.EDITOR_TEST_FILTER or ""
local selected = vim.tbl_filter(function(case)
  return (case.id == "ui") == (mode == "self-test")
    and (filter == "" or case.id == filter)
end, cases)
if #selected == 0 then
  io.stderr:write("未知用例：" .. filter .. "（用 --list 查看名称）\n")
  os.exit(2)
end

-- 只有驱动读取本地依赖目录；子进程使用临时副本。
local function copy_plugins()
  local lock = assert(vim.json.decode(table.concat(vim.fn.readfile(box .. "/cfg/nvim/editor-lock.json"), "\n")))
  for _, required in ipairs({ "lazy.nvim", "snacks.nvim", "quicker.nvim" }) do
    assert(lock[required], "editor-lock.json 中缺少 " .. required)
  end
  local names = vim.tbl_keys(lock)
  table.sort(names)
  for _, name in ipairs(names) do
    assert(name:match("^[%w_.-]+$") and name ~= "." and name ~= "..", "无效的插件目录名：" .. name)
    local path = vim.env.EDITOR_TEST_PLUGIN_STORE .. "/" .. name
    assert(vim.fn.isdirectory(path) == 1, "本地缺少已锁定的插件：" .. path)
    local head = vim.system({ vim.env.EDITOR_TEST_GIT, "--git-dir=" .. path .. "/.git", "rev-parse", "--verify", "HEAD" },
      { text = true, env = { GIT_CONFIG_GLOBAL = "/dev/null", GIT_CONFIG_NOSYSTEM = "1", GIT_OPTIONAL_LOCKS = "0" } }):wait(5000)
    assert(head.code == 0, "不能读取本地插件版本：" .. path .. "\n" .. (head.stderr or ""))
    local revision = vim.trim(head.stdout)
    local clean = vim.system({ vim.env.EDITOR_TEST_GIT, "-C", path, "status", "--porcelain", "--untracked-files=normal" },
      { text = true, env = { GIT_CONFIG_GLOBAL = "/dev/null", GIT_CONFIG_NOSYSTEM = "1", GIT_OPTIONAL_LOCKS = "0" } }):wait(5000)
    assert(clean.code == 0 and clean.stdout == "", name .. " requires a clean plugin checkout for acceptance: " .. (clean.stdout or ""))
    assert(revision == lock[name].commit, ("%s 版本与 editor-lock.json 不符\n期望：%s\n实际：%s"):format(
      name, lock[name].commit, revision))
    local dest = box .. "/plugins/" .. name
    assert(vim.fn.mkdir(dest, "p") == 1)
    assert(vim.fn.isdirectory(path .. "/.git") == 1, "依赖目录需要带有独立 .git 目录的本地检出：" .. path)
    local cmd = { vim.env.EDITOR_TEST_RSYNC, "-a", "--safe-links", "--exclude=/.git/logs", "--exclude=/.git/hooks",
      "--exclude=/.git/worktrees", "--exclude=/.git/objects/info/alternates", path .. "/", dest .. "/" }
    local result = vim.system(cmd, { text = true }):wait(30000)
    assert(result.code == 0, "复制 " .. name .. " 失败：" .. (result.stderr or tostring(result.code)))
  end
end

if mode == "acceptance" then
  local ok, problem = pcall(copy_plugins)
  if not ok then io.stderr:write(tostring(problem) .. "\n"); os.exit(2) end
end

local function prepare(dir)
  for _, sub in ipairs({ "home", "config/nvim", "state", "data/nvim", "cache", "tmp", "run" }) do
    assert(vim.fn.mkdir(dir .. "/" .. sub, "p") == 1)
  end
  if mode == "acceptance" then
    assert(vim.uv.fs_symlink(box .. "/plugins", dir .. "/data/nvim/lazy"))
    local cmd = { vim.env.EDITOR_TEST_RSYNC, "-a", box .. "/cfg/nvim/", dir .. "/config/nvim/" }
    local result = vim.system(cmd, { text = true }):wait(10000)
    assert(result.code == 0, "复制当前用例的配置失败：" .. (result.stderr or tostring(result.code)))
  end
  local root = dir .. "/project"
  fixture(root)
  return root
end

-- 子进程可能在 VimEnter 前停在错误提示。linegrid 在此时仍会发送实际屏幕。
local function capture_grid(width)
  local grid, recent = {}, {}
  local function event(name, args)
    if args[1] ~= 1 then return end
    if name == "grid_line" then
      local _, y, x, cells = unpack(args)
      local row = grid[y] or {}
      grid[y] = row
      local change = {}
      for _, cell in ipairs(cells) do
        local text = cell[1]
        for _ = 1, cell[3] or 1 do
          row[x], x = text, x + 1
          change[#change + 1] = text
        end
      end
      local line = vim.trim(table.concat(change))
      if line ~= "" and #line > 2 then
        recent[#recent + 1] = line
        if #recent > 60 then table.remove(recent, 1) end
      end
    elseif name == "grid_clear" then
      grid = {}
    elseif name == "grid_scroll" then
      local _, top, bot, left, right, dy, dx = unpack(args)
      local before = vim.deepcopy(grid)
      for y = top, bot - 1 do
        grid[y] = grid[y] or {}
        for x = left, right - 1 do
          local sy, sx = y + dy, x + dx
          grid[y][x] = sy >= top and sy < bot and sx >= left and sx < right and (before[sy] or {})[sx] or " "
        end
      end
    end
  end
  local function screen()
    local rows = {}
    for y = 0, height - 1 do
      local cells = {}
      for x = 0, width - 1 do cells[#cells + 1] = (grid[y] or {})[x] or " " end
      rows[#rows + 1] = table.concat(cells):gsub("%s+$", "")
    end
    return table.concat(rows, "\n")
  end
  local function dump()
    return "最后的 UI 网格：\n" .. screen() .. "\n最近显示的文字：\n" .. table.concat(recent, "\n")
  end
  return event, dump, screen
end

local function run(case, width, dir, root, phase)
  local result, problem, exited
  local resized, flushed = false, false
  local capture, dump, screen = capture_grid(width)
  local prompt_lines, visible_since
  local evidence, stage = {}, "启动中，尚未进入用例"
  local function receive(message)
    local kind, method, args = unpack(message)
    if kind == 1 then
      if method == 1 and args ~= vim.NIL then problem = "UI attach: " .. vim.inspect(args)
      elseif method == 2 or method == 3 then evidence[method] = args == vim.NIL and message[4] or args end
    elseif kind == 2 and method == "editor_test_started" then
      stage = "已进入 VimEnter 用例"
    elseif kind == 2 and method == "editor_test_hit_enter" then
      prompt_lines = args[1]
      visible_since = nil
    elseif kind == 2 and method == "editor_test_done" then
      result = args
    elseif kind == 2 and method == "redraw" then
      for _, event in ipairs(args) do
        if event[1] == "grid_line" or event[1] == "grid_scroll" or event[1] == "grid_clear" then
          for i = 2, #event do capture(event[1], event[i]) end
        elseif event[1] == "grid_resize" then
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

  local startup_log = dir .. "/" .. phase .. "-startup.log"
  local cmd = {
    vim.v.progpath, "--embed", "-i", "NONE", "-n",
    "-V1" .. startup_log,
    "--cmd", "lua package.preload['snacks.picker.util.db'] = function() error('no sqlite in test') end",
  }
  if mode == "self-test" then vim.list_extend(cmd, { "-u", "NONE" }) end
  vim.list_extend(cmd, { "-c", "lua dofile(vim.env.EDITOR_TESTS .. '/child.lua')" })
  local startup = (case.startup or {})[phase] or {}
  local ui = { rgb = true, ext_linegrid = true }
  if startup.stdin then
    -- --embed 的 fd 0 用于 RPC；按 :help ui-startup-stdin 将真正的文本管道传入 fd 3。
    cmd[#cmd + 1] = "-"
    local pipe = [[input=$1; shift; { printf '%s\n' "$input" | "$@" 3<&0 0<&4 4<&-; } 4<&0]]
    cmd = vim.list_extend({ "/bin/sh", "-c", pipe, "sh", table.concat(startup.stdin, "\n") }, cmd)
    ui.stdin_fd = 3
  else
    cmd[#cmd + 1] = "--"
    vim.list_extend(cmd, startup.args or { root .. "/anchor.txt" })
  end
  local env = vim.fn.environ()
  env.EDITOR_TEST_PLUGIN_STORE, env.EDITOR_TEST_RSYNC, env.EDITOR_TEST_GIT = nil, nil, nil
  env.NVIM, env.NVIM_LOG_FILE = nil, nil
  local job = vim.system(cmd, {
    cwd = root, stdin = true, stdout = stdout, clear_env = true,
    env = vim.tbl_extend("force", env, {
      HOME = dir .. "/home", TMPDIR = dir .. "/tmp", XDG_RUNTIME_DIR = dir .. "/run", XDG_CONFIG_HOME = dir .. "/config",
      XDG_STATE_HOME = dir .. "/state", XDG_DATA_HOME = dir .. "/data", XDG_CACHE_HOME = dir .. "/cache",
      GIT_CONFIG_GLOBAL = "/dev/null", GIT_CONFIG_NOSYSTEM = "1", GIT_CEILING_DIRECTORIES = dir,
      GIT_TERMINAL_PROMPT = "0", GIT_ALLOW_PROTOCOL = "file",
      EDITOR_TEST_CASE = case.id, EDITOR_TEST_ROOT = root, EDITOR_TEST_WIDTH = tostring(width), EDITOR_TEST_PHASE = phase,
    }),
  }, function(status) exited = status end)

  local function send(message) job:write(vim.mpack.encode(message)) end
  send({ 0, 1, "nvim_ui_attach", { width, height, ui } })
  local ready = vim.wait(30000, function()
    -- hit-enter 会暂停子进程里的 Lua 定时器，由 UI 端读取屏幕并发送回车。
    if prompt_lines then
      local grid = screen()
      local visible = true
      for _, text in ipairs(prompt_lines) do
        if not grid:find(text, 1, true) then visible = false; break end
      end
      if visible then
        visible_since = visible_since or vim.uv.hrtime()
        if vim.uv.hrtime() - visible_since >= 350e6 then
          send({ 2, "nvim_input", { "<CR>" } })
          prompt_lines = nil
        end
      elseif visible_since then
        problem = "多行输出在收到 Enter 前消失"
      end
      if result and prompt_lines then problem = problem or "用例在 UI 端确认多行输出前结束" end
    end
    return result or problem or exited
  end, 10)
  if not ready then
    send({ 0, 2, "nvim_get_mode", {} })
    send({ 0, 3, "nvim_get_vvar", { "errmsg" } })
    vim.wait(350, function() return evidence[2] and evidence[3] end, 10)
  end
  if result and not exited then
    local quit = result[1] and (case.exit or {})[phase]
    if quit then send({ 2, "nvim_input", { quit } })
    else send({ 2, "nvim_command", { "qa!" } }) end
  elseif not exited then
    job:kill(9)
  end
  local status = job:wait(5000)
  if not ready then problem = ("超时（30 秒，%s），mode=%s v:errmsg=%s\n%s"):format(
    stage, vim.inspect(evidence[2]), vim.inspect(evidence[3]), dump()) end
  if not result and not problem then problem = "子进程提前退出" end
  if not problem and not result[1] then problem = result[2] end
  if not problem and not (resized and flushed) then problem = "未收到指定尺寸的 UI grid_resize 和 flush" end
  if not problem and status.code ~= 0 then problem = "子进程退出码 " .. status.code end
  if problem and vim.fn.filereadable(startup_log) == 1 then
    local log = vim.fn.readfile(startup_log, "", -80)
    if #log > 0 then problem = problem .. "\n启动日志：\n" .. table.concat(log, "\n") end
  end
  if problem and status.stderr and status.stderr ~= "" then problem = problem .. "\n" .. status.stderr end
  return problem
end

local count, failed = 0, 0
for _, width in ipairs({ 80, 140 }) do
  for _, case in ipairs(selected) do
    count = count + 1
    local dir = box .. "/c" .. count
    local root = prepare(dir)
    local problem
    local phases = case.phases or (case.restart and { "run", "restart" } or { "run" })
    for _, phase in ipairs(phases) do
      problem = run(case, width, dir, root, phase)
      if problem then
        problem = phase .. "：" .. problem
        break
      end
    end
    io.stdout:write(("%s %3d 列 | %s（%s）\n"):format(problem and "FAIL" or "PASS", width, case.label, case.id))
    io.stdout:flush()
    if problem then failed = failed + 1; io.stderr:write(problem .. "\n") end
  end
end
print(("%s：%d/%d 通过"):format(mode == "self-test" and "UI 自检" or "默认入口验收", count - failed, count))
if failed > 0 then os.exit(1) end
