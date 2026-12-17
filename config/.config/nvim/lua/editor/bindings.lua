local M = {}

local function register(lhs, en, zh, rhs, opts)
  local spec = vim.tbl_extend("force", {}, opts or {}, {
    en = en, zh = zh, keys = lhs,
    run = type(rhs) == "function" and (lhs and function() return rhs() end or rhs) or nil,
    rhs = type(rhs) == "string" and rhs or nil,
  })
  spec.id = spec.id or ("editor." .. en:lower():gsub("[^%w]+", "."):gsub("%.$", ""))
  return require("editor.actions").register(spec)
end

function M.map(lhs, en, zh, rhs, opts)
  return register(lhs, en, zh, rhs, opts)
end

function M.action(en, zh, rhs, opts)
  return register(nil, en, zh, rhs, opts)
end

function M.setup()
  require("editor.actions").setup()
end

return M
