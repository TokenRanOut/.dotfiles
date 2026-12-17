local M = {}
local text = require("editor.i18n").text

local function failed_items(client, adapter, results)
  local tree = client:get_position(nil, { adapter = adapter })
  local items, files, with_tests = {}, {}, {}
  for id, result in pairs(results) do
    local node = result.status == "failed" and tree and tree:get_key(id)
    if node then
      local pos = node:data()
      local range = pos.range or { 0, 0 }
      if pos.type == "test" then
        with_tests[pos.path] = true
        local errors = result.errors and #result.errors > 0 and result.errors or { {} }
        for _, err in ipairs(errors) do
          items[#items + 1] = { filename = pos.path, lnum = (err.line or range[1]) + 1, col = range[2] + 1,
            type = "E", text = err.message and (pos.name .. ": " .. err.message) or pos.name }
        end
      elseif pos.type == "file" then
        local err = (result.errors or {})[1] or {}
        files[pos.path] = { filename = pos.path, lnum = (err.line or 0) + 1, type = "E", text = err.message or pos.name }
      end
    end
  end
  for file, item in pairs(files) do
    if not with_tests[file] then items[#items + 1] = item end
  end
  return items
end

local function project_tests(client)
  local nio = require("nio")
  client.listeners.results = function(adapter, results, partial)
    if partial or not vim.iter(results):any(function(_, result) return result.status == "failed" end) then return end
    local items = failed_items(client, adapter, results)
    nio.scheduler()
    require("editor.tools.test_results").report("neotest", items)
  end
  return {
    failed_results = nio.create(function(on_results)
      local items = {}
      for _, adapter in ipairs(client:get_adapters()) do
        vim.list_extend(items, failed_items(client, adapter, client:get_results(adapter)))
      end
      nio.scheduler()
      on_results(items)
    end, 1),
    run = nio.create(function(launch, scope, debugging, name, on_start)
      local root, file = launch.cwd, launch.file
      local args = { cwd = root, strategy = debugging and "dap" or nil }
      if scope == "file" then
        args[1] = file
      elseif scope == "cursor" then
        local tree, adapter = client:get_nearest(file, launch.row, {})
        if tree then args[1], args.adapter = tree:data().id, adapter end
      else
        -- Select the matching language adapter in mixed-language projects.
        for _, id in ipairs(client:get_adapters()) do
          if vim.startswith(id, name .. ":") then
            local opts = { adapter = id }
            local tree = client:get_position(nil, opts)
            local suite = tree and tree:data().path
            if client:get_position(root, opts) then
              args[1], args.adapter = root, id
              break
            elseif suite and vim.fs.relpath(root, suite) and vim.fs.relpath(suite, file) then
              args[1], args.adapter = suite, id
              break
            end
          end
        end
      end
      if args[1] then
        if on_start then on_start(vim.deepcopy(args)) end
        return require("neotest").run.run(args)
      end
      vim.notify(text("No tests found in this scope", "当前范围没有找到测试用例"))
    end, 5),
  }
end

local function python_adapter()
  local create = require("neotest-python")
  local python = require("editor.integrations.tools_adapters").python
  local adapter = create({ python = python })
  local build_spec = adapter.build_spec
  adapter.build_spec = function(args)
    if args.strategy ~= "dap" or not args.cwd then return build_spec(args) end
    -- Pin runner detection and the debuggee to the same project as debugpy.
    local scoped = create({ python = assert(python(args.cwd), "Python debugging requires a project interpreter") })
    local spec = scoped.build_spec(args)
    spec.strategy.cwd = args.cwd
    return spec
  end
  return adapter
end

function M.setup()
  -- Neotest normally enters a temporary full-screen float to size even a hidden output terminal.
  require("neotest.lib").ui.open_term = function(buf, opts) return require("nio").api.nvim_open_term(buf, opts or {}) end
  require("neotest").setup({
    adapters = {
      require("neotest-golang")({
        runner = "go",
        go_test_args = { "-v", "-count=1" },
        dap_mode = "manual",
        dap_manual_config = function()
          return { name = "Go test", type = "go", request = "launch", mode = "test", outputMode = "remote" }
        end,
      }),
      python_adapter(),
    },
    consumers = { overseer = require("neotest.consumers.overseer"), editor_project = project_tests },
    discovery = { filter_dir = function(name) return name ~= ".venv" and name ~= "venv" end },
    summary = { open = "botright 10split", animated = false, follow = false, expand_errors = false },
    output = { open_on_run = false },
    output_panel = { open = "botright 10split" },
    quickfix = { enabled = false },
  })
end

function M.start(launch, scope, debugging, name, on_start)
  return require("neotest").editor_project.run(launch, scope, debugging, name, on_start)
end

function M.rerun(args)
  return require("neotest").run.run(vim.deepcopy(args))
end

function M.stop(id, adapter)
  require("neotest").run.stop({ id, adapter = adapter, interactive = id == nil })
end

function M.failed_results(on_results)
  local neotest = package.loaded.neotest
  if neotest and neotest.editor_project then return neotest.editor_project.failed_results(on_results) end
  return on_results({})
end

return M
