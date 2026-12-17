-- Minimal DAP peer for launch arguments and termination events.
local seq = 0
local function send(packet)
  seq = seq + 1
  packet.seq = seq
  local body = vim.json.encode(packet)
  io.stdout:write(("Content-Length: %d\r\n\r\n"):format(#body), body)
  io.stdout:flush()
end

while true do
  local size
  while true do
    local line = io.stdin:read("*l")
    if not line then return end
    if line == "" or line == "\r" then break end
    size = tonumber(line:match("^Content%-Length: (%d+)")) or size
  end
  local request = vim.json.decode(assert(io.stdin:read(assert(size))))
  if request.command == "launch" then
    vim.fn.writefile({ vim.json.encode(request.arguments) }, assert(request.arguments.capture))
  end
  local body = request.command == "threads" and { threads = { { id = 1, name = "running" } } } or vim.empty_dict()
  send({ type = "response", request_seq = request.seq, success = true, command = request.command, body = body })
  if request.command == "launch" then send({ type = "event", event = "initialized" }) end
  if request.command == "disconnect" then
    send({ type = "event", event = "terminated" })
    return
  end
end
