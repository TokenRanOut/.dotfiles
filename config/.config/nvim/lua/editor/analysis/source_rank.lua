local M = {}
local dependency_dirs = { node_modules = true, vendor = true, [".venv"] = true, ["site-packages"] = true }

-- Source files, project tests and dependency locations use ranks 1, 2 and 3.
function M.rank(root, uri)
  if not root or not vim.startswith(uri, "file:") then return 3 end
  root = vim.uv.fs_realpath(root) or vim.fs.normalize(root)
  local path = vim.uri_to_fname(uri)
  local relative = vim.fs.relpath(root, vim.uv.fs_realpath(path) or vim.fs.normalize(path))
  if not relative then return 3 end
  for dir in relative:gmatch("([^/]+)/") do
    if dependency_dirs[dir] then return 3 end
  end
  path = "/" .. relative:lower()
  local test = path:match("/tests?/") or path:match("/__tests__/") or path:match("/specs?/")
    or path:match("/src/[^/]*test[^/]*/") or path:match("[._]test%.") or path:match("[._]spec%.")
    or path:match("/test_[^/]+%.py$") or path:match("tests?%.java$") or path:match("tests?%.kt$")
  return test and 2 or 1
end

function M.for_query(root)
  local ranks = {}
  return function(uri)
    if not ranks[uri] then ranks[uri] = M.rank(root, uri) end
    return ranks[uri]
  end
end

return M
