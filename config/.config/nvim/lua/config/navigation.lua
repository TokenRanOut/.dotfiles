local M = {}

function M.center()
  if vim.bo.buftype == "" and vim.api.nvim_win_get_config(0).relative == "" then
    vim.cmd.normal({ "zz", bang = true })
  end
end

function M.after_jump(action)
  return function(...)
    action(...)
    M.center()
  end
end

function M.setup()
  -- Center LSP navigation without moving non-focused document previews.
  local show_document = vim.lsp.util.show_document
  vim.lsp.util.show_document = function(location, encoding, opts)
    local success = show_document(location, encoding, opts)
    if success and (not opts or opts.focus ~= false) then
      M.center()
    end
    return success
  end

  for keys, description in pairs({
    ["<C-o>"] = "Jump back",
    ["<C-i>"] = "Jump forward",
    n = "Next search match",
    N = "Previous search match",
    ["*"] = "Search word forward",
    ["#"] = "Search word backward",
    ["g*"] = "Search partial word forward",
    ["g#"] = "Search partial word backward",
  }) do
    vim.keymap.set("n", keys, keys .. "zz", { desc = description })
  end

  local location_commands = {
    cfirst = true, clast = true, cnext = true, cprevious = true, cc = true,
    cnfile = true, cpfile = true,
    lfirst = true, llast = true, lnext = true, lprevious = true, ll = true,
    lnfile = true, lpfile = true,
  }
  vim.api.nvim_create_autocmd("CmdlineLeave", {
    callback = function(event)
      if vim.v.event.abort then return end
      local search = event.match == "/" or event.match == "?"
      local location = false
      if event.match == ":" then
        local ok, command = pcall(vim.api.nvim_parse_cmd, vim.fn.getcmdline(), {})
        location = ok and location_commands[command.cmd]
      end
      if search or location then vim.schedule(M.center) end
    end,
  })

  vim.api.nvim_create_autocmd("FileType", {
    pattern = "qf",
    callback = function(event)
      vim.keymap.set("n", "<CR>", "<CR>zz", { buffer = event.buf, desc = "Open location" })
    end,
  })
end

return M
