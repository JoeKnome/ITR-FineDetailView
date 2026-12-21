--[[
  Numbers read from items: a gun's stats, and the base values (new item,
  no upgrades) the detail view compares against.

  Base values come from the game's own tables (docs/design.md §6, run 6):
    - base sell price: UInfosConfig:GetTypeSellPrice(ItemId)
    - base gun stats: a fresh default item of the same type
      (UFLItems:ConstructDefaultItem), whose GetWeaponInfo() has no upgrades
  Both are cached per item type, so each type is looked up once per session.
]]

local Format = require("format")
local Game = require("game")
local Log = require("log")
local Util = require("util")

local BaseValues = {}

--- Per item type: { sell = number|nil, stats = table|nil }.
--- @type table<string, table>
local cache = {}

--- Item type id as a string ("" when unreadable).
--- @param item any UInventoryItem
--- @return string
function BaseValues.itemId(item)
    return Util.tagToString(Game.try(function() return item.ItemId end))
end

--- A gun's displayed stats from its GetWeaponInfo(), in the game's own units.
--- @param item any UInventoryItem (a gun)
--- @return table|nil stats { damage, accuracy, firerate, reliability, recoil }, fields may be nil
function BaseValues.weaponStats(item)
    local wi = Game.try(function() return item:GetWeaponInfo() end)
    if wi == nil then
        return nil
    end
    local stats = {}
    local wp = Game.try(function() return wi.WeaponParameters end)
    local ap = Game.try(function() return wi.AccuracyParameters end)
    local rp = Game.try(function() return wi.RecoilParameters end)
    if wp then
        stats.damage = Game.try(function() return wp.AmmoDamage end)
        stats.firerate = Game.try(function() return wp.FireRate end)
        stats.reliability = Game.try(function() return wp.Reliability end)
    end
    if ap then
        stats.accuracy = Game.try(function() return ap.AccuracyMax end)
    end
    local v = rp and Game.try(function() return rp.VerticalRecoil end)
    local minV = v and Game.try(function() return v.Min end)
    local maxV = v and Game.try(function() return v.Max end)
    if type(minV) == "number" and type(maxV) == "number" then
        stats.recoil = Format.recoil(minV, maxV)
    end
    return stats
end

--- Look up and cache the base values for an item's type. Makes UFunction
--- calls that may fail, so run it as its own game-thread step.
--- @param item any UInventoryItem
--- @param isWeapon boolean also build a default item for base gun stats
--- @return nil
function BaseValues.prepare(item, isWeapon)
    local id = BaseValues.itemId(item)
    if id == "" then
        return
    end
    local entry = cache[id]
    if entry == nil then
        entry = {}
        cache[id] = entry
    end
    if entry.sell == nil and not entry.sellTried then
        entry.sellTried = true
        local cfg = Game.findInfosConfig()
        if cfg then
            local sell = cfg:GetTypeSellPrice(Game.tagParam(id))
            if type(sell) == "number" and sell > 0 then
                entry.sell = sell
            end
        end
        Log.debug("base sell %s = %s", id, tostring(entry.sell))
    end
    if isWeapon and entry.stats == nil and not entry.statsTried then
        entry.statsTried = true
        local lib = Game.findLibrary("FLItems")
        if lib then
            local fresh = lib:ConstructDefaultItem(Game.tagParam(id), "IFDV_base", {}, Game.tagParam("None"), 1.0)
            if Util.isValidUObject(fresh) then
                entry.stats = BaseValues.weaponStats(fresh)
            end
        end
        Log.debug("base stats %s ready=%s", id, tostring(entry.stats ~= nil))
    end
end

--- Cached base sell price for the item's type, or nil.
--- @param item any UInventoryItem
--- @return number|nil
function BaseValues.sell(item)
    local entry = cache[BaseValues.itemId(item)]
    return entry and entry.sell
end

--- Cached base gun stats for the item's type, or nil.
--- @param item any UInventoryItem
--- @return table|nil
function BaseValues.stats(item)
    local entry = cache[BaseValues.itemId(item)]
    return entry and entry.stats
end

return BaseValues
