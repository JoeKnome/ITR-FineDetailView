--[[
  Central ItemFineDetailView logging.

  Debug lines are gated by config.debugLogs (via Log.setEnabled). When disabled,
  Log.debug is a no-op. The only always-on prints in a shipped build are config
  warnings and the load
  confirmation in main.lua.
]]

local Log = {}

--- Console prefix for every line this mod prints.
--- @type string
Log.PREFIX = "[ItemFineDetailView] "

--- When false, debug logging is a no-op.
--- @type boolean
local enabled = false

--- Optional file that also receives every line, flushed immediately (dev probe).
--- @type file*|nil
local sink = nil

--- Also write every line to a file, truncating it first, and flush after
--- each line so the record survives a game crash. Dev use only.
--- @param path string file to (re)create
--- @return boolean opened
function Log.setFile(path)
    if sink then
        pcall(function() sink:close() end)
        sink = nil
    end
    local f = io.open(path, "w")
    if not f then
        return false
    end
    sink = f
    return true
end

--- Enable or disable debug logging for this session.
--- Call once after ConfigStore.load() with config.debugLogs.
--- @param on boolean|nil truthy enables logging
--- @return nil
function Log.setEnabled(on)
    enabled = on and true or false
end

--- Print a line unconditionally with the mod prefix and a trailing newline.
--- Reserved for the load confirmation and hard errors the player must see.
--- @param fmt string string.format pattern (without trailing newline)
--- @param ... any format arguments
--- @return nil
function Log.always(fmt, ...)
    local ok, msg = pcall(string.format, fmt, ...)
    if not ok then
        msg = "log format error: " .. tostring(msg)
    end
    print(Log.PREFIX .. msg .. "\n")
    if sink then
        pcall(function()
            sink:write(os.date("%H:%M:%S "), msg, "\n")
            sink:flush()
        end)
    end
end

--- Print a debug line when logging is enabled. No-op (no formatting) when disabled.
--- @param fmt string string.format pattern (without trailing newline)
--- @param ... any format arguments
--- @return nil
function Log.debug(fmt, ...)
    if not enabled then
        return
    end
    Log.always(fmt, ...)
end

return Log
