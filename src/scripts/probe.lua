--[[
  Read-only probe for the item detail view (dev only, gated by config.probe).

  When the detail view opens on an item (BP_ItemInfo_C:ShowInfo), logs:
    - the item's raw numbers: durability, weight, prices, weapon parameters
      and the UInfosConfig bar maxima
    - every named widget of both panels: class, visibility, desired size,
      canvas slot offsets/anchors, and text, bar percent or active index, so
      the layout and free space can be planned from the log
  Lines also go to probe.log in the mod folder, flushed per line, so a
  crash still leaves a record of the last step.
  It also logs each UpdateDurability call (throttled) to see whether the
  durability bar updates live.

  Nothing is written to the game. Answers the open questions in docs/design.md §5.
]]

local Log = require("log")
local Paths = require("paths")
local Util = require("util")

local Probe = {}

--- Short class name of the actor that owns the detail view widget.
--- @type string
local INFO_ACTOR_CLASS = "BP_ItemInfo_C"

--- Delay after ShowInfo before dumping, so Fill has run and the layout has settled.
--- @type integer
local DUMP_DELAY_MS = 400

--- Minimum gap between two UpdateDurability log lines.
--- @type integer
local DURABILITY_LOG_GAP_MS = 500

--- Hook paths already registered this session.
--- @type table<string, boolean>
local hooked = {}

--- Last UpdateDurability log time.
--- @type number
local lastDurabilityLog = -math.huge

--- Format a number compactly for the log, or "?" when it isn't one.
--- @param v any value to format
--- @return string
local function num(v)
    if type(v) ~= "number" then
        return "?"
    end
    if v == math.floor(v) and math.abs(v) < 1e15 then
        return string.format("%d", v)
    end
    return string.format("%.4g", v)
end

--- Call fn under pcall and return its first result, or nil on error.
--- @param fn function code that may touch UObjects
--- @return any|nil
local function try(fn)
    local ok, v = pcall(fn)
    if ok then
        return v
    end
    return nil
end

--- Convert an FText / FString / FName to a Lua string ("" on failure).
--- @param v any text-like value
--- @return string
local function text(v)
    return Util.fstringToLua(v)
end

--- Object name (FName) of a UObject, or "?".
--- @param obj any UObject
--- @return string
local function objName(obj)
    return try(function() return obj:GetFName():ToString() end) or "?"
end

--- Class name of a UObject, or "?".
--- @param obj any UObject
--- @return string
local function className(obj)
    return try(function() return obj:GetClass():GetFName():ToString() end) or "?"
end

--- "/Game/..." asset path of a live object's class, for RegisterHook.
--- @param obj any UObject instance
--- @return string|nil
local function classPath(obj)
    local full = try(function() return obj:GetClass():GetFullName() end)
    if type(full) ~= "string" then
        return nil
    end
    return string.match(full, "%s(/.+)$")
end

--- Find a static function library default object (e.g. FLItems).
--- @param shortName string class name without U prefix
--- @return any|nil
local function findLibrary(shortName)
    for _, path in ipairs({ "/Script/IntoTheRadius.Default__" .. shortName, "/Script/RadiusVR.Default__" .. shortName }) do
        local obj = try(function() return StaticFindObject(path) end)
        if Util.isValidUObject(obj) then
            return obj
        end
    end
    local obj = try(function() return FindFirstOf(shortName) end)
    if Util.isValidUObject(obj) then
        return obj
    end
    return nil
end

--- Find the live UInfosConfig data asset (not the class default object).
--- @return any|nil
local function findInfosConfig()
    local found = try(function() return FindAllOf("InfosConfig") end)
    if type(found) ~= "table" then
        return nil
    end
    for _, obj in pairs(found) do
        if Util.isValidUObject(obj) then
            local full = try(function() return obj:GetFullName() end) or ""
            if not string.find(full, "Default__", 1, true) then
                return obj
            end
        end
    end
    return nil
end

--- Log the UInfosConfig maxima that scale the stat bars.
--- @return nil
local function dumpInfosConfig()
    local cfg = findInfosConfig()
    if not cfg then
        Log.debug("probe infosConfig: not found")
        return
    end
    local parts = {}
    for _, field in ipairs({ "MaxWeaponDamage", "MaxWeaponShootingStability", "MaxWeaponRecoilForce",
        "MaxWeaponAccuracy", "MaxWeaponFireRate", "MaxDurability", "MaxReliability" }) do
        table.insert(parts, field .. "=" .. num(try(function() return cfg[field] end)))
    end
    Log.debug("probe infosConfig: %s", table.concat(parts, " "))
end

--- Log the raw weapon parameters from GetWeaponInfo().
--- @param item any UInventoryItem
--- @return nil
local function dumpWeaponInfo(item)
    local wi = try(function() return item:GetWeaponInfo() end)
    if wi == nil then
        Log.debug("probe weaponInfo: none")
        return
    end
    local wp = try(function() return wi.WeaponParameters end)
    local ap = try(function() return wi.AccuracyParameters end)
    local rp = try(function() return wi.RecoilParameters end)
    if wp then
        Log.debug("probe weapon: FireRate=%s AmmoDamage=%s Reliability=%s MuzzleVelocity=%s DurabilityDamagePerShot=%s",
            num(try(function() return wp.FireRate end)), num(try(function() return wp.AmmoDamage end)),
            num(try(function() return wp.Reliability end)), num(try(function() return wp.MuzzleVelocity end)),
            num(try(function() return wp.DurabilityDamagePerShot end)))
    end
    if ap then
        Log.debug("probe accuracy: Max=%s Multiplier=%s Run=%s OneHand=%s Durability=%s AutoFire=%s",
            num(try(function() return ap.AccuracyMax end)), num(try(function() return ap.AccuracyMultiplier end)),
            num(try(function() return ap.AccuracyRunCoefficient end)), num(try(function() return ap.AccuracyOneHandCoefficient end)),
            num(try(function() return ap.AccuracyDurabilityCoefficient end)), num(try(function() return ap.AccuracyAutoFireCoefficient end)))
    end
    if rp then
        --- Format an FMinMaxFloat field as "min..max".
        --- @param name string field name on RecoilParameters
        --- @return string
        local function range(name)
            local r = try(function() return rp[name] end)
            if r == nil then
                return "?"
            end
            return num(try(function() return r.Min end)) .. ".." .. num(try(function() return r.Max end))
        end
        Log.debug("probe recoil: InfoPercent=%s V=%s H=%s StabV=%s StabH=%s AutoFire=%s",
            num(try(function() return rp.OverallRecoilInfoPercent end)), range("VerticalRecoil"), range("HorizontalRecoil"),
            range("StabilizedVerticalRecoil"), range("StabilizedHorizontalRecoil"),
            num(try(function() return rp.RecoilAutoFireCoefficient end)))
    end
end

--- Log the item's upgrade tags.
--- @param item any UInventoryItem
--- @return nil
local function dumpUpgrades(item)
    local names = {}
    pcall(function()
        item.Upgrades:ForEach(function(_, tag)
            table.insert(names, Util.tagToString(Util.unwrapParam(tag)))
        end)
    end)
    Log.debug("probe upgrades: %d [%s]", #names, table.concat(names, ", "))
end

--- Log every number the item exposes that the mod may show.
--- @param item any UInventoryItem
--- @return boolean isWeapon true when the item uses the weapon panel
local function dumpItem(item)
    local info = try(function() return item:GetItemInfo() end)
    local name = info and text(try(function() return info.ItemName end)) or "?"
    Log.debug("probe item: %s id=%s", name, Util.tagToString(try(function() return item.ItemId end)))
    Log.debug("probe durability: current=%s max=%s ratio=%s",
        num(try(function() return item.Durability end)), num(try(function() return item:GetMaxDurability() end)),
        num(try(function() return item:GetDurabilityRatio() end)))
    Log.debug("probe weight: total=%s itemOnly=%s",
        num(try(function() return item:GetItemWeight(false) end)), num(try(function() return item:GetItemWeight(true) end)))
    Log.debug("probe sell: withAttachments=%s ignoreIfAttached=%s itemOnly=%s",
        num(try(function() return item:GetSellPrice(false, false) end)),
        num(try(function() return item:GetSellPrice(true, false) end)),
        num(try(function() return item:GetSellPrice(false, true) end)))
    if info then
        local prices = try(function() return info.Prices end)
        local params = try(function() return info.ItemParameters end)
        Log.debug("probe base: BuyPrice=%s SellPriceOverride=%s Weight=%s Durability=%s ChangeWeightFromDurability=%s",
            num(prices and try(function() return prices.BuyPrice end)),
            num(prices and try(function() return prices.SellPriceOverride end)),
            num(params and try(function() return params.Weight end)),
            num(params and try(function() return params.Durability end)),
            tostring(try(function() return info.ChangeWeightFromDurability end)))
    end
    dumpUpgrades(item)

    -- UFLItems:GetStat* are not called: passing tables for their float/int
    -- out params is the prime suspect for the v0.1.2 crash. Bar fills are read
    -- from the PB_Stat_* widgets instead.
    local lib = findLibrary("FLItems")
    local isWeapon = lib and try(function() return lib:IsWeaponItem(item) end)
    Log.debug("probe kind: weapon=%s simple=%s ammoContainer=%s armor=%s",
        tostring(isWeapon), tostring(lib and try(function() return lib:IsSimpleItem(item) end)),
        tostring(lib and try(function() return lib:IsAmmoContainerItem(item) end)),
        tostring(try(function() return item:IsArmorItem() end)))
    return isWeapon == true
end

--- Describe a widget's canvas slot, if it sits in a canvas panel.
--- @param widget any UWidget
--- @return string
local function slotText(widget)
    local slot = try(function() return widget.Slot end)
    if not Util.isValidUObject(slot) then
        return ""
    end
    local cls = className(slot)
    if cls ~= "CanvasPanelSlot" then
        return " slot=" .. cls
    end
    local layout = try(function() return slot.LayoutData end)
    local offsets = layout and try(function() return layout.Offsets end)
    local anchors = layout and try(function() return layout.Anchors end)
    local align = layout and try(function() return layout.Alignment end)
    --- Format an FVector2D as "x,y".
    --- @param v any FVector2D or nil
    --- @return string
    local function v2(v)
        if v == nil then
            return "?"
        end
        return num(try(function() return v.X end)) .. "," .. num(try(function() return v.Y end))
    end
    local anchorText = "?"
    if anchors then
        anchorText = v2(try(function() return anchors.Minimum end)) .. "-" .. v2(try(function() return anchors.Maximum end))
    end
    local offsetText = "?"
    if offsets then
        offsetText = string.format("%s,%s,%s,%s", num(try(function() return offsets.Left end)),
            num(try(function() return offsets.Top end)), num(try(function() return offsets.Right end)),
            num(try(function() return offsets.Bottom end)))
    end
    return string.format(" offsets(LTRB)=%s anchors=%s align=%s z=%s auto=%s",
        offsetText, anchorText, v2(align), num(try(function() return slot.ZOrder end)),
        tostring(try(function() return slot.bAutoSize end)))
end

--- Named child widgets of each panel (property names from the type dumps).
--- Reading named properties avoids walking TArrays or calling panel
--- functions, which crashed or aborted on UE4SS 3.0.1 (docs/design.md §6).
--- @type table<string, string[]>
local PANEL_FIELDS = {
    Info_Weapon = {
        "Background", "CP_Back", "CP_Help", "CP_Locked", "CP_Unlocked", "CP_Magazine", "CP_Silencer",
        "CP_Upgrade_1", "CP_Upgrade_2", "CP_Upgrade_3", "I_Upgrade_1", "I_Upgrade_2", "I_Upgrade_3",
        "PB_Durability", "PB_Durability_Magazine", "PB_Durability_Silencer",
        "PB_Stat_Accuracy", "PB_Stat_Accuracy_Green", "PB_Stat_Accuracy_Red",
        "PB_Stat_Damage", "PB_Stat_Damage_Green", "PB_Stat_Damage_Red",
        "PB_Stat_FireRate", "PB_Stat_FireRate_Green", "PB_Stat_FireRate_Red",
        "PB_Stat_Recoil", "PB_Stat_Recoil_Green", "PB_Stat_Recoil_Red",
        "PB_Stat_Reliability", "PB_Stat_Reliability_Green", "PB_Stat_Reliability_Red",
        "T_Ammo", "T_AmmoCaliber", "T_ItemDescription", "T_ItemName", "T_Magazine", "T_Magazine_Ammo",
        "T_MissionItem", "T_Silencer", "T_Stat_Accuracy", "T_Stat_Damage", "T_Stat_FireRate",
        "T_Stat_Recoil", "T_Stat_Reliability", "T_Upgrade_1", "T_Upgrade_2", "T_Upgrade_3", "T_Weight",
        "WBP_Element_SlotInfo_0", "WBP_Element_SlotInfo_1", "WBP_Element_SlotInfo_2",
        "WBP_Element_SlotInfo_3", "WBP_Element_SlotInfo_4", "WS_Attachments", "WS_Help", "WS_Info",
    },
    Info_Simple = {
        "AmmoInfo", "Anomaly_Img", "AnomalyBox", "ArmorInfo", "Background", "CP_Category", "CP_Locked",
        "CP_Unlocked", "Image", "Image_1", "Image_114", "Image_Damage", "Img_Category", "LockWidgetSwitcher",
        "PanelHelp", "PB_Durability", "PB_Stat_Piercing", "Physical_Img", "PhysicalBox", "T_Ammo",
        "T_AnomalyArmor", "T_CategoryDescription", "T_Condition", "T_DamageModifier", "T_ItemDescription",
        "T_ItemHelp", "T_ItemName", "T_MissionItem", "T_PhysicalArmor", "T_Weight", "WidgetSwitcher_Main",
    },
}

--- Log one widget: class, visibility, desired size, slot layout, and its
--- text, bar percent or active index. Calls only functions every UWidget has,
--- plus GetText / GetActiveWidgetIndex on classes known to have them.
--- @param label string name to print
--- @param widget any UWidget
--- @return nil
local function logWidget(label, widget)
    if not Util.isValidUObject(widget) then
        Log.debug("probe ui %s: missing", label)
        return
    end
    local cls = className(widget)
    local desired = try(function() return widget:GetDesiredSize() end)
    local line = string.format("%s [%s] vis=%s desired=%s,%s%s", label, cls,
        num(try(function() return widget:GetVisibility() end)),
        num(desired and try(function() return desired.X end)), num(desired and try(function() return desired.Y end)),
        slotText(widget))
    if cls == "TextBlock" then
        line = line .. string.format(" text=%q", text(try(function() return widget:GetText() end)))
    elseif cls == "ProgressBar" then
        line = line .. " percent=" .. num(try(function() return widget.Percent end))
    elseif cls == "WidgetSwitcher" then
        line = line .. " active=" .. num(try(function() return widget:GetActiveWidgetIndex() end))
    end
    Log.debug("probe ui %s", line)
end

--- Log the detail view's named widgets, panel by panel.
--- @param actor any ABP_ItemInfo_C
--- @return nil
local function dumpUi(actor)
    local root = try(function() return actor.widgetInfo end)
    if not Util.isValidUObject(root) then
        Log.debug("probe ui: no widgetInfo")
        return
    end
    logWidget("widgetInfo", root)
    logWidget("CP_Info", try(function() return root.CP_Info end))
    for _, panelName in ipairs({ "Info_Weapon", "Info_Simple" }) do
        local panel = try(function() return root[panelName] end)
        logWidget(panelName, panel)
        if Util.isValidUObject(panel) then
            for _, field in ipairs(PANEL_FIELDS[panelName]) do
                logWidget(panelName .. "." .. field, try(function() return panel[field] end))
            end
        end
    end
end

--- Build an FGameplayTag parameter as a Lua table. UE4SS 3.0.1 can't pass
--- struct userdata as a UFunction parameter ("StructData as userdata is not
--- yet implemented"), so structs go in as tables.
--- @param tag any FGameplayTag userdata read from a property
--- @return table
local function tagParam(tag)
    local name = Util.tagToString(tag)
    if name == "" then
        name = "None"
    end
    return { TagName = FName(name) }
end

--- Log the table prices for the item's type (base value candidates).
--- @param item any UInventoryItem
--- @return nil
local function dumpTypePrices(item)
    local cfg = findInfosConfig()
    if not cfg then
        Log.debug("probe typePrices: no InfosConfig")
        return
    end
    local tag = tagParam(try(function() return item.ItemId end))
    Log.debug("probe typePrices: sell=%s buy=%s",
        num(try(function() return cfg:GetTypeSellPrice(tag) end)),
        num(try(function() return cfg:GetTypeBuyPrice(tag) end)))
end

--- Build a fresh default item of the same type and log its numbers: base
--- stats without upgrades and the sell price in new condition.
--- @param item any UInventoryItem
--- @param isWeapon boolean also log its weapon parameters
--- @return nil
local function dumpDefaultItem(item, isWeapon)
    local lib = findLibrary("FLItems")
    if not lib then
        Log.debug("probe defaultItem: no FLItems")
        return
    end
    local tag = tagParam(try(function() return item.ItemId end))
    local holder = tagParam(try(function() return item.HolderID end))
    local fresh = lib:ConstructDefaultItem(tag, "IFDV_probe", {}, holder, 1.0)
    if not Util.isValidUObject(fresh) then
        Log.debug("probe defaultItem: none returned")
        return
    end
    Log.debug("probe defaultItem: durability=%s/%s sell=%s itemOnly=%s weight=%s upgrades=%s",
        num(try(function() return fresh.Durability end)), num(try(function() return fresh:GetMaxDurability() end)),
        num(try(function() return fresh:GetSellPrice(false, false) end)),
        num(try(function() return fresh:GetSellPrice(false, true) end)),
        num(try(function() return fresh:GetItemWeight(false) end)),
        num(try(function() return fresh.Upgrades:GetArrayNum() end)))
    if isWeapon then
        dumpWeaponInfo(fresh)
    end
end

--- Text block the probe added to the simple panel (reused across items).
--- @type any|nil
local testRow = nil

--- Add (once) a test text line to the simple panel's box under Weight,
--- styled like the Weight line, and log where it went.
--- @param actor any ABP_ItemInfo_C
--- @return nil
local function addTestRow(actor)
    local panel = try(function() return actor.widgetInfo.Info_Simple end)
    if not Util.isValidUObject(panel) then
        Log.debug("probe textRow: no Info_Simple")
        return
    end
    local weight = try(function() return panel.T_Weight end)
    local box = weight and try(function() return weight.Slot.Parent end)
    if not Util.isValidUObject(box) then
        Log.debug("probe textRow: T_Weight has no parent")
        return
    end
    Log.debug("probe textRow: T_Weight parent %s [%s]", objName(box), className(box))
    if className(box) ~= "VerticalBox" then
        return
    end
    if not Util.isValidUObject(testRow) then
        -- Construct with T_Weight as the template, so font, color and shadow
        -- are copied by the engine (struct values can't be passed from Lua).
        local cls = StaticFindObject("/Script/UMG.TextBlock")
        local tree = panel.WidgetTree
        Log.debug("probe textRow: constructing (class %s)", tostring(Util.isValidUObject(cls)))
        testRow = StaticConstructObject(cls, tree, FName("IFDV_TestRow"), 0, 0, false, false, weight)
        Log.debug("probe textRow: constructed %s", tostring(Util.isValidUObject(testRow)))
        box:AddChildToVerticalBox(testRow)
        Log.debug("probe textRow: added to %s", objName(box))
    end
    testRow:SetText(FText("Value Current: 168  600 " .. "\u{2192}" .. " 800"))
    Log.debug("probe textRow: text set")
end

--- Run one probe section, logging a marker first so a crash shows which
--- section caused it (probe.log is flushed every line).
--- @param label string section name
--- @param fn function section body
--- @return nil
local function step(label, fn)
    Log.debug("probe step %s", label)
    local ok, err = pcall(fn)
    if not ok then
        Log.debug("probe %s failed: %s", label, tostring(err))
    end
end

--- Dump everything for one detail view actor, safest sections first.
--- @param actor any ABP_ItemInfo_C
--- @return nil
local function dump(actor)
    if not Util.isValidUObject(actor) then
        return
    end
    local item = try(function() return actor.Item end)
    Log.debug("probe ==== detail view %s", objName(actor))
    if not Util.isValidUObject(item) then
        Log.debug("probe item: none on actor")
        return
    end
    local isWeapon = false
    step("item", function() isWeapon = dumpItem(item) end)
    step("infosConfig", dumpInfosConfig)
    step("ui", function() dumpUi(actor) end)
    if isWeapon then
        step("weaponInfo", function() dumpWeaponInfo(item) end)
    end
    Log.debug("probe ==== end of safe steps")
    -- Riskier steps each get their own game-thread callback, so a failed call
    -- (which ends the whole callback) can't hide the others. Scheduled from a
    -- timer, never by calling ExecuteInGameThread inside an ExecuteInGameThread
    -- callback: that crashed the game in runs 2 and 5.
    --- Run one risky step later on the game thread.
    --- @param delayMs integer delay before the step
    --- @param label string step name
    --- @param fn function step body
    --- @return nil
    local function later(delayMs, label, fn)
        ExecuteWithDelay(delayMs, function()
            ExecuteInGameThread(function() step(label, fn) end)
        end)
    end
    if not isWeapon then
        later(100, "textRow", function() addTestRow(actor) end)
    end
    later(300, "typePrices", function() dumpTypePrices(item) end)
    later(500, "defaultItem", function() dumpDefaultItem(item, isWeapon) end)
end

--- Register a Blueprint hook once, if its UFunction is loaded.
--- @param path string Class path ":" function name
--- @param callback function hook callback
--- @return boolean registered now or before
local function hookOnce(path, callback)
    if hooked[path] then
        return true
    end
    local fn = try(function() return StaticFindObject(path) end)
    if not Util.isValidUObject(fn) then
        Log.debug("probe: %s not loaded yet", path)
        return false
    end
    local ok, err = pcall(RegisterHook, path, callback)
    if not ok then
        Log.always("could not hook %s (%s)", path, tostring(err))
        return false
    end
    hooked[path] = true
    Log.debug("probe hooked %s", path)
    return true
end

--- Attach the ShowInfo and UpdateDurability hooks using a live detail view actor.
--- @param actor any ABP_ItemInfo_C
--- @return nil
local function attach(actor)
    local path = classPath(actor)
    if not path then
        return
    end
    hookOnce(path .. ":ShowInfo", function(context)
        local self = Util.unwrapParam(context)
        ExecuteWithDelay(DUMP_DELAY_MS, function()
            ExecuteInGameThread(function()
                pcall(dump, self)
            end)
        end)
    end)
    hookOnce(path .. ":UpdateDurability", function(context)
        local now = Util.nowMs()
        if now - lastDurabilityLog < DURABILITY_LOG_GAP_MS then
            return
        end
        lastDurabilityLog = now
        local self = Util.unwrapParam(context)
        local item = try(function() return self.Item end)
        Log.debug("probe UpdateDurability: current=%s max=%s",
            num(item and try(function() return item.Durability end)),
            num(item and try(function() return item:GetMaxDurability() end)))
    end)
end

--- Start the probe: attach to detail view actors as they begin play, and to
--- any that already exist (mod restart while in game).
--- @return nil
function Probe.install()
    Log.setFile(Paths.modRoot() .. "/probe.log")
    pcall(function()
        RegisterBeginPlayPostHook(function(context)
            local actor = Util.unwrapParam(context)
            if Util.isValidUObject(actor) and className(actor) == INFO_ACTOR_CLASS then
                attach(actor)
            end
        end)
    end)
    local existing = try(function() return FindFirstOf(INFO_ACTOR_CLASS) end)
    if Util.isValidUObject(existing) then
        attach(existing)
    end
    Log.debug("probe installed")
end

return Probe
