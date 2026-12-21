--[[
  UE4SS helpers shared by the detail view modules.

  UE4SS 3.0.1 rules these follow (docs/design.md §6):
    - a failed UFunction call ends the whole Lua callback, even inside pcall,
      so only call functions an object's class is known to have
    - struct parameters go in as Lua tables, never as userdata read from a property
    - never call ExecuteInGameThread inside an ExecuteInGameThread callback
]]

local Log = require("log")
local Util = require("util")

local Game = {}

--- Call fn under pcall and return its first result, or nil on error.
--- @param fn function code that may touch UObjects
--- @return any|nil
function Game.try(fn)
    local ok, v = pcall(fn)
    if ok then
        return v
    end
    return nil
end

--- Class name of a UObject, or "?".
--- @param obj any UObject
--- @return string
function Game.className(obj)
    return Game.try(function() return obj:GetClass():GetFName():ToString() end) or "?"
end

--- Object path of a UObject (its full name without the class prefix).
--- @param obj any UObject
--- @return string|nil
function Game.objectPath(obj)
    local full = Game.try(function() return obj:GetFullName() end)
    if type(full) ~= "string" then
        return nil
    end
    return string.match(full, "^%S+%s+(.+)$")
end

--- "/Game/..." asset path of a live object's class, for RegisterHook.
--- @param obj any UObject instance
--- @return string|nil
function Game.classPath(obj)
    local full = Game.try(function() return obj:GetClass():GetFullName() end)
    if type(full) ~= "string" then
        return nil
    end
    return string.match(full, "%s(/.+)$")
end

--- Cached library and config objects, refreshed when they go invalid.
--- @type table<string, any>
local cache = {}

--- Find a static function library default object (e.g. FLItems).
--- @param shortName string class name without the U prefix
--- @return any|nil
function Game.findLibrary(shortName)
    if Util.isValidUObject(cache[shortName]) then
        return cache[shortName]
    end
    for _, path in ipairs({ "/Script/IntoTheRadius.Default__" .. shortName, "/Script/RadiusVR.Default__" .. shortName }) do
        local obj = Game.try(function() return StaticFindObject(path) end)
        if Util.isValidUObject(obj) then
            cache[shortName] = obj
            return obj
        end
    end
    return nil
end

--- Find the live UInfosConfig data asset (not the class default object).
--- @return any|nil
function Game.findInfosConfig()
    if Util.isValidUObject(cache.InfosConfig) then
        return cache.InfosConfig
    end
    local found = Game.try(function() return FindAllOf("InfosConfig") end)
    if type(found) ~= "table" then
        return nil
    end
    for _, obj in pairs(found) do
        if Util.isValidUObject(obj) then
            local full = Game.try(function() return obj:GetFullName() end) or ""
            if not string.find(full, "Default__", 1, true) then
                cache.InfosConfig = obj
                return obj
            end
        end
    end
    return nil
end

--- Build an FGameplayTag parameter as a Lua table (struct userdata can't be
--- passed as a UFunction parameter on UE4SS 3.0.1).
--- @param name string tag name, e.g. "Item.Weapon.Primary.AK"
--- @return table
function Game.tagParam(name)
    if name == nil or name == "" then
        name = "None"
    end
    return { TagName = FName(name) }
end

--- Run fn later on the game thread, as its own callback, so a failed call
--- can only end that step. Scheduled from a timer: never nest
--- ExecuteInGameThread inside another game-thread callback (crashes).
--- @param delayMs integer delay before the step
--- @param label string step name for the debug log
--- @param fn function step body
--- @return nil
function Game.later(delayMs, label, fn)
    ExecuteWithDelay(delayMs, function()
        ExecuteInGameThread(function()
            local ok, err = pcall(fn)
            if not ok then
                Log.debug("%s failed: %s", label, tostring(err))
            end
        end)
    end)
end

--- Hook paths already registered this session.
--- @type table<string, boolean>
local hooked = {}

--- Whether a hook path was registered this session.
--- @param path string class path ":" function name
--- @return boolean
function Game.isHooked(path)
    return hooked[path] == true
end

--- Register a Blueprint post-hook once, if its UFunction is loaded.
--- @param path string class path ":" function name
--- @param callback function hook callback
--- @return boolean registered now or before
function Game.hookOnce(path, callback)
    if hooked[path] then
        return true
    end
    local fn = Game.try(function() return StaticFindObject(path) end)
    if not Util.isValidUObject(fn) then
        Log.debug("%s not loaded yet", path)
        return false
    end
    local ok, err = pcall(RegisterHook, path, callback)
    if not ok then
        Log.always("could not hook %s (%s)", path, tostring(err))
        return false
    end
    hooked[path] = true
    Log.debug("hooked %s", path)
    return true
end

return Game
