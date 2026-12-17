local function highlight_references()
  local selection = vim.api.nvim_get_hl(0, { name = "Visual", link = false })
  for _, name in ipairs({ "LspReferenceText", "LspReferenceRead", "LspReferenceWrite" }) do
    vim.api.nvim_set_hl(0, name, {
      bg = selection.bg,
      ctermbg = selection.ctermbg,
      reverse = selection.reverse,
      underline = name == "LspReferenceWrite",
    })
  end
end

vim.api.nvim_create_autocmd("ColorScheme", {
  group = vim.api.nvim_create_augroup("LspReferenceHighlights", { clear = true }),
  callback = highlight_references,
})
highlight_references()

vim.diagnostic.config({
  severity_sort = true,
  float = { border = "rounded", title = " Diagnostics ", title_pos = "left", header = "", source = "if_many" },
  signs = {
    text = {
      [vim.diagnostic.severity.ERROR] = "󰅚 ",
      [vim.diagnostic.severity.WARN] = "󰀪 ",
      [vim.diagnostic.severity.INFO] = "󰋽 ",
      [vim.diagnostic.severity.HINT] = "󰌶 ",
    },
  },
  underline = true,
  update_in_insert = false,
  virtual_text = false,
  jump = {
    on_jump = function(diagnostic)
      if diagnostic then require("config.navigation").center() end
    end,
  },
})

vim.api.nvim_create_autocmd("LspAttach", {
  callback = function(event)
    local client = vim.lsp.get_client_by_id(event.data.client_id)
    if not client then
      return
    end

    if client:supports_method("textDocument/documentHighlight", event.buf) then
      local group = vim.api.nvim_create_augroup("LspDocumentHighlight" .. event.buf, { clear = true })
      vim.api.nvim_create_autocmd("CursorHold", {
        group = group,
        buffer = event.buf,
        callback = vim.lsp.buf.document_highlight,
      })
      vim.api.nvim_create_autocmd({ "CursorMoved", "InsertEnter", "BufLeave" }, {
        group = group,
        buffer = event.buf,
        callback = vim.lsp.buf.clear_references,
      })
    end

    local map = function(keys, action, description, method)
      if method and not client:supports_method(method, event.buf) then
        return
      end
      vim.keymap.set("n", keys, action, { buffer = event.buf, desc = description })
    end

    map("gd", function() require("fzf-lua").lsp_definitions() end, "Go to definition", "textDocument/definition")
    map("gD", function() require("fzf-lua").lsp_declarations() end, "Go to declaration", "textDocument/declaration")
    map("gi", function() require("fzf-lua").lsp_implementations() end, "Go to implementation", "textDocument/implementation")
    map("gy", function() require("fzf-lua").lsp_typedefs() end, "Go to type definition", "textDocument/typeDefinition")
    map("gS", function() require("fzf-lua").lsp_type_super() end, "Go to supertype", "textDocument/prepareTypeHierarchy")
    map("<leader>cs", function() require("fzf-lua").lsp_type_sub() end, "Find subtypes", "textDocument/prepareTypeHierarchy")
    map("<leader>co", function() require("fzf-lua").lsp_outgoing_calls() end, "Outgoing calls", "textDocument/prepareCallHierarchy")
    map("gC", function()
      require("config.incoming-calls").open()
    end, "Incoming calls (with preview)", "textDocument/prepareCallHierarchy")
    map("K", vim.lsp.buf.hover, "Hover documentation", "textDocument/hover")
    map("<leader>ca", vim.lsp.buf.code_action, "Code action", "textDocument/codeAction")
    map("<leader>cd", vim.diagnostic.open_float, "Line diagnostics")
    map("<leader>cf", function()
      vim.lsp.buf.format({ async = true })
    end, "Format buffer", "textDocument/formatting")
    map("<leader>cr", vim.lsp.buf.rename, "Rename symbol", "textDocument/rename")
    map("[d", function()
      vim.diagnostic.jump({ count = -1, float = true })
    end, "Previous diagnostic")
    map("]d", function()
      vim.diagnostic.jump({ count = 1, float = true })
    end, "Next diagnostic")
    map("<leader>th", function()
      local enabled = vim.lsp.inlay_hint.is_enabled({ bufnr = event.buf })
      vim.lsp.inlay_hint.enable(not enabled, { bufnr = event.buf })
    end, "Toggle inlay hints", "textDocument/inlayHint")
  end,
})
