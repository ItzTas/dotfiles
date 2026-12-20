--!nonstrict
-- Headless [[service]]: the only entry that touches ~/.claude.
--
-- Every tick it reads ~/.claude/sessions/*.json (Claude Code writes one per live
-- session and rewrites it on every status change), drops files whose process is
-- gone, fetches a one-line preview of each session's latest assistant message
-- from its transcript, and tracks "unread" sessions: ones that finished a turn
-- (busy -> idle/waiting) since you last looked at them. A session that goes
-- back to work stops being unread.
--
-- State published:
--   sessions  array, newest first, of { id, pid, name, cwd, project, status,
--             updatedAt, tmux, preview, unread }; status is "busy" | "idle" |
--             "waiting" ("shell", a running shell command, is reported as busy)
--   counts    { total, busy, idle, attention } where attention = waiting or
--             unread; always set after sessions
-- State consumed:
--   read_request  { nonce, id } from the panel; id "*" marks every session read
--   panel_open    true while the panel is open (previews refresh live then)

local jump = require("./lib/jump.luau")

local SESSIONS_DIR = noctalia.expandPath("~/.claude/sessions")
local PROJECTS_DIR = noctalia.expandPath("~/.claude/projects")
local TICK_MS = 1000
local VISIBILITY_CHECK_MS = 2000
local LIVENESS_CHECK_MS = 5000
local PREVIEW_MIN_INTERVAL_MS = 2000
local PREVIEW_TIMEOUT_MS = 5000
local PREVIEW_MAX_CHARS = 240

-- Newest assistant message that has text (or an AskUserQuestion question),
-- reading the transcript backwards. fromjson? skips a line still being written;
-- first() makes jq exit at the first hit, which stops tac too.
local PREVIEW_SCRIPT =
  [[tac -- "$1" | jq -Rrn 'first(inputs | fromjson? | select(.type == "assistant") | [.message.content[]? | if .type == "text" then .text elif (.type == "tool_use" and .name == "AskUserQuestion") then (.input.questions[0].question // empty) else empty end | select(length > 0)] | last // empty)']]

local records = {} -- sessionId -> record (last good read)
local fileCache = {} -- session file name -> { raw, record, alive, aliveCheckedAt }
local previews = {} -- sessionId -> { mtime, text, fetching, fetchedAt }
local unread = {} -- sessionId -> true
local firstScanDone = false
local lastPublished = ""
local lastVisibilityCheck = 0
local lastReadNonce = (noctalia.state.get("read_request") or {}).nonce
local panelOpen = noctalia.state.get("panel_open") == true

local unreadPath = nil

local function loadUnread()
  local dir = noctalia.pluginDataDir()
  if dir == nil then
    return
  end
  unreadPath = dir .. "/unread.json"
  local raw = noctalia.readFile(unreadPath)
  if raw == nil then
    return
  end
  local ids = noctalia.json.decode(raw)
  if type(ids) ~= "table" then
    return
  end
  for _, id in ipairs(ids) do
    unread[id] = true
  end
end

local function saveUnread()
  if unreadPath == nil then
    return
  end
  local ids = {}
  for id in pairs(unread) do
    table.insert(ids, id)
  end
  table.sort(ids)
  local ok, err = noctalia.writeFile(unreadPath, noctalia.json.encode(ids) or "[]")
  if not ok then
    noctalia.log(`claude-sessions: could not save unread state: {err}`)
  end
end

-- Field 22 of /proc/<pid>/stat (start time in clock ticks); Claude Code stores the
-- same number as procStart, so a reused pid does not keep a dead session alive.
local function processStart(pid)
  local stat = noctalia.readFile(`/proc/{pid}/stat`)
  if stat == nil then
    return nil
  end
  local afterName = string.match(stat, "%) (.*)$")
  if afterName == nil then
    return nil
  end
  local index = 0
  for field in string.gmatch(afterName, "%S+") do
    index += 1
    if index == 20 then
      return field
    end
  end
  return nil
end

local function isAlive(pid, procStart)
  local start = processStart(pid)
  if start == nil then
    return false
  end
  return procStart == nil or tostring(procStart) == start
end

-- Claude Code names the project directory after the cwd with every character
-- outside [A-Za-z0-9] turned into "-".
local function transcriptPath(cwd, id)
  local encoded = string.gsub(cwd, "[^%w]", "-")
  return `{PROJECTS_DIR}/{encoded}/{id}.jsonl`
end

local function basename(path)
  return string.match(path, "([^/]+)/*$") or path
end

local function parseSession(raw)
  local data = noctalia.json.decode(raw)
  if type(data) ~= "table" or type(data.sessionId) ~= "string" or type(data.pid) ~= "number" then
    return nil
  end
  local cwd = type(data.cwd) == "string" and data.cwd or ""
  -- Claude Code reports "shell" while a shell command runs: still working.
  local statusAliases = { shell = "busy" }
  local status = type(data.status) == "string" and data.status or "idle"
  return {
    id = data.sessionId,
    pid = data.pid,
    procStart = data.procStart,
    name = type(data.name) == "string" and data.name ~= "" and data.name or basename(cwd),
    cwd = cwd,
    project = basename(cwd),
    status = statusAliases[status] or status,
    updatedAt = tonumber(data.updatedAt) or tonumber(data.startedAt) or 0,
    tmux = type(data.tmux) == "string" and data.tmux or "",
  }
end

local function oneLine(text)
  -- %c also catches escape codes and other control bytes a transcript can hold.
  local flat = noctalia.string.trim((string.gsub(string.gsub(text, "[*`#>]", ""), "[%s%c]+", " ")))
  if utf8.len(flat) == nil or utf8.len(flat) <= PREVIEW_MAX_CHARS then
    return flat
  end
  return string.sub(flat, 1, utf8.offset(flat, PREVIEW_MAX_CHARS + 1) - 1)
end

local publish

local function refreshPreview(record)
  local cached = previews[record.id] or { mtime = -1, text = "", fetching = false, fetchedAt = 0, status = "" }
  previews[record.id] = cached
  if cached.fetching then
    return
  end
  -- A working session rewrites its transcript constantly, and scanning it back
  -- with jq is the plugin's main CPU cost. So refetch only when the status
  -- changes, or while the panel is open (at most every PREVIEW_MIN_INTERVAL_MS).
  -- These checks come before fileInfo so a quiet tick makes no file calls.
  if cached.status == record.status and not panelOpen then
    return
  end
  local now = noctalia.nowMs()
  if now - cached.fetchedAt < PREVIEW_MIN_INTERVAL_MS then
    return
  end
  local path = transcriptPath(record.cwd, record.id)
  local info = noctalia.fileInfo(path)
  if info == nil then
    return
  end
  if cached.mtime == info.mtime then
    cached.status = record.status -- transcript unchanged: the preview is current
    return
  end
  cached.fetching = true
  cached.fetchedAt = now
  local started = noctalia.runAsync({ "sh", "-c", PREVIEW_SCRIPT, "sh", path }, function(result)
    cached.fetching = false
    if result.timedOut or result.exitCode ~= 0 then
      noctalia.log(`claude-sessions: preview failed for {record.id}: {result.stderr}`)
      return
    end
    -- Recorded only on success, so a failed or refused fetch is retried.
    cached.status = record.status
    cached.mtime = info.mtime
    cached.text = oneLine(result.stdout)
    publish()
  end, PREVIEW_TIMEOUT_MS)
  if not started then
    cached.fetching = false
  end
end

local function needsYou(record)
  return record.status == "waiting" or unread[record.id] == true
end

local function notifyAttention(record)
  if noctalia.getConfig("notify") ~= true then
    return
  end
  local preview = previews[record.id] and previews[record.id].text or ""
  noctalia.notify(record.name, preview ~= "" and preview or noctalia.tr("panel.waiting"), {
    -- "default" is the toast body click; it jumps like the button does.
    actions = { { id = "default", label = "" }, { id = "open", label = noctalia.tr("notify.open") } },
    onAction = "onNotificationAction",
    context = record.id,
  })
end

-- Decoding is the costly part of a scan and most ticks change no file, so a
-- file is decoded only when its text changed. The pid check only catches
-- sessions that died without removing their file, so it runs every few seconds.
local function readSessionFile(fileName, previous, now)
  local raw = noctalia.readFile(`{SESSIONS_DIR}/{fileName}`)
  -- A file caught mid-rewrite fails to read or parse: keep its last good read.
  if raw == nil then
    return previous
  end
  local entry = previous
  if entry == nil or entry.raw ~= raw then
    local record = parseSession(raw)
    if record == nil then
      return previous
    end
    entry = { raw = raw, record = record, alive = false, aliveCheckedAt = 0 }
  end
  if now - entry.aliveCheckedAt >= LIVENESS_CHECK_MS then
    entry.alive = isAlive(entry.record.pid, entry.record.procStart)
    entry.aliveCheckedAt = now
  end
  return entry
end

local function readSessionFiles()
  local now = noctalia.nowMs()
  local cache = {}
  local seen = {}
  for _, fileName in ipairs(noctalia.listDir(SESSIONS_DIR) or {}) do
    if string.match(fileName, "%.json$") then
      local entry = readSessionFile(fileName, fileCache[fileName], now)
      if entry then
        cache[fileName] = entry
      end
      if entry and entry.alive then
        seen[entry.record.id] = entry.record
      end
    end
  end
  fileCache = cache
  return seen
end

local function applyTransitions(seen)
  local unreadChanged = false
  for id, record in pairs(seen) do
    local previous = records[id]
    local finishedTurn = previous ~= nil and previous.status == "busy" and record.status ~= "busy"
    if finishedTurn and not unread[id] then
      unread[id] = true
      unreadChanged = true
    end
    -- Working again means someone answered it, so the finished turn was seen.
    if record.status == "busy" and unread[id] then
      unread[id] = nil
      unreadChanged = true
    end
    local startedNeedingYou = firstScanDone and (previous == nil or not needsYou(previous)) and needsYou(record)
    if startedNeedingYou then
      notifyAttention(record)
    end
  end
  for id in pairs(unread) do
    if seen[id] == nil and firstScanDone then
      unread[id] = nil
      unreadChanged = true
    end
  end
  return unreadChanged
end

publish = function()
  local list = {}
  local counts = { total = 0, busy = 0, idle = 0, attention = 0 }
  for id, record in pairs(records) do
    local preview = previews[id]
    table.insert(list, {
      id = id,
      pid = record.pid,
      name = record.name,
      cwd = record.cwd,
      project = record.project,
      status = record.status,
      updatedAt = record.updatedAt,
      tmux = record.tmux,
      preview = preview and preview.text or "",
      unread = unread[id] == true,
    })
    counts.total += 1
    if needsYou(record) then
      counts.attention += 1
    end
    if record.status == "busy" then
      counts.busy += 1
    elseif record.status ~= "waiting" then
      counts.idle += 1
    end
  end
  table.sort(list, function(a, b)
    return a.updatedAt > b.updatedAt
  end)

  local encoded = noctalia.json.encode(list) or ""
  if encoded == lastPublished then
    return
  end
  lastPublished = encoded
  noctalia.state.set("sessions", list)
  noctalia.state.set("counts", counts)
end

local function markRead(id)
  if id == "*" then
    if next(unread) == nil then
      return
    end
    unread = {}
  elseif unread[id] then
    unread[id] = nil
  else
    return
  end
  saveUnread()
  publish()
end

-- A session counts as seen while its tmux pane is the one on screen in an
-- attached client. Only runs while something is unread.
local function clearVisibleUnread()
  if noctalia.getConfig("auto_read_visible") ~= true or next(unread) == nil then
    return
  end
  local now = noctalia.nowMs()
  if now - lastVisibilityCheck < VISIBILITY_CHECK_MS then
    return
  end
  lastVisibilityCheck = now
  local format = "#{pane_id} #{pane_active} #{window_active} #{session_attached}"
  noctalia.runAsync({ "tmux", "list-panes", "-a", "-F", format }, function(result)
    if result.exitCode ~= 0 then
      return -- no tmux server running
    end
    local visible = {}
    for pane, paneActive, windowActive, attached in string.gmatch(result.stdout, "(%%%d+) (%d+) (%d+) (%d+)") do
      if paneActive == "1" and windowActive == "1" and attached ~= "0" then
        visible[pane] = true
      end
    end
    local changed = false
    for id in pairs(unread) do
      local record = records[id]
      local pane = record and string.match(record.tmux, "(%%%d+)$")
      if pane and visible[pane] then
        unread[id] = nil
        changed = true
      end
    end
    if changed then
      saveUnread()
      publish()
    end
  end, 3000)
end

local function scan()
  local seen = readSessionFiles()
  local unreadChanged = applyTransitions(seen)
  records = seen
  firstScanDone = true
  for id in pairs(previews) do
    if seen[id] == nil then
      previews[id] = nil
    end
  end
  for _, record in pairs(records) do
    refreshPreview(record)
  end
  if unreadChanged then
    saveUnread()
  end
  publish()
  clearVisibleUnread()
end

loadUnread()

noctalia.state.watch("panel_open", function(open)
  panelOpen = open == true
end)

noctalia.state.watch("read_request", function(request)
  if type(request) ~= "table" or request.nonce == lastReadNonce then
    return
  end
  lastReadNonce = request.nonce
  markRead(request.id)
end)

noctalia.setUpdateInterval(TICK_MS)
scan()

function update()
  scan()
end

-- Defined so a settings edit keeps unread state in memory instead of restarting.
function onConfigChanged() end

-- Both actions ("open" button, "default" body click) jump to the session.
function onNotificationAction(_actionId, sessionId)
  local record = records[sessionId]
  if record == nil then
    return
  end
  markRead(sessionId)
  jump.run(record)
end

function onIpc(event, _payload)
  if event == "refresh" then
    scan()
  elseif event == "dump" then
    -- One line per session: the log cuts lines at 8192 bytes.
    noctalia.log("claude-sessions: counts " .. (noctalia.json.encode(noctalia.state.get("counts")) or "?"))
    for _, session in noctalia.state.get("sessions") or {} do
      noctalia.log("claude-sessions: session " .. (noctalia.json.encode(session) or "?"))
    end
  end
end
