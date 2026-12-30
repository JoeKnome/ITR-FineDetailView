--[[
  Load the player's config.ini and merge it over hard defaults.

  The zip ships no config file. On first load, when config.ini is missing,
  the mod writes a commented default file, so later updates never overwrite
  the player's values. A player setting that an existing file lacks (a new one
  after an update) is added to it at its default. A value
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

--- Recognised dev settings, by lowercased name.
--- @type table<string, boolean>
local DEV_KEYS = {
    debuglogs = true,
    probe = true,
}

--- Player settings as written to config.ini, in order: each with its comment
--- and default value. None yet. One that an existing file lacks is added to it,
--- so a new setting only needs an entry here (plus its parsing). Public for the
--- unit tests.
--- @type { key: string, lines: string[] }[]
ConfigStore.PLAYER_SETTINGS = {}

--- Settings as config.ini text: each after a blank line.
--- @param settings { key: string, lines: string[] }[]
--- @param newline string line ending
--- @return string
local function render(settings, newline)
    local parts = {}
    for _, setting in ipairs(settings) do
        table.insert(parts, newline .. table.concat(setting.lines, newline) .. newline)
    end
    return table.concat(parts)
end

--- Text of the config.ini written on first load. Player settings only.
--- @type string
ConfigStore.DEFAULT_TEXT = table.concat({
    "; Fine Detail View settings",
    "; Change a value, save, then restart the game (or UE4SS mods).",
    ";",
    "; There are no player settings yet.",
    "",
}, "\r\n") .. render(ConfigStore.PLAYER_SETTINGS, "\r\n")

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

--- Player settings an existing config.ini doesn't have. One that is there on a
--- line that can't be read (no =) doesn't count as missing: once the player
--- fixes that line, an added one would override it.
--- @param text string file contents
--- @param entries table<string, IniEntry> its readable settings
--- @return { key: string, lines: string[] }[]
local function missingSettings(text, entries)
    local mentioned = {}
    for line in text:gsub("^\239\187\191", ""):gmatch("[^\r\n]+") do
        local word = line:match("^%s*([%w_]+)")
        if word then
            mentioned[word:lower()] = true
        end
    end
    local missing = {}
    for _, setting in ipairs(ConfigStore.PLAYER_SETTINGS) do
        local lower = setting.key:lower()
        if not entries[lower] and not mentioned[lower] then
            table.insert(missing, setting)
        end
    end
    return missing
end

--- Add settings to the end of an existing config.ini. Only appends, so what
--- the player wrote can't be lost. Without write access nothing changes and
--- the defaults apply anyway.
--- @param path string filesystem path
--- @param text string its current contents
--- @param settings { key: string, lines: string[] }[]
--- @return boolean written
local function appendSettings(path, text, settings)
    if text:find("\0", 1, true) then
        return false -- saved as UTF-16: plain text would garble it
    end
    local newline = (text:find("\r\n", 1, true) or not text:find("\n", 1, true)) and "\r\n" or "\n"
    local f = io.open(path, "ab")
    if not f then
        return false
    end
    local lead = (text == "" or text:sub(-1) == "\n") and "" or newline
    local ok = f:write(lead .. render(settings, newline))
    return f:close() == true and ok ~= nil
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

--- Load config.ini (creating it with defaults when missing, and adding player
--- settings it lacks); always returns a complete config table. Does not log;
--- call ConfigStore.logStatus after Log.setEnabled.
--- @return { debugLogs: boolean, probe: boolean, configPath: string, status: "loaded"|"created"|"missing", added: string[], warnings: string[] }
function ConfigStore.load()
    local cfg = {
        debugLogs = HARD_DEFAULTS.debugLogs,
        probe = HARD_DEFAULTS.probe,
        configPath = Paths.configFile(),
        status = "loaded",
        added = {},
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

    local missing = missingSettings(text, entries)
    if #missing > 0 and appendSettings(cfg.configPath, text, missing) then
        for _, setting in ipairs(missing) do
            table.insert(cfg.added, setting.key)
        end
    end

    local known = {}
    for lower in pairs(DEV_KEYS) do
        known[lower] = true
    end
    for _, setting in ipairs(ConfigStore.PLAYER_SETTINGS) do
        known[setting.key:lower()] = true
    end
    for lower, entry in pairs(entries) do
        if not known[lower] then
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
    if #cfg.added > 0 then
        Log.debug("config.ini: added %s", table.concat(cfg.added, ", "))
    end
    Log.debug("probe=%s", tostring(cfg.probe))
end

return ConfigStore
