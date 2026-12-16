--!nonstrict
-- Runs the user's click command for a session. Shared by the panel (row click)
-- and the service (notification "Open" button).
--
-- The command is a shell line with {placeholders}. Every substituted value is
-- single-quoted, so a template must not add quotes of its own around one.

local M = {}

local function quote(value)
  return "'" .. (string.gsub(value, "'", "'\\''")) .. "'"
end

-- "selflow:@3.%3" -> "selflow", "@3", "%3". tmux forbids ':' and '.' in session
-- names, so the last ':' always separates the session from the window.
local function splitTmux(target)
  local session, window, pane = string.match(target, "^(.*):(@%d+)%.(%%%d+)$")
  return session or "", window or "", pane or ""
end

function M.placeholders(session)
  local tmux = session.tmux or ""
  local tmuxSession, tmuxWindow, tmuxPane = splitTmux(tmux)
  return {
    tmux = tmux,
    tmux_session = tmuxSession,
    tmux_window = tmuxWindow,
    tmux_pane = tmuxPane,
    pid = tostring(session.pid),
    cwd = session.cwd,
    project = session.project,
    name = session.name,
    session_id = session.id,
  }
end

function M.buildCommand(template, session)
  local values = M.placeholders(session)
  return (
    string.gsub(template, "{([%w_]+)}", function(key)
      local value = values[key]
      if value == nil then
        return nil -- not a placeholder: keep "{key}" as written
      end
      return quote(value)
    end)
  )
end

function M.run(session)
  local template = noctalia.string.trim(noctalia.getConfig("click_command") or "")
  if template == "" then
    return
  end
  local command = M.buildCommand(template, session)
  noctalia.runAsync(command, function(result)
    if result.exitCode == 0 then
      return
    end
    local detail = noctalia.string.trim(result.stderr or ""):match("^[^\r\n]+") or `exit code {result.exitCode}`
    noctalia.log(`claude-sessions: click command failed for {session.id}: {detail}`)
    noctalia.notifyError(noctalia.tr("error.command_failed"), detail)
  end, 10000)
end

return M
