local utils = require("lib.utils")

local SHELL_CMD = "noctalia"
local IPC = "noctalia msg"

local M = {}

M.start_cmd = SHELL_CMD

---@param command string
---@return string
function M.msg(command)
    return IPC .. " " .. command
end

function M.start()
    utils.run_async_cmd(M.start_cmd)
end

function M.toggle()
    utils.run_async_cmd("pkill -x noctalia || { " .. M.start_cmd .. "; }")
end

return M
