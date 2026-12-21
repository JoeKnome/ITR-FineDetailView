--[[
  Text rows the mod adds to the detail view's vertical boxes.

  A row is a UTextBlock built with an existing text block as its template,
  so font, color and shadow match the game's (font structs can't be passed
  from Lua on UE4SS 3.0.1). Rows are created once per panel and reused; a
  row left over from an earlier Lua state (mod reload) is found by its
  object path instead of being built again with the same name.
]]

local Game = require("game")
local Log = require("log")
local Util = require("util")

local TextRows = {}

--- ESlateVisibility values used here.
--- @type table<string, integer>
TextRows.VISIBILITY = { collapsed = 1, hitTestInvisible = 3 }

--- Rows by panel path and row name.
--- @type table<string, any>
local rows = {}

--- First VerticalBox among a widget's ancestors (at most `depth` levels up).
--- @param widget any UWidget
--- @param depth integer levels to climb
--- @return any|nil
function TextRows.verticalBoxAbove(widget, depth)
    local current = widget
    for _ = 1, depth do
        local parent = Game.try(function() return current.Slot.Parent end)
        if not Util.isValidUObject(parent) then
            return nil
        end
        if Game.className(parent) == "VerticalBox" then
            return parent
        end
        current = parent
    end
    return nil
end

--- Get the text block called `name` in a panel, building it on first use
--- and handing it to `add` to put it in its parent.
--- @param panel any UUserWidget that owns the parent (its WidgetTree is the outer)
--- @param name string unique name within the panel
--- @param template any UTextBlock whose style the new block copies
--- @param add fun(row: any) puts a newly built block in its parent
--- @return any|nil UTextBlock
--- @return boolean created true when built by this call
local function ensureWith(panel, name, template, add)
    local tree = Game.try(function() return panel.WidgetTree end)
    local treePath = tree and Game.objectPath(tree)
    if not treePath then
        return nil, false
    end
    local key = treePath .. "." .. name
    if Util.isValidUObject(rows[key]) then
        return rows[key], false
    end
    local existing = Game.try(function() return StaticFindObject(key) end)
    if Util.isValidUObject(existing) then
        rows[key] = existing
        return existing, false
    end
    local cls = StaticFindObject("/Script/UMG.TextBlock")
    local row = StaticConstructObject(cls, tree, FName(name), 0, 0, false, false, template)
    if not Util.isValidUObject(row) then
        Log.debug("row %s: not constructed", name)
        return nil, false
    end
    -- Hidden until placed: a block that fails to be positioned stays out of sight.
    row:SetVisibility(TextRows.VISIBILITY.collapsed)
    add(row)
    rows[key] = row
    Log.debug("row %s: added", name)
    return row, true
end

--- Get the row called `name` at the end of a vertical box, building it on first use.
--- @param panel any UUserWidget that owns the box
--- @param box any UVerticalBox to append the row to
--- @param name string unique row name within the panel
--- @param template any UTextBlock whose style the row copies
--- @return any|nil UTextBlock
function TextRows.ensure(panel, box, name, template)
    local row = ensureWith(panel, name, template, function(r) box:AddChildToVerticalBox(r) end)
    return row
end

--- Get the text called `name` in a canvas panel, building it on first use.
--- Place it with TextRows.place before showing it.
--- @param panel any UUserWidget that owns the canvas
--- @param canvas any UCanvasPanel
--- @param name string unique name within the panel
--- @param template any UTextBlock whose style the text copies
--- @return any|nil UTextBlock
function TextRows.ensureInCanvas(panel, canvas, name, template)
    local row = ensureWith(panel, name, template, function(r) canvas:AddChildToCanvas(r) end)
    return row
end

--- Position a text in its canvas: anchored at a point, sized to its text.
--- @param row any UTextBlock in a canvas panel
--- @param anchorX number anchor point, 0 left to 1 right
--- @param anchorY number anchor point, 0 top to 1 bottom
--- @param alignX number pivot of the text, 0 left edge to 1 right edge
--- @param alignY number pivot of the text, 0 top to 1 bottom
--- @param x number offset from the anchor
--- @param y number offset from the anchor
--- @return nil
function TextRows.place(row, anchorX, anchorY, alignX, alignY, x, y)
    local slot = row.Slot
    slot:SetAnchors({ Minimum = { X = anchorX, Y = anchorY }, Maximum = { X = anchorX, Y = anchorY } })
    slot:SetAlignment({ X = alignX, Y = alignY })
    slot:SetAutoSize(true)
    slot:SetPosition({ X = x, Y = y })
end

--- Desired width of a widget after a fresh layout pass, or nil.
--- @param widget any UWidget
--- @return number|nil
function TextRows.width(widget)
    widget:ForceLayoutPrepass()
    local size = Game.try(function() return widget:GetDesiredSize() end)
    return size and Game.try(function() return size.X end)
end

--- Show a row with the given text.
--- @param row any UTextBlock
--- @param text string
--- @return nil
function TextRows.show(row, text)
    row:SetText(FText(text))
    row:SetVisibility(TextRows.VISIBILITY.hitTestInvisible)
end

--- Hide a row (takes no space in its box).
--- @param row any UTextBlock
--- @return nil
function TextRows.hide(row)
    row:SetVisibility(TextRows.VISIBILITY.collapsed)
end

--- Desired height of a widget after a fresh layout pass, or nil.
--- @param widget any UWidget
--- @return number|nil
function TextRows.height(widget)
    widget:ForceLayoutPrepass()
    local size = Game.try(function() return widget:GetDesiredSize() end)
    return size and Game.try(function() return size.Y end)
end

return TextRows
