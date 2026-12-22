--!nonstrict
-- [[panel]]: the session list, laid out like the Claude mobile app's Code tab.
-- Each row is the session title over a one-line subtitle, with a status mark on
-- the right: a spinning arc while working, a filled dot when it needs you
-- (waiting, or finished and unread), a hollow circle otherwise. Clicking a row
-- marks it read and runs the configured click command. Above the list, a
-- message box sends one prompt to every session whose status the dropdown picks.

local broadcast = require("./lib/broadcast.luau")
local jump = require("./lib/jump.luau")

local SPIN_DEGREES_PER_MS = 0.36 -- one turn per second

local sessions = noctalia.state.get("sessions") or {}
local isOpen = false
local hoveredId = nil
local spinAngle = 0
local readNonce = 0
local broadcastTarget = 0 -- selected dropdown option, 0-based like ui.select
local broadcastDraft = ""
local composerGeneration = 0 -- bumped to recreate the message box empty

local tr = noctalia.tr

local function requestRead(id)
  readNonce += 1
  noctalia.state.set("read_request", { nonce = `{noctalia.nowMs()}-{readNonce}`, id = id })
end

local function relativeTime(updatedAtMs)
  local minutes = math.floor((noctalia.nowMs() - updatedAtMs) / 60000)
  if minutes < 1 then
    return tr("time.now")
  end
  if minutes < 60 then
    return tr("time.minutes", { count = minutes })
  end
  local hours = math.floor(minutes / 60)
  if hours < 24 then
    return tr("time.hours", { count = hours })
  end
  return tr("time.days", { count = math.floor(hours / 24) })
end

local function needsYou(session)
  return session.status == "waiting" or session.unread
end

local function subtitle(session)
  if needsYou(session) then
    if session.preview == "" then
      return tr("panel.waiting")
    end
    return `{tr("panel.waiting")} · {session.preview}`
  end
  if session.preview ~= "" then
    return session.preview
  end
  if session.status == "busy" then
    return tr("panel.working")
  end
  return relativeTime(session.updatedAt)
end

local function statusMark(session)
  local mark
  if session.status == "busy" then
    mark = ui.ring({
      progress = 0.3,
      fill = "on_surface_variant",
      track = "on_surface_variant/0",
      thickness = 2,
      width = 16,
      height = 16,
      rotation = spinAngle,
    })
  elseif needsYou(session) then
    mark = ui.box({ width = 9, height = 9, radius = 4.5, fill = "primary" })
  else
    mark = ui.box({ width = 11, height = 11, radius = 5.5, border = "on_surface_variant", borderWidth = 1.5 })
  end
  return ui.row({ width = 20, height = 20, align = "center", justify = "center" }, { mark })
end

local function tooltip(session)
  local location = string.gsub(session.cwd, "^" .. string.gsub(noctalia.expandPath("~"), "%p", "%%%0"), "~")
  if session.tmux == "" then
    return location
  end
  return `{location}\ntmux {session.tmux}`
end

local render

local function sessionRow(session)
  local id = session.id
  return ui.row({
    key = id,
    gap = 12,
    paddingH = 12,
    paddingV = 9,
    radius = 12,
    align = "center",
    fill = hoveredId == id and "on_surface/0.06" or "on_surface/0",
    tooltip = tooltip(session),
    onHover = function(state)
      if state == "true" then
        hoveredId = id
      elseif hoveredId == id then
        hoveredId = nil
      end
      render()
    end,
    onClick = function()
      requestRead(id)
      jump.run(session)
      if noctalia.getConfig("close_on_click") == true then
        panel.close()
      end
    end,
  }, {
    ui.column({ flexGrow = 1, gap = 2 }, {
      ui.label({ text = session.name, fontSize = 14, fontWeight = "medium", color = "on_surface", maxLines = 1 }),
      ui.label({ text = subtitle(session), fontSize = 12, color = "on_surface_variant", maxLines = 1 }),
    }),
    statusMark(session),
  })
end

local function hasBusy()
  for _, session in ipairs(sessions) do
    if session.status == "busy" then
      return true
    end
  end
  return false
end

local function hasUnread()
  for _, session in ipairs(sessions) do
    if session.unread then
      return true
    end
  end
  return false
end

local function header()
  return ui.row({ align = "center", gap = 8 }, {
    ui.glyph({ name = "asterisk", size = 18, color = "primary" }),
    ui.label({ text = tr("title"), fontSize = 16, fontWeight = "bold", color = "on_surface", flexGrow = 1 }),
    ui.button({
      glyph = "checks",
      variant = "ghost",
      tooltip = tr("panel.mark_all_read"),
      visible = hasUnread(),
      onClick = function()
        requestRead("*")
      end,
    }),
    ui.button({ glyph = "close", variant = "ghost", onClick = panel.close }),
  })
end

local function composer()
  local targets = {
    { label = tr("broadcast.target.active"), statuses = { busy = true, idle = true } },
    { label = tr("broadcast.target.idle"), statuses = { idle = true } },
    { label = tr("broadcast.target.busy"), statuses = { busy = true } },
    { label = tr("broadcast.target.all"), statuses = { busy = true, idle = true, waiting = true } },
  }
  local labels = {}
  for _, target in ipairs(targets) do
    table.insert(labels, target.label)
  end

  local function send(text)
    if noctalia.string.trim(text) == "" then
      return
    end
    broadcast.send(text, sessions, targets[broadcastTarget + 1].statuses)
    broadcastDraft = ""
    composerGeneration += 1
    render()
  end

  return ui.column({ gap = 6, align = "stretch" }, {
    ui.input({
      key = `broadcast-{composerGeneration}`,
      placeholder = tr("broadcast.placeholder"),
      multiline = true,
      submitOnEnter = true,
      onChange = function(text)
        broadcastDraft = text
      end,
      onSubmit = send,
    }),
    ui.row({ gap = 6, align = "center" }, {
      ui.select({
        options = labels,
        selectedIndex = broadcastTarget,
        flexGrow = 1,
        controlSize = "sm",
        onChange = function(index)
          broadcastTarget = tonumber(index) or 0
          render()
        end,
      }),
      ui.button({
        glyph = "send",
        variant = "primary",
        controlSize = "sm",
        tooltip = tr("broadcast.send"),
        onClick = function()
          send(broadcastDraft)
        end,
      }),
    }),
  })
end

local function body()
  if #sessions == 0 then
    return ui.column({ align = "center", paddingV = 24 }, {
      ui.label({ text = tr("panel.empty"), color = "on_surface_variant" }),
    })
  end
  local rows = {}
  for _, session in ipairs(sessions) do
    table.insert(rows, sessionRow(session))
  end
  return ui.column({ gap = 6, align = "stretch", flexGrow = 1 }, {
    composer(),
    ui.row({ paddingH = 12 }, {
      ui.label({ text = tr("panel.section"), fontSize = 12, color = "on_surface_variant" }),
    }),
    ui.scroll({ flexGrow = 1, gap = 2, align = "stretch" }, rows),
  })
end

render = function()
  if not isOpen then
    return
  end
  panel.setNeedsFrameTick(hasBusy())
  panel.render(ui.column({ flexGrow = 1, gap = 12, align = "stretch" }, { header(), body() }))
end

noctalia.state.watch("sessions", function(value)
  sessions = value
  render()
end)

function onOpen(_context)
  sessions = noctalia.state.get("sessions") or {}
  isOpen = true
  noctalia.state.set("panel_open", true) -- the service refreshes previews live while open
  panel.setWantsSecondTicks(true) -- relative times
  render()
end

function onClose()
  isOpen = false
  noctalia.state.set("panel_open", false)
  hoveredId = nil
end

function update()
  render()
end

function onFrameTick(deltaMs)
  spinAngle = (spinAngle + (tonumber(deltaMs) or 16) * SPIN_DEGREES_PER_MS) % 360
  render()
end
