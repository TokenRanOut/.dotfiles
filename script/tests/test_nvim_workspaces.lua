-- Run with -u NONE -i NONE and WORKSPACE_TEST_DIR set to an isolated directory.
local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h:h")
local dir = assert(vim.env.WORKSPACE_TEST_DIR)
vim.opt.swapfile = false
vim.opt.undofile = false
vim.opt.rtp:append(root .. "/config/.config/nvim")
local plugin_root = vim.env.HOME .. "/.local/share/nvim/lazy/"
vim.opt.rtp:append(plugin_root .. "project.nvim")
vim.opt.rtp:append(plugin_root .. "fzf-lua")
vim.fn.mkdir(vim.fn.stdpath("data"), "p")
vim.fn.mkdir(dir .. "/a", "p")
vim.fn.mkdir(dir .. "/b", "p")
local workspace = require("config.workspace")
local results = {}
local notifications = {}
local original_confirm, original_notify = vim.fn.confirm, vim.notify
local function passed(label) results[#results + 1] = label end

local function main()
  vim.notify = function(message) notifications[#notifications + 1] = tostring(message) end
  vim.fn.writefile({ "original" }, dir .. "/a/test.txt")
  vim.cmd.edit(dir .. "/a/test.txt")
  local buffer = vim.api.nvim_get_current_buf()
  assert(workspace.confirm_switch())
  vim.api.nvim_buf_set_lines(buffer, 0, -1, false, { "modified" })
  vim.fn.confirm = function() return 2 end
  assert(not workspace.confirm_switch() and vim.bo.modified)
  assert(vim.fn.readfile(dir .. "/a/test.txt")[1] == "original")
  passed("Cancel preserves unsaved contents and disk")
  local switches = 0
  vim.api.nvim_create_user_command("WorkspaceProbe", function() switches = switches + 1 end, {})
  workspace.open("WorkspaceProbe")
  assert(switches == 0)
  passed("Cancelled switch never invokes the project or session command")
  vim.fn.confirm = function() return 1 end
  workspace.open("WorkspaceProbe")
  assert(switches == 1 and not vim.bo.modified)
  assert(vim.fn.readfile(dir .. "/a/test.txt")[1] == "modified")
  passed("Save all writes changes before invoking the switch")
  vim.api.nvim_buf_set_lines(buffer, 0, -1, false, { "cannot save" })
  vim.bo.readonly = true
  workspace.open("WorkspaceProbe")
  assert(switches == 1 and vim.bo.modified)
  assert(vim.fn.readfile(dir .. "/a/test.txt")[1] == "modified")
  vim.bo.readonly = false
  vim.cmd("edit!")
  passed("Write failures abort switching and preserve unsaved contents")

  vim.cmd.enew()
  vim.api.nvim_buf_set_lines(0, 0, -1, false, { "unnamed" })
  assert(not workspace.confirm_switch())
  vim.cmd("bwipeout!")
  vim.cmd.edit(dir .. "/a/test.txt")
  vim.bo.buftype = "acwrite"
  vim.bo.modified = true
  assert(not workspace.confirm_switch())
  assert(vim.fn.readfile(dir .. "/a/test.txt")[1] == "modified")
  vim.bo.modified = false
  vim.bo.buftype = ""
  passed("Unnamed and modified special buffers block switching without writing")

  local specs = dofile(root .. "/config/.config/nvim/lua/plugins/projects.lua")
  specs[1].config(nil, specs[1].opts)
  vim.cmd("runtime plugin/project.lua")
  vim.cmd.cd(dir .. "/a")
  workspace.record_project()
  vim.cmd.cd(dir .. "/b")
  workspace.record_project()
  assert(#require("project").get_recent_projects() == 2)
  workspace.record_project()
  assert(#require("project").get_recent_projects() == 2)
  local current_root = require("config.picker-display").project_root()
  assert(current_root == dir .. "/b")
  vim.cmd.edit(dir .. "/a/test.txt")
  assert(vim.fn.getcwd() == dir .. "/b")
  assert(require("config.picker-display").project_root() == dir .. "/b")
  passed("Project history records directories; external files do not change search scope")
  assert(vim.fn.exists(":Project") == 2)
  local original_select = vim.ui.select
  vim.ui.select = function(entries, options, callback)
    for _, entry in ipairs(entries) do
      assert(options.format_item(entry) == entry.path)
      if entry.path == dir .. "/a" then callback(entry); return end
    end
    error("Target project missing from history")
  end
  workspace.projects()
  vim.ui.select = original_select
  assert(vim.fn.getcwd() == dir .. "/a")
  assert(#require("project").get_recent_projects() == 2)
  passed("Recent project selection switches directory without duplicating history")

  vim.cmd.edit(dir .. "/a/test.txt")
  local source = vim.api.nvim_get_current_buf()
  local tab, window = vim.api.nvim_get_current_tabpage(), vim.api.nvim_get_current_win()
  vim.cmd("tab split")
  vim.t.git_diff = true
  vim.cmd("diffthis")
  vim.cmd("vsplit")
  vim.cmd("diffthis")
  workspace.close_git_diff()
  assert(#vim.api.nvim_list_tabpages() == 1)
  assert(vim.api.nvim_get_current_tabpage() == tab and vim.api.nvim_get_current_win() == window)
  assert(vim.api.nvim_get_current_buf() == source and not vim.wo.diff)
  passed("Session preparation closes temporary Git diff tabs and preserves the original window")
  workspace.start_empty(true)
  assert(vim.api.nvim_get_current_buf() == source)
  workspace.start_empty(false)
  assert(#vim.api.nvim_tabpage_list_wins(0) == 1 and vim.api.nvim_buf_get_name(0) == "")
  assert(not vim.api.nvim_buf_is_valid(source))
  passed("New workspaces start empty; startup without a session does not clear files")
end

local ok, err = xpcall(main, debug.traceback)
vim.fn.confirm, vim.notify = original_confirm, original_notify
vim.fn.writefile({ vim.json.encode({ passed = results, error = not ok and err or nil, notifications = notifications }) }, dir .. "/unit-results.json")
if not ok then print(err); vim.cmd("cquit 1") end
print("PASS: " .. #results .. " workspace checks")
vim.cmd("qa!")
