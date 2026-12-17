local function write(path, lines)
  assert(vim.fn.writefile(lines, path) == 0, "无法写入临时文件：" .. path)
end

return function(root)
  for _, dir in ipairs({ "east", "west" }) do
    assert(vim.fn.mkdir(root .. "/" .. dir, "p") == 1)
  end
  local anchor = {}
  for i = 1, 180 do
    anchor[i] = ("anchor %03d %s"):format(i, ("0123456789"):rep(32))
  end
  write(root .. "/anchor.txt", anchor)
  write(root .. "/package.json", { '{"name":"editor-acceptance","private":true}' })
  write(root .. "/same-note.md", { "A similarly named file" })
  write(root .. "/probe.lua", { "local value = 42", "return value" })

  for _, dir in ipairs({ "east", "west" }) do
    local lines = {}
    for i = 1, 60 do lines[i] = ("%s fixture line %02d"):format(dir, i) end
    lines[11] = "word: PickerToken " .. dir
    lines[dir == "east" and 13 or 24] = "hit: A.[x]+ " .. dir
    lines[29] = "miss: A0xxx " .. dir
    write(root .. "/" .. dir .. "/same.txt", lines)
  end
end
