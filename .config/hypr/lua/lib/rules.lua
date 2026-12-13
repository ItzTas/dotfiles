local utils = require("lib.utils")

local M = {}

---@alias RuleMatch table<string, string|number|boolean>
---@alias RuleEffects table<string, string|number|boolean>

---@param patterns string[]
---@return string
function M.any(patterns)
    return table.concat(patterns, "|")
end

---@param patterns string[]
---@return string
function M.except(patterns)
    return "negative:" .. M.any(patterns)
end

---@param pattern string
---@return string
function M.icase(pattern)
    return "(?i:" .. pattern .. ")"
end

---@param text string
---@param chars? string
---@return string
function M.literal(text, chars)
    local class = (chars or "^$().[]*+-?{}|\\"):gsub("%P", ""):gsub("%p", "%%%0")
    if class == "" then
        return text
    end
    return (text:gsub("[" .. class .. "]", "\\%0"))
end

---@param prefix string
---@param matches table<string, RuleMatch>
---@param effects RuleEffects
function M.each(prefix, matches, effects)
    local with_effects = utils.with_defaults(effects, "HL.WindowRuleSpec")
    for key, match in pairs(matches) do
        hl.window_rule(with_effects({ name = prefix .. "-" .. key, match = match }))
    end
end

---@param window_rule HL.WindowRule
---@param class string
---@param timeout integer
function M.enable_after_open(window_rule, class, timeout)
    if #hl.get_windows({ class = class }) > 0 then
        return
    end

    window_rule:set_enabled(false)

    hl.on("window.open", function(window)
        if window.class ~= class then
            return
        end
        utils.defer(function()
            window_rule:set_enabled(true)
        end, timeout)
    end)
end

---@param first integer
---@param last integer
---@return integer|nil
local function first_free_workspace(first, last)
    local by_id = {}
    for _, workspace in ipairs(hl.get_workspaces()) do
        if workspace.id then
            by_id[workspace.id] = workspace
        end
    end
    for id = first, last do
        local workspace = by_id[id]
        if not workspace or (workspace.windows == 0 and not workspace.active) then
            return id
        end
    end
    return nil
end

---@param matches fun(window: HL.Window): boolean
---@param first integer
---@param last integer
function M.open_on_free_workspace(matches, first, last)
    hl.on("window.open", function(window)
        if not window or not matches(window) then
            return
        end
        local current = window.workspace
        if current and current.active and current.windows <= 1 then
            return
        end
        local target = first_free_workspace(first, last)
        if not target then
            return
        end
        hl.dispatch(hl.dsp.window.move({ window = window, workspace = target, follow = false }))
    end)
end

return M
