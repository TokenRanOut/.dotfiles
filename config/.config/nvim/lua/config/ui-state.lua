local M = {}
local toggles = {}
local path = vim.fn.stdpath("state") .. "/ui.json"
local values = {}

if vim.fn.filereadable(path) == 1 then
  local ok, saved = pcall(function()
    return vim.json.decode(table.concat(vim.fn.readfile(path), "\n"))
  end)
  if ok and type(saved) == "table" then
    values = saved
  else
    vim.notify("Unable to read UI preferences; using defaults", vim.log.levels.WARN)
  end
end

function M.get(name)
  local definition = toggles[name]
  local value = values[name]
  if definition and type(value) ~= "boolean" then
    return definition.default
  end
  return value
end

function M.save(name, value)
  local updated = vim.tbl_extend("force", values, { [name] = value })
  local temporary = path .. "." .. vim.fn.getpid() .. ".tmp"
  local ok, err = pcall(function()
    vim.fn.mkdir(vim.fn.fnamemodify(path, ":h"), "p")
    assert(vim.fn.writefile({ vim.json.encode(updated) }, temporary) == 0)
    assert(vim.uv.fs_rename(temporary, path))
  end)
  if not ok then
    vim.fn.delete(temporary)
    vim.notify("Unable to save UI preferences: " .. tostring(err), vim.log.levels.ERROR)
    return false
  end
  values = updated
  return true
end

function M.toggle(name, definition)
  toggles[name] = definition
  return {
    definition.key,
    function()
      local enabled = not M.get(name)
      definition.apply(enabled)
      M.save(name, enabled)
    end,
    desc = definition.desc,
  }
end

return M
