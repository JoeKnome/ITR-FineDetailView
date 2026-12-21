#Requires -Version 5.1
<#
.SYNOPSIS
  Unit tests for the pure Lua modules (ini.lua, config_store.lua), no game needed.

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

os.remove([[$cfgPath]])
print("PASS: ini + config_store")
"@ | Set-Content -Path $testFile -Encoding ASCII

& $lua.Source $testFile
if ($LASTEXITCODE -ne 0) { throw "FAIL: Lua tests exited $LASTEXITCODE" }
