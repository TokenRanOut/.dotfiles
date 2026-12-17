return {
  {
    "nvim-treesitter/nvim-treesitter",
    lazy = false,
    build = ":TSUpdate",
    config = function()
      local treesitter = require("nvim-treesitter")
      treesitter.setup()
      treesitter.install({
        "java", "kotlin", "lua", "vim", "vimdoc", "query", "json", "yaml", "xml", "bash",
        "markdown", "markdown_inline",
      })
      local indent_filetypes = { "java", "lua", "vim", "json", "yaml", "xml", "sh" }

      vim.api.nvim_create_autocmd("FileType", {
        group = vim.api.nvim_create_augroup("TreesitterFeatures", { clear = true }),
        callback = function(event)
          if vim.bo[event.buf].buftype ~= "" then
            return
          end
          local language = vim.treesitter.language.get_lang(event.match)
          if not language or not vim.treesitter.language.add(language) then
            return
          end
          vim.treesitter.start(event.buf, language)
          if vim.treesitter.query.get(language, "folds") then
            vim.wo.foldexpr = "v:lua.vim.treesitter.foldexpr()"
            vim.wo.foldmethod = "expr"
          end
          if vim.tbl_contains(indent_filetypes, event.match) then
            vim.bo[event.buf].indentexpr = "v:lua.require'nvim-treesitter'.indentexpr()"
          end
        end,
      })
    end,
  },
}
