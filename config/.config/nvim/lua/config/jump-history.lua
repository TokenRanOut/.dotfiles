local M = {}
local display = require("config.picker-display")

function M.open()
  local jumps, position = unpack(vim.fn.getjumplist())
  local root = display.project_root()
  local entries = {}
  for index = #jumps, 1, -1 do
    local jump = jumps[index]
    local filename = vim.api.nvim_buf_is_valid(jump.bufnr) and vim.api.nvim_buf_get_name(jump.bufnr) or ""
    if filename ~= "" then
      local name, context, kind = display.describe(filename, root)
      local distance = position - index + 1
      entries[#entries + 1] = string.format("%s:%d:%d:\t%d\t[%s] %s:%d:%d\t%s",
        filename, jump.lnum, jump.col + 1, distance, kind, name, jump.lnum, jump.col + 1, context)
    end
  end

  if #entries == 0 then
    vim.notify("No jump history", vim.log.levels.INFO)
    return
  end

  local fzf = require("fzf-lua")
  local after_jump = require("config.navigation").after_jump
  fzf.fzf_exec(entries, {
    prompt = "Jump history> ",
    previewer = "builtin",
    winopts = display.window_options(),
    fzf_opts = {
      ["--delimiter"] = "\\t",
      ["--with-nth"] = "2..,1",
      ["--nth"] = "..",
      ["--no-sort"] = true,
      ["--no-hscroll"] = true,
      ["--tabstop"] = "2",
    },
    actions = {
      ["enter"] = after_jump(function(selected)
        local distance = tonumber(selected[1]:match("^[^\t]*\t(-?%d+)\t"))
        if distance and distance ~= 0 then
          local key = distance > 0 and "<C-o>" or "<C-i>"
          local motion = vim.api.nvim_replace_termcodes(key, true, false, true)
          vim.cmd.normal({ tostring(math.abs(distance)) .. motion, bang = true })
        end
      end),
      ["ctrl-s"] = after_jump(fzf.actions.file_split),
      ["ctrl-v"] = after_jump(fzf.actions.file_vsplit),
      ["ctrl-t"] = after_jump(fzf.actions.file_tabedit),
    },
  })
end

return M
