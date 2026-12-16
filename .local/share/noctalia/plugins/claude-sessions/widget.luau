--!nonstrict
-- Bar [[widget]]: glyph + a count, fed by the service through shared state.
-- The count is the sessions that need you (waiting or unread), tinted primary;
-- when none do, it falls back to the number still working, in a muted color.
-- Clicking anywhere on the capsule toggles the panel.

local PANEL_ID = "ItzTas/claude-sessions:panel"

local counts = noctalia.state.get("counts") or { total = 0, busy = 0, idle = 0, attention = 0 }

local function tooltipRows()
  if counts.total == 0 then
    return noctalia.tr("tooltip.none")
  end
  return {
    { noctalia.tr("tooltip.attention"), tostring(counts.attention) },
    { noctalia.tr("tooltip.busy"), tostring(counts.busy) },
    { noctalia.tr("tooltip.idle"), tostring(counts.idle) },
  }
end

local function countLabel()
  if counts.attention > 0 then
    return tostring(counts.attention), "primary"
  end
  if counts.busy > 0 then
    return tostring(counts.busy), "on_surface_variant"
  end
  return "", "on_surface_variant"
end

local function render()
  if noctalia.getConfig("hide_when_empty") == true and counts.total == 0 then
    barWidget.setVisible(false)
    return
  end
  barWidget.setVisible(true)

  local glyph = noctalia.getConfig("glyph")
  if type(glyph) ~= "string" or glyph == "" then
    glyph = "asterisk"
  end
  local text, textColor = countLabel()
  local isVertical = barWidget.isVertical()
  local container = isVertical and ui.column or ui.row
  local layout = { gap = 4, align = "center" }
  if isVertical then
    layout.paddingV = 4
  else
    layout.paddingH = 4
  end

  barWidget.render(container(layout, {
    ui.glyph({ name = glyph, size = 16, color = counts.attention > 0 and "primary" or "on_surface" }),
    ui.label({ text = text, color = textColor, visible = text ~= "" }),
  }))
  barWidget.setTooltip(tooltipRows())
end

noctalia.state.watch("counts", function(value)
  counts = value
  render()
end)

render()

function onClick()
  noctalia.togglePanel(PANEL_ID)
end
