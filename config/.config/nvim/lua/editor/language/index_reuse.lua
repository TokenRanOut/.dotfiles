local M = {}

-- The first porcelain record describes the main worktree (or the bare repository).
function M.source(root)
  if (vim.g.editor_lsp_index_reuse or "auto") ~= "auto" then return end
  root = vim.uv.fs_realpath(root)
  local tree = root and vim.fs.root(root, ".git")
  if not tree or vim.fn.executable("git") ~= 1 then return end

  local result = vim.system({ "git", "-C", tree, "worktree", "list", "--porcelain", "-z" }):wait(1500)
  if result.code ~= 0 then return end
  local record = result.stdout:match("^(.-)%z%z")
  if not record or record:match("%zbare$") then return end
  local path = record:match("^worktree ([^%z]+)")
  local main = path and vim.uv.fs_realpath(path)
  if not main or main == tree then return end

  local relative = vim.fs.relpath(tree, root)
  local candidate = relative and vim.uv.fs_realpath(vim.fs.joinpath(main, relative))
  if candidate and vim.fn.isdirectory(candidate) == 1 and vim.fs.root(candidate, ".git") == main then
    return candidate
  end
end

return M
