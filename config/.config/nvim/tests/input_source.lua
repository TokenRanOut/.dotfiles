-- Run on macOS: nvim -u NONE -i NONE -n -l tests/input_source.lua
local script = assert(vim.uv.fs_realpath(debug.getinfo(1, "S").source:sub(2)))
local config = vim.fs.dirname(vim.fs.dirname(script))
local original, remembered, english = "fixture.initial", "fixture.user-choice", "com.apple.keylayout.ABC"
local box = vim.fn.tempname()
local job

local function write(name, lines)
  assert(vim.fn.writefile(lines, box .. "/" .. name) == 0)
end

local function suite()
  assert(vim.fn.has("mac") == 1, "requires macOS")
  local store = vim.env.EDITOR_TEST_PLUGIN_STORE or vim.fn.stdpath("data") .. "/lazy"
  local snacks = assert(vim.uv.fs_realpath(store .. "/snacks.nvim"), "requires local snacks.nvim")
  assert(vim.fn.mkdir(box, "p") == 1)
  box = assert(vim.uv.fs_realpath(box))
  write("source", { original })
  write("calls", {})
  write("macism", {
    "#!/bin/sh", 'echo "call:$*" >> "$BOX/calls"',
    'case $# in 0) /bin/cat "$BOX/source";; 1) echo "$1" > "$BOX/source";; *) exit 2;; esac',
  })
  assert(vim.uv.fs_chmod(box .. "/macism", 493))
  write("init.lua", {
    'assert(vim.fn.exepath("macism") == vim.env.BOX .. "/macism")',
    "vim.opt.runtimepath:prepend(vim.env.TEST_CONFIG)",
    'require("editor.input_source").setup()',
  })
  local env = {
    HOME = box, PATH = box .. ":/usr/bin:/bin", BOX = box, SHELL = "/bin/sh", TEST_CONFIG = config,
    TEST_SNACKS = snacks, XDG_CONFIG_HOME = box, XDG_DATA_HOME = box, XDG_STATE_HOME = box, XDG_CACHE_HOME = box,
  }
  local argv = { vim.v.progpath, "-u", box .. "/init.lua", "-i", "NONE", "-n", "--noplugin" }
  local headless = vim.list_extend(vim.deepcopy(argv), {
    "--headless", "+autocmd VimEnter * call feedkeys(\"iabc\\<Esc>:qa!\\<CR>\", 't')",
  })
  local result = vim.system(headless, { env = env, cwd = box, text = true }):wait(5000)
  assert(result.code == 0 and not result.stderr:match("E%d+:"), vim.inspect(result))
  assert(#vim.fn.readfile(box .. "/calls") == 0, "headless called macism")

  job = vim.fn.jobstart(vim.list_extend(argv, { "--embed" }), { rpc = true, env = env, cwd = box })
  assert(job > 0)
  local function rpc(method, ...) return vim.rpcrequest(job, method, ...) end
  local function lua(code) return rpc("nvim_exec_lua", code, {}) end
  local function check(label, mode, source, extra)
    local actual
    local ok = vim.wait(4000, function()
      actual = { lua("return vim.fn.mode()"), vim.fn.readfile(box .. "/source")[1] }
      return actual[1] == mode and actual[2] == source and (not extra or lua(extra))
    end, 20)
    assert(ok, ("%s: expected %s/%s, got %s\n%s"):format(label, mode, source, vim.inspect(actual),
      lua('return vim.fn.execute("messages")')))
  end
  local function keys(input, mode, source, extra)
    assert(rpc("nvim_input", input) == #input)
    check(input, mode, source, extra)
  end
  rpc("nvim_ui_attach", 100, 32, { rgb = true })
  check("startup", "n", english)
  lua([[
    vim.g.mapleader = " "
    vim.opt.runtimepath:prepend(vim.env.TEST_SNACKS)
    local picker = require("editor.reading.picker")
    local opts = picker.options()
    require("snacks").setup(opts)
    local open = picker.open
    picker.open = function(source, ...)
      if source ~= "lsp_workspace_symbols" then return open(source, ...) end
      vim.cmd("hide enew")
      vim.b.editor_symbol_input = opts.picker.sources[source].win.input.b.editor_symbol_input
      vim.cmd.startinsert()
    end
    require("editor.reading.analysis_results").available = function() return true end
    require("editor.features.reading").setup()
  ]])
  keys("i", "i", original)
  write("source", { remembered }) -- Simulate a manual input-source change during Insert.
  keys("word<Esc>", "n", english)
  keys("ciw", "i", remembered)
  keys("<Esc>", "n", english)
  keys(":", "c", english, [[return vim.fn.getcmdtype() == ":"]])
  keys("<Esc>", "n", english)
  keys("/", "c", remembered, [[return vim.fn.getcmdtype() == "/"]])
  keys("<Esc>", "n", english)
  keys(" /", "i", remembered, [[return vim.bo.filetype == "snacks_picker_input"]])
  keys("<Esc>", "n", english)
  keys(" s", "i", english, [[return vim.b.editor_symbol_input == true]])
  keys("<Esc>", "n", english)
  lua("vim.g.editor_auto_input_source = false")
  local before = #vim.fn.readfile(box .. "/calls")
  write("source", { remembered })
  keys("i", "i", remembered)
  keys("<Esc>", "n", remembered)
  assert(#vim.fn.readfile(box .. "/calls") == before, "disabled mode called macism")
  lua("vim.g.editor_auto_input_source = true; vim.cmd.enew()")
  keys("i", "i", remembered)
  keys("<Esc>", "n", english)
  rpc("nvim_input", ":qa!<CR>")
  assert(vim.fn.jobwait({ job }, 5000)[1] == 0, "UI exit failed")
  job = nil
  assert(vim.fn.readfile(box .. "/source")[1] == original, "exit should restore initial source")
end

local ok, err = xpcall(suite, debug.traceback)
if job and job > 0 then vim.fn.jobstop(job); vim.fn.jobwait({ job }, 2000) end
vim.fn.delete(box, "rf")
assert(ok, err)
print("input_source: UI modes, pickers, exit restoration and headless isolation passed")
