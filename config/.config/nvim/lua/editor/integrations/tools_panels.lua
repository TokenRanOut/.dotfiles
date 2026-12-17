local M = {}
local api = vim.api
local views = require("editor.views")

local titles = {
  OverseerList = { "Task history", "任务历史" },
  OverseerOutput = { "Task output", "任务输出" },
  ["neotest-summary"] = { "Test summary", "测试摘要" },
  ["neotest-output-panel"] = { "Test output", "测试输出" },
}

function M.terminal()
  return views.toggle({ kind = "terminal", cwd = require("editor").root() })
end

function M.toggle()
  return views.toggle(nil, { hide_visible = true })
end

local function winbar(ft)
  return (" %%{v:lua.require'editor.i18n'.text('%s','%s')}"):format(unpack(titles[ft]))
end

function M.setup()
  views.setup()
  local group = api.nvim_create_augroup("EditorToolPanels", { clear = true })
  local function title_window(ev)
    local ft = vim.bo[ev.buf].filetype
    if not titles[ft] then return end
    for _, win in ipairs(vim.fn.win_findbuf(ev.buf)) do
      vim.wo[win][0].winbar = winbar(ft)
    end
  end
  api.nvim_create_autocmd("FileType", {
    group = group, pattern = { "OverseerList", "OverseerOutput", "neotest-summary", "neotest-output-panel" }, callback = title_window,
  })
  api.nvim_create_autocmd("BufWinEnter", { group = group, callback = title_window })
  api.nvim_create_autocmd("FileType", {
    group = group, pattern = { "OverseerList", "OverseerOutput", "neotest-summary", "neotest-output-panel", "dap-view" },
    callback = function(ev)
      local buf = ev.buf
      local actions = require("editor.actions")
      if actions.entries(buf, "n")["tools.panel.hide"] then return end
      local keys = { "<leader>wh" }
      -- Overseer installs its own q after FileType. Leave editable and interactive buffers alone.
      local bo = vim.bo[buf]
      if bo.filetype ~= "OverseerList" and not bo.modifiable
        and (bo.buftype == "nofile" or bo.filetype == "neotest-output-panel" and bo.buftype == "terminal")
        and api.nvim_buf_call(buf, function() return vim.fn.mapcheck("q", "n") == "" end) then
        keys[#keys + 1] = "q"
      end
      actions.register({
        id = "tools.panel.hide", keys = keys, buffer = buf, en = "Hide panel", zh = "隐藏面板",
        run = function()
          if api.nvim_win_get_config(0).relative ~= "" then vim.cmd.close() else views.hide() end
        end,
      })
    end,
  })
  api.nvim_create_autocmd("User", { group = group, pattern = "EditorLanguageChanged", command = "redrawstatus!" })
end

return M
