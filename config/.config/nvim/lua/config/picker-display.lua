local M = {}

function M.project_root()
  local project = package.loaded.project
  if project then
    local cwd = vim.fn.getcwd()
    for _, entry in ipairs(project.get_recent_projects()) do
      if entry.path == cwd then
        return cwd
      end
    end
  end
  return vim.fs.root(0, ".git")
    or vim.fs.root(0, { "pom.xml", "settings.gradle", "settings.gradle.kts", "build.gradle", "build.gradle.kts" })
    or vim.fn.getcwd()
end

function M.classify(filename, root)
  local path = "/" .. filename:gsub("\\", "/"):gsub("^/+", "")
  if path:match("^/%a[%w+.-]*:") and not path:match("^/file:") then
    return "External"
  end
  if path:find("/node_modules/", 1, true) or path:find("/.m2/", 1, true)
    or path:find("/.gradle/caches/", 1, true) then
    return "External"
  end
  if root and filename:sub(1, 1) == "/" and filename ~= root
    and filename:sub(1, #root + 1) ~= root .. "/" then
    return "External"
  end
  if path:match("/src/test/") or path:match("/src/testFixtures/") or path:match("/src/[^/]*Test/")
    or path:match("/test/") or path:match("/tests/") or path:match("/__tests__/")
    or path:match("[._]test%.[^/]+$") or path:match("%.spec%.[^/]+$")
    or path:match("/test_[^/]+%.py$") then
    return "Test"
  end
  if path:match("/src/main/resources/") then
    return "Resource"
  end
  if path:match("/src/main/") then
    return "Source"
  end
  if path:match("/resources/") or path:match("/assets/") or path:match("/static/") then
    return "Resource"
  end
  local name = path:match("([^/]+)$") or path
  if path:match("/config/") or name:match("^%.") or name == "pom.xml"
    or name:match("%.gradle$") or name:match("%.gradle%.kts$") or name:match("%.ya?ml$")
    or name:match("%.toml$") or name:match("%.properties$") or name:match("%.ini$") then
    return "Config"
  end
  if name:match("%.java$") or name:match("%.kt$")
    or name:match("%.lua$") or name:match("%.py$") or name:match("%.go$")
    or name:match("%.[cm]?[jt]sx?$") or name:match("%.rs$")
    or name:match("%.[ch]p?p?$") or name:match("%.swift$") then
    return "Source"
  end
  return "File"
end

function M.describe(filename, root)
  local path = filename:gsub("\\", "/")
  if root and path:sub(1, #root + 1) == root .. "/" then
    path = path:sub(#root + 2)
  end
  path = path:gsub("^%./", "")
  local display_path = path
  if path:match("^%a[%w+.-]*:") then
    display_path = path:match("^(.-)%?") or path
  end
  local name = display_path:match("([^/]+)$") or display_path
  local directory = display_path:match("^(.*)/[^/]+$") or "."
  local parts = vim.split(directory, "/", { trimempty = true })
  local context = directory
  if #parts > 3 then
    local module = directory:match("([^/]+)/src/") or parts[1]
    context = module .. "/.../" .. parts[#parts - 1] .. "/" .. parts[#parts]
  end
  local archive = display_path:match("([^/]+%.jar)") or display_path:match("([^/]+%.zip)")
  if archive then
    context = archive .. " · " .. (parts[#parts] or ".")
  end
  return name, context, M.classify(filename, root)
end

function M.format_path(path, opts)
  local filename = path
  if path:match("^file:") then
    filename = vim.uri_to_fname(path)
  elseif path:match("^~") then
    filename = vim.fn.expand(path)
  elseif not path:match("^/") and not path:match("^%a[%w+.-]*:") then
    filename = vim.fs.normalize((opts.cwd or vim.fn.getcwd()) .. "/" .. path)
  end
  local name, context, kind = M.describe(filename, opts.display_root or opts.cwd or vim.fn.getcwd())
  -- The original path stays searchable at the end; actions restore it losslessly.
  return string.format("\t%s\t%s\t[%s] %s\t", path, context, kind, name)
end

function M.restore_path(entry)
  local prefix, path, suffix = entry:match("^(.-)\t(.-)\t[^\t]*\t[^\t]*\t(.*)$")
  return path and (prefix .. path .. suffix) or entry
end

function M.window_options()
  return {
    height = 0.9,
    width = 0.95,
    border = "rounded",
    title_pos = "left",
    preview = {
      border = "rounded",
      hidden = false,
      layout = "flex",
      flip_columns = 160,
      horizontal = "right:45%",
      vertical = "down:45%",
      title = true,
      title_pos = "left",
      winopts = {
        number = true,
        relativenumber = false,
        statuscolumn = "",
        cursorline = true,
        foldcolumn = "0",
        list = false,
        wrap = false,
      },
    },
  }
end

function M.entry_options()
  return {
    formatter = "source_path",
    file_icons = false,
    fzf_opts = {
      ["--delimiter"] = "\\t",
      ["--with-nth"] = "1,4,3,5..,2",
      ["--nth"] = "..",
      ["--tabstop"] = "2",
      ["--no-hscroll"] = true,
    },
  }
end

return M
