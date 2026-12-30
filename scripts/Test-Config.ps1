#Requires -Version 5.1
<#
.SYNOPSIS
  Unit tests for the pure Lua modules (format.lua, ini.lua, config_store.lua), no game needed.

.DESCRIPTION
  Needs a `lua` (5.3/5.4) executable on PATH. Without one it prints SKIP and
  exits 0, so it never blocks a release on a machine without Lua.
  Install option: `winget install DEVCOM.Lua`.
#>
[CmdletBinding()]
param()

$ErrorActionPreference = "Stop"
. (Join-Path $PSScriptRoot "Common.ps1")

$lua = Get-Command lua, lua5.4, lua54 -ErrorAction SilentlyContinue | Select-Object -First 1
if (-not $lua) {
    # winget's DEVCOM.Lua install, for shells started before it was added to PATH.
    $lua = Get-Command (Join-Path $env:LOCALAPPDATA "Programs\Lua\bin\lua.exe") -ErrorAction SilentlyContinue
}
if (-not $lua) {
    Write-Host "SKIP: no lua executable on PATH (winget install DEVCOM.Lua)"
    exit 0
}

$scripts = (Join-Path $script:RepoRoot "src\scripts").Replace("\", "/")
$tmpDir = Join-Path $env:TEMP "$($script:ModInfo.Name)-tests"
New-Item -ItemType Directory -Force -Path $tmpDir | Out-Null
$cfgPath = (Join-Path $tmpDir "config.ini").Replace("\", "/")
$testFile = Join-Path $tmpDir "test_config.lua"

@"
package.path = [[$scripts/?.lua;]] .. package.path
package.preload["paths"] = function()
  return { configFile = function() return [[$cfgPath]] end }
end


-- format
local F = require("format")
local A = F.ARROW
local function is(got, want, msg) assert(got == want, msg .. ": got " .. tostring(got) .. " want " .. tostring(want)) end
is(F.number(42.2, 1), "42.2", "one decimal kept")
is(F.number(100, 1), "100", "trailing zero dropped")
is(F.number(42.25, 1), "42.3", "rounds half up")
is(F.number(0.04, 1), "0", "rounds down to zero")
is(F.number(1625 * 0.71, 0), "1154", "whole number")
is(F.durability(42.2, 100), "42.2%", "percent when max is 100")
is(F.durability(100, 100), "100%", "full")
is(F.durability(82.91, 100), "82.9%", "one decimal")
is(F.durability(42.2, 150), "42.2 / 150", "fraction when max is not 100")
is(F.statValue("damage", 52), "52", "damage whole")
is(F.statValue("firerate", 800), "800", "fire rate whole")
is(F.statValue("reliability", 0.85), "85%", "reliability percent")
is(F.statValue("reliability", 0.875), "87.5%", "reliability one decimal")
is(F.statValue("recoil", 20), "20", "recoil whole")
is(F.statValue("recoil", 17.25), "17.3", "recoil one decimal")
local t, b = F.stat("damage", 52, 52)
is(t, "52", "no change: value alone"); is(b, nil, "no change: normal color")
t, b = F.stat("firerate", 600, 800)
is(t, "600 " .. A .. " 800", "upgrade arrow"); is(b, true, "higher fire rate is better")
t, b = F.stat("recoil", 20, 16)
is(t, "20 " .. A .. " 16", "recoil arrow"); is(b, true, "lower recoil is better")
t, b = F.stat("recoil", 16, 20)
is(b, false, "higher recoil is worse")
t, b = F.stat("accuracy", 65, 60)
is(b, false, "lower accuracy is worse")
t, b = F.stat("damage", nil, 52)
is(t, "52", "unknown base: value alone"); is(b, nil, "unknown base: normal color")
t, b = F.stat("reliability", 0.8501, 0.85)
is(t, "85%", "same after rounding: value alone"); is(b, nil, "same after rounding: normal color")
local bp, vp, bb = F.statParts("firerate", 600, 800)
is(bp, "600 " .. A, "parts: base and arrow"); is(vp, "800", "parts: value"); is(bb, true, "parts: better")
bp, vp, bb = F.statParts("damage", 52, 52)
is(bp, nil, "parts: no change has no base part"); is(vp, "52", "parts: value alone"); is(bb, nil, "parts: normal color")
bp, vp = F.statParts("damage", nil, 52)
is(bp, nil, "parts: unknown base")
is(F.recoil(-15, -20), 20, "recoil max abs")
is(F.recoil(-75, -65), 75, "recoil order does not matter")
is(F.money(1665.4), "1665", "money")
is(F.valuePerKg(1665, 5.459), 1665 / 5.459, "value per kg")
is(F.valuePerKg(10, 0), nil, "zero weight")
is(F.valuePerKg(10, nil), nil, "no weight")
local lines = F.valueLines(400, 168, 2)
is(#lines, 3, "three lines")
is(lines[1], "Value Base: 400", "base line")
is(lines[2], "Value Current: 168", "current line")
is(lines[3], "Value/kg: 84", "per kg line")
lines = F.valueLines(nil, 19, 0)
is(#lines, 1, "unknown base and no weight: current only")
lines = F.fitPriceLines(400, 168, 2)
is(#lines, 2, "prices: two rows")
is(lines[1], "Value Base: 400", "prices: base row")
is(lines[2], "Value Current: 168", "prices: current row")
lines = F.fitPriceLines(400, 168, 1)
is(#lines, 1, "prices: one row")
is(lines[1], "Value Base: 400  Value Current: 168", "prices: share a row")
is(#F.fitPriceLines(400, 168, 0), 0, "prices: no room")
lines = F.fitPriceLines(nil, 19, 1)
is(lines[1], "Value Current: 19", "prices: unknown base")
is(F.weightWithValue("Weight: 2.000 kg.", 168, 2), "Weight: 2.000 kg.  Value/kg: 84", "weight line")
is(F.weightWithValue("Weight: 2.000 kg.  Value/kg: 84", 160, 2), "Weight: 2.000 kg.  Value/kg: 80", "weight line repeat")
is(F.weightWithValue("Weight: 0 kg.", 10, 0), "Weight: 0 kg.", "weight line, no weight")
is(F.condition(42.2, 100), "Condition 42.2%", "condition title")

-- ini
local Ini = require("ini")
local entries, problems = Ini.parse(table.concat({
  "\239\187\191; comment with a BOM before it",
  "# hash comment",
  "[Settings]",
  "SomeKey = 2.5   ; inline comment",
  "probe=\"yes\"",
  "  debugLogs =  true  \r",
  "",
  "not a setting",
  "= 4",
  "someKey = 7",
}, "\n"))
assert(entries.somekey.value == "7", "last duplicate wins, keys case-insensitive")
assert(entries.somekey.line == 10, "line number of the kept entry")
assert(entries.probe.value == "yes", "quotes stripped")
assert(entries.debuglogs.value == "true", "whitespace and CR trimmed")
assert(#problems == 3, "malformed, empty key, duplicate: got " .. #problems)
assert(problems[1]:find("line 8", 1, true), problems[1])
entries, problems = Ini.parse("a = 1\r\nb = x # not a comment without space?\r\n")
assert(entries.a.value == "1", "CRLF file")
assert(entries.b.value == "x", "hash after whitespace starts a comment")
entries = Ini.parse("url = a#b")
assert(entries.url.value == "a#b", "hash without whitespace is part of the value")
entries, problems = Ini.parse("")
assert(next(entries) == nil and #problems == 0, "empty text")

-- config_store
local C = require("config_store")
local function loadText(text)
  local fh = assert(io.open([[$cfgPath]], "wb"))
  fh:write(text)
  fh:close()
  return C.load()
end
local function warned(cfg, needle)
  for _, w in ipairs(cfg.warnings) do
    if w:find(needle, 1, true) then return true end
  end
  return false
end

os.remove([[$cfgPath]])
local cfg = C.load()
assert(cfg.status == "created", "missing file -> created, got " .. cfg.status)
assert(#cfg.warnings == 0, "creating is not a warning")
local fh = assert(io.open([[$cfgPath]], "rb"))
local created = fh:read("a")
fh:close()
assert(created == C.DEFAULT_TEXT, "default file written verbatim")
assert(not created:find("debugLogs", 1, true) and not created:find("probe", 1, true), "dev keys not in the player file")
cfg = C.load()
assert(cfg.status == "loaded" and #cfg.warnings == 0, "created file reads back cleanly")
assert(cfg.debugLogs == false and cfg.probe == false, "dev flags default off")

cfg = loadText("debugLogs = true\nprobe = yes\n")
assert(cfg.debugLogs == true and cfg.probe == true, "dev flags on")
assert(#cfg.warnings == 0, "no warnings for a good config")

cfg = loadText("; nothing set\n")
assert(cfg.debugLogs == false and #cfg.warnings == 0, "missing key is not a warning")

cfg = loadText("debugLog = true\n")
assert(cfg.debugLogs == false, "typo key -> default")
assert(#cfg.warnings == 1 and warned(cfg, "debugLog"), "unknown key warns, naming it")

cfg = loadText("debugLogs = maybe\n")
assert(cfg.debugLogs == false and warned(cfg, "maybe"), "bad boolean -> off + warning")

cfg = loadText("debugLogs true\n")
assert(cfg.debugLogs == false and warned(cfg, "line 1"), "malformed line warns with its line number")

-- A player setting that an existing file lacks is added; the rest stays as it was.
local function onDisk()
  local h = assert(io.open([[$cfgPath]], "rb"))
  local t = h:read("a")
  h:close()
  return t
end
-- There are no player settings yet, so nothing is added; then with a made-up one.
cfg = loadText("; mine\n")
assert(#(cfg.added or {}) == 0 and onDisk() == "; mine\n", "no player settings: file left alone")
assert(C.PLAYER_SETTINGS, "PLAYER_SETTINGS lists the player settings")
table.insert(C.PLAYER_SETTINGS, { key = "sample", lines = { "; sample: a test setting.", "sample = 1" } })
local OLD = C.DEFAULT_TEXT .. "debugLogs = true\r\n"
cfg = loadText(OLD)
assert(table.concat(cfg.added, ",") == "sample", "missing setting is added")
assert(#cfg.warnings == 0 and cfg.debugLogs, "adding is not a warning, other values kept")
local upgraded = onDisk()
assert(upgraded == OLD .. "\r\n; sample: a test setting.\r\nsample = 1\r\n", "added with its comment, existing text untouched")
cfg = C.load()
assert(#cfg.added == 0 and #cfg.warnings == 0 and onDisk() == upgraded, "second load changes nothing, setting is known")

cfg = loadText("")
assert(#cfg.added == 1 and #C.load().warnings == 0, "empty file gets the setting and reads back clean")
cfg = loadText("; sample = 5\n")
assert(#cfg.added == 1, "a commented-out setting is missing")
cfg = loadText("sample 5\n")
assert(#cfg.added == 0 and onDisk() == "sample 5\n", "a setting on an unreadable line is not added")
cfg = loadText("SAMPLE = 5")
assert(#cfg.added == 0 and onDisk() == "SAMPLE = 5", "any letter case counts as present")
loadText("; mine\ndebugLogs = true")
assert(onDisk():find("; mine\ndebugLogs = true\n\n; sample", 1, true) == 1, "no newline at the end, LF file")
local utf16 = "\255\254g\0r\0i\0p\0"
loadText(utf16)
assert(onDisk() == utf16, "UTF-16 file left alone")
-- Read-only file: defaults, no error, no warning.
local realOpen = io.open
io.open = function(path, mode)
  if mode == "ab" then return nil, "Permission denied" end
  return realOpen(path, mode)
end
cfg = loadText("debugLogs = true\n")
io.open = realOpen
assert(cfg.debugLogs and #cfg.added == 0 and #cfg.warnings == 0, "read-only file")
table.remove(C.PLAYER_SETTINGS)

os.remove([[$cfgPath]])
print("PASS: format + ini + config_store")
"@ | Set-Content -Path $testFile -Encoding ASCII

& $lua.Source $testFile
if ($LASTEXITCODE -ne 0) { throw "FAIL: Lua tests exited $LASTEXITCODE" }
