--[[
  Item Fine Detail View — Into the Radius 1 (UE4SS Lua)

  Entry point only: load config, install hooks, print the load line.
  Design: docs/design.md
]]

local VERSION = require("version")
local Log = require("log")
local ConfigStore = require("config_store")

--- Merged player config (defaults + config.ini, created if missing).
local config = ConfigStore.load()

-- Gate debug logging before any further Log.debug calls. Config warnings
-- print regardless of debugLogs.
Log.setEnabled(config.debugLogs == true)
ConfigStore.logStatus(config)

-- The numbers on the item detail view.
require("detail_view").install()

-- Dev only: read-only probe of the item detail view (docs/design.md §5).
if config.probe then
    require("probe").install()
end

-- Always-on load confirmation (with config warnings, the only unconditional prints).
Log.always("Item Fine Detail View v%s loaded", VERSION)
