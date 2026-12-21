--[[
  Adds the numbers to the item detail view.

  Gun panel (WBP_ItemInfo_Weapon_C):
    - each stat label's right-hand text (T_Stat_*) shows the raw value; when
      an upgrade changes it, the value is green or red and a white
      "base →" text (IFDV_Base_*) sits just left of it
    - the condition percent right of the condition bar (IFDV_BarCondition)
    - under the stat bars (VB_Stats): a blank spacer row, then Value Base,
      Value Current and Value/kg
  Simple panel (WBP_ItemInfo_Simple_C):
    - the Condition title shows the condition ("Condition 42.2%")
    - the Weight line ends with Value/kg
    - Value Base and Value Current under the other rows, on one or two rows
      depending on the room above Controls Help (none if there is no room)

  When it runs (all inside the game's own calls, no timers: on UE4SS 3.0.1
  ExecuteWithDelay callbacks could wait until the player's next grab):
    - the panels' Fill (post): read the numbers, write the texts, lay out
    - the panels' UpdateDurability (post): the game calls it all the time
      while the view is open and rewrites the stat texts in it, so the mod's
      texts are written again right after; the numbers are re-read at most
      every REFRESH_MS, and the first call after a Fill lays out again in
      case the game changed the panel after Fill
    - BP_ItemInfo_C:ShowInfo: registers the panel hooks once the panels
      exist, and covers the first Fill, which ran before they were hooked
  Spec: docs/superpowers/specs/2026-12-21-fine-detail-view.md
]]

local BaseValues = require("base_values")
local Format = require("format")
local Game = require("game")
local Log = require("log")
local TextRows = require("text_rows")
local Util = require("util")

local DetailView = {}

--- Short class name of the actor that owns the detail view widget.
--- @type string
local INFO_ACTOR_CLASS = "BP_ItemInfo_C"

--- Gun stat rows: kind (format.lua) and the widget name suffix.
--- @type { kind: string, widget: string }[]
local STATS = {
    { kind = "damage", widget = "Damage" },
    { kind = "accuracy", widget = "Accuracy" },
    { kind = "recoil", widget = "Recoil" },
    { kind = "firerate", widget = "FireRate" },
    { kind = "reliability", widget = "Reliability" },
}

--- Text colors (FSlateColor as a table).
--- @type table<string, table>
local COLORS = {
    normal = { SpecifiedColor = { R = 1, G = 1, B = 1, A = 1 }, ColorUseRule = 0 },
    better = { SpecifiedColor = { R = 0.05, G = 0.9, B = 0.05, A = 1 }, ColorUseRule = 0 },
    worse = { SpecifiedColor = { R = 0.9, G = 0.05, B = 0.05, A = 1 }, ColorUseRule = 0 },
}

--- Gap between the white "base →" text and the colored value.
--- @type number
local BASE_GAP = 6

--- Gap between the condition bar's right end and its percent.
--- @type number
local BAR_GAP = 12

--- Gun rows under the stat bars, in order. The first is a blank spacer:
--- the last stat row draws below its own slot.
--- @type string[]
local GUN_ROWS = { "IFDV_Spacer", "IFDV_Value1", "IFDV_Value2", "IFDV_Value3" }

--- Padding of the gun value rows in VB_Stats: indented to line up with
--- the stat icons, and the first one pushed down, clear of Reliability.
--- @type number
local GUN_ROW_INDENT = 12
--- @type number
local GUN_ROW_GAP = 14

--- Simple panel price rows, in order.
--- @type string[]
local SIMPLE_ROWS = { "IFDV_Value1", "IFDV_Value2" }

--- Height the simple panel's row box may reach before it touches the
--- Controls Help button. Measured in game: on the vest the box was 298
--- high and one more 29-high row ended right at the button (run 6).
--- @type number
local SIMPLE_BOX_LIMIT = 324

--- Minimum time between two reads of the numbers during UpdateDurability.
--- @type integer
local REFRESH_MS = 500

--- Per-panel state, by the panel's object path.
--- @type table<string, table>
local states = {}

--- State table for a panel (created on first use).
--- @param panel any either panel
--- @return table|nil
local function stateOf(panel)
    local key = Game.objectPath(panel)
    if not key then
        return nil
    end
    local st = states[key]
    if st == nil then
        st = { rows = {}, rowCount = 0, last = -math.huge }
        states[key] = st
    end
    return st
end

--- Read the numbers that change while the view is open: condition, sell
--- value and weight. Stores them on the state.
--- @param st table panel state (st.item set)
--- @return nil
local function readLive(st)
    local item = st.item
    local current = Game.try(function() return item.Durability end)
    local max = Game.try(function() return item:GetMaxDurability() end)
    st.durability = nil
    if type(current) == "number" and type(max) == "number" and max > 0 then
        st.durability = Format.durability(current, max)
    end
    st.current = Game.try(function() return item:GetSellPrice(false, false) end)
    st.weight = Game.try(function() return item:GetItemWeight(false) end)
    st.base = BaseValues.sell(item)
    st.last = Util.nowMs()
end

--- Work out the stat texts and colors for a gun.
--- @param item any UInventoryItem
--- @return table[] per stat with a value: { widget, baseName, basePart|nil, valuePart, color }
local function gunStatTexts(item)
    local current = BaseValues.weaponStats(item) or {}
    local base = BaseValues.stats(item) or {}
    local list = {}
    for _, stat in ipairs(STATS) do
        local now = current[stat.kind]
        if type(now) == "number" then
            local basePart, valuePart, better = Format.statParts(stat.kind, base[stat.kind], now)
            local color = COLORS.normal
            if better == true then
                color = COLORS.better
            elseif better == false then
                color = COLORS.worse
            end
            table.insert(list, {
                widget = "T_Stat_" .. stat.widget,
                baseName = "IFDV_Base_" .. stat.widget,
                basePart = basePart,
                valuePart = valuePart,
                color = color,
            })
        end
    end
    return list
end

--- Lines for the mod's own rows, from the state's numbers.
--- @param st table panel state
--- @return string[]
local function rowLines(st)
    if type(st.current) ~= "number" then
        return {}
    end
    if st.gun then
        local lines = { " " }
        for _, line in ipairs(Format.valueLines(st.base, st.current, st.weight or 0)) do
            table.insert(lines, line)
        end
        return lines
    end
    return Format.fitPriceLines(st.base, st.current, st.rowCount)
end

--- Show the rows' lines (only rewriting text that changed); hide unused rows.
--- @param st table panel state with st.rows built
--- @return nil
local function writeRows(st)
    local lines = rowLines(st)
    st.written = st.written or {}
    for i, row in ipairs(st.rows) do
        if Util.isValidUObject(row) then
            local line = lines[i]
            if line and line ~= "" then
                if st.written[i] ~= line then
                    TextRows.show(row, line)
                    st.written[i] = line
                end
            elseif st.written[i] ~= false then
                TextRows.hide(row)
                st.written[i] = false
            end
        end
    end
end

--- Write the gun's condition percent next to its bar, if it changed.
--- @param st table panel state
--- @return nil
local function writeBarCondition(st)
    local row = st.barCondition
    if not Util.isValidUObject(row) or not st.barPlaced then
        return
    end
    local text = st.durability or false
    if st.barWritten == text then
        return
    end
    if text then
        TextRows.show(row, text)
    else
        TextRows.hide(row)
    end
    st.barWritten = text
end

--- Write the texts the game owns and may rewrite (stat texts and colors on
--- guns; Condition title and Weight line on simple items). Cheap: runs on
--- every UpdateDurability.
--- @param panel any either panel
--- @param st table panel state
--- @return nil
local function writeGameTexts(panel, st)
    if st.gun then
        for _, entry in ipairs(st.statTexts or {}) do
            local widget = Game.try(function() return panel[entry.widget] end)
            if Util.isValidUObject(widget) then
                widget:SetText(FText(entry.valuePart))
                widget:SetColorAndOpacity(entry.color)
            end
        end
        return
    end
    if st.durability then
        local title = Game.try(function() return panel.T_Condition end)
        if Util.isValidUObject(title) then
            title:SetText(FText("Condition " .. st.durability))
        end
    end
    local weightRow = Game.try(function() return panel.T_Weight end)
    if Util.isValidUObject(weightRow) then
        local shown = Util.fstringToLua(Game.try(function() return weightRow:GetText() end))
        local wanted = Format.weightWithValue(shown, st.current, st.weight)
        if wanted ~= shown then
            weightRow:SetText(FText(wanted))
        end
    end
end

--- Text block whose style the rows copy: the gun panel's magazine name
--- (smaller than the Weight line), else the panel's Weight line.
--- @param panel any either panel
--- @return any|nil UTextBlock
local function rowTemplate(panel)
    local root = Game.try(function() return panel:GetOuter():GetOuter() end)
    local small = root and Game.try(function() return root.Info_Weapon.T_Magazine end)
    if Util.isValidUObject(small) then
        return small
    end
    return Game.try(function() return panel.T_Weight end)
end

--- Forget the rows if any of them is gone (the panel was rebuilt).
--- @param st table panel state
--- @return nil
local function dropStaleRows(st)
    for _, row in ipairs(st.rows) do
        if not Util.isValidUObject(row) then
            st.rows = {}
            return
        end
    end
end

--- Canvas offsets (LTRB) of a widget in a canvas panel, or nil.
--- @param widget any UWidget
--- @return any|nil FMargin with Left, Top, Right, Bottom
local function canvasOffsets(widget)
    local slot = Game.try(function() return widget.Slot end)
    if not Util.isValidUObject(slot) or Game.className(slot) ~= "CanvasPanelSlot" then
        return nil
    end
    return Game.try(function() return slot.LayoutData.Offsets end)
end

--- Place the white "base →" texts just left of each changed stat value.
--- Runs after the stat texts are written (their width sets the position).
--- @param panel any WBP_ItemInfo_Weapon_C
--- @param st table panel state
--- @return nil
local function placeStatBases(panel, st)
    for _, entry in ipairs(st.statTexts or {}) do
        local value = Game.try(function() return panel[entry.widget] end)
        local offsets = value and canvasOffsets(value)
        local canvas = offsets and Game.try(function() return value.Slot.Parent end)
        if Util.isValidUObject(canvas) and Game.className(canvas) == "CanvasPanel" then
            local row = TextRows.ensureInCanvas(panel, canvas, entry.baseName, value)
            if row then
                if entry.basePart then
                    local valueWidth = TextRows.width(value) or 0
                    TextRows.place(row, 1, 0, 1, 0, offsets.Left - valueWidth - BASE_GAP, offsets.Top)
                    row:SetColorAndOpacity(COLORS.normal)
                    TextRows.show(row, entry.basePart)
                else
                    TextRows.hide(row)
                end
            end
        end
    end
end

--- Place the condition percent right of the gun's condition bar (once).
--- @param panel any WBP_ItemInfo_Weapon_C
--- @param st table panel state
--- @return nil
local function placeBarCondition(panel, st)
    if Util.isValidUObject(st.barCondition) and st.barPlaced then
        return
    end
    local bar = Game.try(function() return panel.PB_Durability end)
    local offsets = bar and canvasOffsets(bar)
    local canvas = offsets and Game.try(function() return bar.Slot.Parent end)
    if not Util.isValidUObject(canvas) or Game.className(canvas) ~= "CanvasPanel" then
        Log.debug("bar condition: PB_Durability is not in a canvas")
        return
    end
    local row = TextRows.ensureInCanvas(panel, canvas, "IFDV_BarCondition", rowTemplate(panel))
    if not row then
        return
    end
    st.barCondition = row
    st.barPlaced = false
    st.barWritten = nil
    -- The bar is anchored at the top centre with its centre at Left, so
    -- its right end is Left + width / 2.
    TextRows.place(row, 0.5, 0, 0, 0.5, offsets.Left + offsets.Right / 2 + BAR_GAP, offsets.Top)
    st.barPlaced = true
end

--- Build the gun rows (once) in the stat bars' vertical box.
--- @param panel any WBP_ItemInfo_Weapon_C
--- @param st table panel state
--- @return nil
local function layoutGunRows(panel, st)
    dropStaleRows(st)
    if #st.rows == 0 then
        local anchor = Game.try(function() return panel.PB_Stat_Reliability end)
        local box = anchor and TextRows.verticalBoxAbove(anchor, 4)
        if not box then
            Log.debug("gun rows: no vertical box above the stat bars")
            return
        end
        local template = rowTemplate(panel)
        for _, name in ipairs(GUN_ROWS) do
            local row = TextRows.ensure(panel, box, name, template)
            if row then
                table.insert(st.rows, row)
            end
        end
        st.padded = false
    end
    st.written = {}
    writeRows(st)
    if not st.padded then
        -- Last: SetPadding takes a struct table; if it fails, the rows are
        -- still there, just not indented.
        st.padded = true
        for i, row in ipairs(st.rows) do
            local top = (i == 2) and GUN_ROW_GAP or 0
            row.Slot:SetPadding({ Left = GUN_ROW_INDENT, Top = top, Right = 0, Bottom = 0 })
        end
    end
end

--- Build the simple panel's price rows (once) and show as many as fit
--- above Controls Help for this item.
--- @param panel any WBP_ItemInfo_Simple_C
--- @param st table panel state
--- @return nil
local function layoutSimpleRows(panel, st)
    local weightRow = Game.try(function() return panel.T_Weight end)
    local box = Game.try(function() return weightRow.Slot.Parent end)
    if not Util.isValidUObject(box) or Game.className(box) ~= "VerticalBox" then
        Log.debug("simple rows: Weight is not in a vertical box")
        return
    end
    dropStaleRows(st)
    if #st.rows == 0 then
        local template = rowTemplate(panel)
        for _, name in ipairs(SIMPLE_ROWS) do
            local row = TextRows.ensure(panel, box, name, template)
            if row then
                table.insert(st.rows, row)
            end
        end
    end
    if #st.rows == 0 then
        return
    end
    -- Measure the box without the rows, then one row's height.
    for _, row in ipairs(st.rows) do
        TextRows.hide(row)
    end
    local without = TextRows.height(box) or 0
    TextRows.show(st.rows[1], "Value")
    local rowHeight = (TextRows.height(box) or 0) - without
    st.rowCount = 0
    if rowHeight > 0 then
        st.rowCount = math.max(0, math.min(#st.rows, math.floor((SIMPLE_BOX_LIMIT - without) / rowHeight)))
    end
    st.written = {}
    writeRows(st)
    Log.debug("simple rows: without=%s row=%s limit=%s rows=%d",
        tostring(without), tostring(rowHeight), tostring(SIMPLE_BOX_LIMIT), st.rowCount)
end

--- Lay out everything the mod adds to a panel for the current item.
--- @param panel any either panel
--- @param st table panel state
--- @return nil
local function layout(panel, st)
    if st.gun then
        -- Safest first: the rows use only calls proven in game; canvas
        -- placement passes struct tables, which could fail and end the call.
        layoutGunRows(panel, st)
        placeBarCondition(panel, st)
        st.barWritten = nil
        writeBarCondition(st)
        placeStatBases(panel, st)
    else
        layoutSimpleRows(panel, st)
    end
end

--- Fill (post): read everything for the new item, write it and lay it out.
--- @param panel any either panel
--- @param item any UInventoryItem
--- @param gun boolean panel is the gun panel
--- @return nil
local function onFill(panel, item, gun)
    local st = stateOf(panel)
    if not st then
        return
    end
    st.item = item
    st.gun = gun
    st.relayout = true
    BaseValues.prepare(item, gun)
    readLive(st)
    st.statTexts = gun and gunStatTexts(item) or nil
    writeGameTexts(panel, st)
    layout(panel, st)
end

--- UpdateDurability (post): write the texts again, re-reading the numbers
--- at most every REFRESH_MS; the first call after a Fill lays out again.
--- @param panel any either panel
--- @return nil
local function onUpdateDurability(panel)
    local st = stateOf(panel)
    if not st or not Util.isValidUObject(st.item) then
        return
    end
    if Util.nowMs() - st.last >= REFRESH_MS then
        readLive(st)
        writeRows(st)
        if st.gun then
            writeBarCondition(st)
        end
    end
    writeGameTexts(panel, st)
    if st.relayout then
        st.relayout = false
        layout(panel, st)
    end
end

--- Register the panels' Fill and UpdateDurability hooks once the panels exist.
--- @param root any WBP_ItemInfo_C
--- @return boolean registered any hook just now
local function hookPanels(root)
    local added = false
    for _, field in ipairs({ "Info_Weapon", "Info_Simple" }) do
        local panel = Game.try(function() return root[field] end)
        local path = Util.isValidUObject(panel) and Game.classPath(panel)
        if path then
            local gun = field == "Info_Weapon"
            local fillPath = path .. ":Fill"
            local durabilityPath = path .. ":UpdateDurability"
            local before = Game.isHooked(fillPath) and Game.isHooked(durabilityPath)
            Game.hookOnce(fillPath, function(context, itemParam)
                local self = Util.unwrapParam(context)
                local item = Util.unwrapParam(itemParam)
                if Util.isValidUObject(self) and Util.isValidUObject(item) then
                    onFill(self, item, gun)
                end
            end)
            Game.hookOnce(durabilityPath, function(context)
                local self = Util.unwrapParam(context)
                if Util.isValidUObject(self) then
                    onUpdateDurability(self)
                end
            end)
            if not before then
                added = true
            end
        end
    end
    return added
end

--- Whether an item uses the gun panel.
--- @param item any UInventoryItem
--- @return boolean
local function isWeapon(item)
    local lib = Game.findLibrary("FLItems")
    return lib ~= nil and Game.try(function() return lib:IsWeaponItem(item) end) == true
end

--- ShowInfo (post): hook the panels; the first time, also do what the
--- Fill hook would have done (that Fill ran before the hook existed).
--- @param actor any ABP_ItemInfo_C
--- @return nil
local function onShowInfo(actor)
    local root = Game.try(function() return actor.widgetInfo end)
    if not Util.isValidUObject(root) or not hookPanels(root) then
        return
    end
    local item = Game.try(function() return actor.Item end)
    if not Util.isValidUObject(item) then
        return
    end
    local gun = isWeapon(item)
    local panel = Game.try(function() return gun and root.Info_Weapon or root.Info_Simple end)
    if Util.isValidUObject(panel) then
        onFill(panel, item, gun)
    end
end

--- Attach the ShowInfo hook using a live detail view actor.
--- @param actor any ABP_ItemInfo_C
--- @return nil
local function attach(actor)
    local path = Game.classPath(actor)
    if not path then
        return
    end
    Game.hookOnce(path .. ":ShowInfo", function(context)
        local self = Util.unwrapParam(context)
        if Util.isValidUObject(self) then
            onShowInfo(self)
        end
    end)
end

--- Start: attach to detail view actors as they begin play, and to any that
--- already exist (mod reload while in game).
--- @return nil
function DetailView.install()
    pcall(function()
        RegisterBeginPlayPostHook(function(context)
            local actor = Util.unwrapParam(context)
            if Util.isValidUObject(actor) and Game.className(actor) == INFO_ACTOR_CLASS then
                attach(actor)
            end
        end)
    end)
    local existing = Game.try(function() return FindFirstOf(INFO_ACTOR_CLASS) end)
    if Util.isValidUObject(existing) then
        attach(existing)
    end
end

return DetailView
