local M = {}

local function executable(path)
  if not path or path == "" then return end
  local resolved = vim.fn.exepath(path)
  if resolved ~= "" then return resolved end
end

function M.interpreter(root)
  root = root or require("editor.tools.context").current().cwd
  local bin = vim.fn.has("win32") == 1 and "Scripts/python.exe" or "bin/python"
  for _, home in ipairs({ vim.env.VIRTUAL_ENV or "", vim.fs.joinpath(root, ".venv"), vim.fs.joinpath(root, "venv") }) do
    if home ~= "" then
      local python = executable(vim.fs.joinpath(home, bin))
      if python then return python end
    end
  end
  return executable("python3") or executable("python")
end

function M.debug_adapter(root)
  local python = M.interpreter(root)
  local local_adapter = python and executable(vim.fs.joinpath(vim.fs.dirname(python), "debugpy-adapter"))
  return local_adapter or executable("debugpy-adapter")
end

return M
