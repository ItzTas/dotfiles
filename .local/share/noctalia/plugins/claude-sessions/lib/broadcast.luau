--!nonstrict
-- Sends one message to several Claude Code sessions through their tmux panes.
-- The text goes in as a bracketed paste, so a multi-line message stays a single
-- prompt, and then Enter submits it.

local jump = require("./jump.luau")

local M = {}

-- Pastes "$1" into every pane listed after it, then presses Enter in each.
-- The pause lets each session take in the whole paste before Enter arrives.
-- Prints how many panes took the paste.
local SEND_SCRIPT = [[
text=$1
shift
buffer=claude-sessions-broadcast
tmux set-buffer -b "$buffer" -- "$text" || exit 1
sent=0
for pane; do
  tmux paste-buffer -p -b "$buffer" -t "$pane" && sent=$((sent + 1))
done
sleep 0.3
for pane; do
  tmux send-keys -t "$pane" Enter
done
tmux delete-buffer -b "$buffer"
echo "$sent"
]]

local function report(sent, skipped)
  local tr = noctalia.tr
  local body = tr("broadcast.delivered", { count = sent })
  if skipped > 0 then
    body = `{body}\n{tr("broadcast.skipped", { count = skipped })}`
  end
  noctalia.notify(tr("broadcast.sent"), body)
end

-- statuses: set of session statuses that get the message, e.g. { idle = true }.
function M.send(text, sessions, statuses)
  local panes = {}
  for _, session in ipairs(sessions) do
    local pane = jump.placeholders(session).tmux_pane
    if statuses[session.status] and pane ~= "" then
      table.insert(panes, pane)
    end
  end
  if #panes == 0 then
    noctalia.notify(noctalia.tr("broadcast.none"))
    return
  end

  local argv = { "sh", "-c", SEND_SCRIPT, "sh", text }
  for _, pane in ipairs(panes) do
    table.insert(argv, pane)
  end
  noctalia.runAsync(argv, function(result)
    if result.exitCode == 0 then
      local sent = tonumber(noctalia.string.trim(result.stdout or "")) or 0
      report(sent, #sessions - sent)
      return
    end
    local detail = noctalia.string.trim(result.stderr or ""):match("^[^\r\n]+") or `exit code {result.exitCode}`
    noctalia.log(`claude-sessions: broadcast failed: {detail}`)
    noctalia.notifyError(noctalia.tr("error.broadcast_failed"), detail)
  end, 10000)
end

return M
