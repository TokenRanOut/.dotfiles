local M = {}
local text = require("editor.i18n").text
local ui = require("editor.integrations.workspace_ui")
local buffers = require("editor.workspace.buffers")

function M.options()
  local dir = vim.fs.joinpath(vim.fn.stdpath("state"), "editor", "auto-session")
  local prepare, restore = buffers.session_hooks()
  return {
    root_dir = vim.fs.joinpath(dir, "sessions"), suppressed_dirs = { "~/", "/" },
    args_allow_single_directory = true,
    args_allow_files_auto_save = function()
      return vim.v.this_session ~= "" or not require("auto-session").session_exists_for_cwd()
    end,
    close_unsupported_windows = false, close_filetypes_on_save = {}, auto_delete_empty_sessions = false,
    bypass_save_filetypes = ui.tool_filetypes,
    pre_save_cmds = { buffers.session_ready, prepare }, post_save_cmds = { restore },
    pre_restore_cmds = { buffers.saved }, preserve_buffer_on_restore = buffers.preserve,
    legacy_cmds = false, session_lens = {
      picker = "snacks", session_control = { control_dir = vim.fs.joinpath(dir, "control") .. "/" },
    },
  }
end

function M.setup()
  buffers.mark_placeholder()
  vim.api.nvim_create_autocmd("QuitPre", {
    group = vim.api.nvim_create_augroup("EditorWorkspaceSession", { clear = true }),
    callback = function()
      local companions = buffers.exit_companions()
      if companions and not require("editor.tools.debug").available("session")
        and #require("editor.integrations.tools_tasks").list(true) == 0 then
        -- Let :quit decide whether to exit, including native write prompts.
        for _, win in ipairs(companions) do
          if vim.api.nvim_win_is_valid(win) then vim.api.nvim_win_close(win, false) end
        end
        return
      end
      local documents = buffers.document_windows()
      -- Keep the last document layout before a remaining tool window becomes the exit window.
      if #documents == 1 and documents[1] == vim.api.nvim_get_current_win() and #vim.api.nvim_list_wins() > 1 then
        M.save(true)
      end
    end,
  })
end

function M.save(automatic)
  if automatic then return require("auto-session").auto_save_session() end
  vim.cmd.AutoSession("save")
end

function M.restore()
  local session = require("auto-session")
  local exists = session.session_exists_for_cwd()
  local ok, restored = pcall(session.restore_session, nil, { show_message = false })
  if not ok then return "failed", restored end
  if restored then return "restored" end
  return exists and "failed" or "missing"
end

function M.search_sessions()
  vim.cmd.AutoSession("search")
end

function M.discover()
  local opts = ui.picker_options("Discover projects", "发现项目")
  opts.dev = vim.g.editor_project_dirs
  opts.recent = false
  opts.matcher = { frecency = false }
  opts.confirm = function(picker, item)
    picker:close()
    if item then vim.schedule(function() require("editor.workspace").open(item.file) end) end
  end
  Snacks.picker.projects(opts)
end

function M.open_directory()
  vim.ui.input({ prompt = text("Open project directory", "打开项目目录"), completion = "dir",
    default = require("editor.workspace").current().session_directory }, function(path)
    if path and path ~= "" then require("editor.workspace").open(path) end
  end)
end

return M
