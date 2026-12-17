local M = {}
local native = require("editor.language.providers.native")
local text = require("editor.i18n").text
local checked, pending, available

function M.available(definition, binary)
  local present, reason = native.available(definition, binary)
  if not present then return present, reason end
  if checked == binary and available == false then
    return false, text("rust-analyzer component unavailable", "rust-analyzer 组件尚未就绪")
  end
  return true
end

function M.probe(_, binary, ready)
  if checked == binary and available then return ready(true) end
  if pending then pending[#pending + 1] = ready; return end
  pending = { ready }
  -- A rustup proxy needs an installed rust-analyzer component.
  vim.system({ binary, "--version" }, { timeout = 1500 }, vim.schedule_wrap(function(result)
    checked, available = binary, result.code == 0
    local waiting = pending
    pending = nil
    for _, callback in ipairs(waiting) do
      callback(available, not available and text("rust-analyzer component unavailable", "rust-analyzer 组件尚未就绪") or nil)
    end
  end))
end

return M
