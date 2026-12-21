--[[
  Resolve the deployed mod root (<LuaMods>/ItemFineDetailView) for config.ini.

  First choice: the directory of this script file (debug.getinfo), which does not
  depend on the process working directory. Fallback: the relative candidates
  LootMap uses (ITR runs UE4SS from Content/Paks; CWD is usually Binaries/Win64).
]]

local Paths = {}

--- Deployed mod folder name under LuaMods (must match package and mods.txt).
--- @type string
Paths.MOD_FOLDER = "ItemFineDetailView"

--- Cached mod root once discovered.
--- @type string|nil
local cachedRoot = nil

--- Return whether a directory looks like the deployed mod root.
--- @param dir string directory to probe (forward slashes)
--- @return boolean
local function looksLikeModRoot(dir)
    for _, rel in ipairs({ "/enabled.txt", "/Scripts/main.lua", "/scripts/main.lua" }) do
        local f = io.open(dir .. rel, "r")
        if f then
            f:close()
            return true
        end
    end
    return false
end

--- Derive the mod root from this file's own path (<root>/Scripts/paths.lua).
--- @return string|nil root directory, or nil when the chunk has no file source
local function rootFromScriptPath()
    local ok, info = pcall(debug.getinfo, 1, "S")
    if not ok or type(info) ~= "table" or type(info.source) ~= "string" then
        return nil
    end
    if info.source:sub(1, 1) ~= "@" then
        return nil
    end
    local file = info.source:sub(2):gsub("\\", "/")
    local scriptsDir = file:match("^(.*)/[^/]+$")
    if not scriptsDir then
        return nil
    end
    return scriptsDir:match("^(.*)/[^/]+$")
end

--- Ordered fallback candidates relative to the process working directory.
--- @return string[]
local function relativeCandidates()
    return {
        "./LuaMods/" .. Paths.MOD_FOLDER,
        "../LuaMods/" .. Paths.MOD_FOLDER,
        "../../Content/Paks/LuaMods/" .. Paths.MOD_FOLDER,
        "./Content/Paks/LuaMods/" .. Paths.MOD_FOLDER,
    }
end

--- Resolve and cache the mod root directory.
--- @return string mod root (best-effort first candidate if nothing matched)
function Paths.modRoot()
    if cachedRoot then
        return cachedRoot
    end
    local fromScript = rootFromScriptPath()
    if fromScript and looksLikeModRoot(fromScript) then
        cachedRoot = fromScript
        return cachedRoot
    end
    for _, dir in ipairs(relativeCandidates()) do
        if looksLikeModRoot(dir) then
            cachedRoot = dir
            return cachedRoot
        end
    end
    cachedRoot = fromScript or relativeCandidates()[1]
    return cachedRoot
end

--- Full path to the player-editable config.ini (created on first load).
--- @return string
function Paths.configFile()
    return Paths.modRoot() .. "/config.ini"
end

return Paths
