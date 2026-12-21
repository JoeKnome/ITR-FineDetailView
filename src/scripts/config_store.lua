--[[
  Load the player's config.ini and merge it over hard defaults.

  The zip ships no config file. On first load, when config.ini is missing,
  the mod writes a commented default file, so later updates never overwrite
  the player's value. Missing settings fall back to defaults silently. A value
  that isn't usable, an unknown setting name (likely a typo) or a line that
  can't be read falls back too, with a player-facing warning printed even
  with debugLogs off. Loading never throws.
]]

local Paths = require("paths")
local Log = require("log")
local Ini = require("ini")

local ConfigStore = {}

--- Built-in defaults when config.ini is missing or incomplete.
--- debugLogs and probe are dev-only (not in the generated file) and default off.
local HARD_DEFAULTS = {
    debugLogs = false,
    probe = false,
}

--- Recognised settings, by lowercased name.
--- @type table<string, boolean>
local KNOWN_KEYS = {
    debuglogs = true,
    probe = true,
}

--- Text of the config.ini written on first load. Player settings only.
--- @type string
ConfigStore.DEFAULT_TEXT = table.concat({
    "; Item Fine Detail View settings",
    "; Change a value, save, then restart the game (or UE4SS mods).",
    ";",
    "; There are no player settings yet.",
    "",
}, "\r\n")

--- Read a whole file.
--- @param path string filesystem path
--- @return string|nil text contents, or nil when the file can't be opened
local function readFile(path)
    local f = io.open(path, "rb")
    if not f then
        return nil
    end
    local text = f:read("a")
    f:close()
    return text or ""
end

--- Write the default config file.
--- @param path string filesystem path
--- @return boolean written
--- @return string|nil err reason when not written
local function writeDefault(path)
    local f, err = io.open(path, "wb")
    if not f then
        return false, tostring(err)
    end
    local ok, writeErr = f:write(ConfigStore.DEFAULT_TEXT)
    f:close()
    if not ok then
        return false, tostring(writeErr)
    end
    return true, nil
end

--- Parse a true/false setting.
--- @param entry IniEntry the setting's entry
--- @param warnings string[] list to append a warning to
--- @return boolean value (false when unreadable)
local function parseBool(entry, warnings)
    local v = entry.value:lower()
    if v == "true" or v == "yes" or v == "on" or v == "1" then
        return true
    end
    if v == "false" or v == "no" or v == "off" or v == "0" or v == "" then
        return false
    end
    table.insert(warnings, string.format(
        "config.ini line %d: %s = %q is not true or false; using false", entry.line, entry.key, entry.value))
    return false
end

--- Load config.ini (creating it with defaults when missing); always returns a
--- complete config table. Does not log; call ConfigStore.logStatus after Log.setEnabled.
--- @return { debugLogs: boolean, probe: boolean, configPath: string, status: "loaded"|"created"|"missing", warnings: string[] }
function ConfigStore.load()
    local cfg = {
        debugLogs = HARD_DEFAULTS.debugLogs,
        probe = HARD_DEFAULTS.probe,
        configPath = Paths.configFile(),
        status = "loaded",
        warnings = {},
    }

    local text = readFile(cfg.configPath)
    if text == nil then
        local written, err = writeDefault(cfg.configPath)
        if not written then
            cfg.status = "missing"
            table.insert(cfg.warnings, string.format(
                "could not create config.ini (%s); using defaults", tostring(err)))
            return cfg
        end
        cfg.status = "created"
        text = ConfigStore.DEFAULT_TEXT
    end

    local entries, problems = Ini.parse(text)
    for _, problem in ipairs(problems) do
        table.insert(cfg.warnings, "config.ini " .. problem)
    end
    for lower, entry in pairs(entries) do
        if not KNOWN_KEYS[lower] then
            table.insert(cfg.warnings, string.format(
                "config.ini line %d: unknown setting %q (ignored; check the spelling)", entry.line, entry.key))
        end
    end

    if entries.debuglogs then
        cfg.debugLogs = parseBool(entries.debuglogs, cfg.warnings)
    end
    if entries.probe then
        cfg.probe = parseBool(entries.probe, cfg.warnings)
    end
    return cfg
end

--- Print config warnings (always) and status lines (debug only).
--- Call once after Log.setEnabled.
--- @param cfg table result of ConfigStore.load
--- @return nil
function ConfigStore.logStatus(cfg)
    for _, warning in ipairs(cfg.warnings or {}) do
        Log.always("WARNING: %s", warning)
    end
    Log.debug("config %s: %s", cfg.status, tostring(cfg.configPath))
    Log.debug("probe=%s", tostring(cfg.probe))
end

return ConfigStore
