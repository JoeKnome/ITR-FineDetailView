--[[
  Text for the numbers the mod adds to the item detail view.

  Pure Lua (no UE4SS), covered by scripts/Test-Config.ps1.
  Formats agreed in docs/superpowers/specs/2026-12-21-fine-detail-view.md.
]]

local Format = {}

--- Arrow between a base and an upgraded value.
--- @type string
Format.ARROW = "\u{2192}"

--- Stats where a lower number is better.
--- @type table<string, boolean>
local LOWER_IS_BETTER = { recoil = true }

--- Decimal places per stat kind.
--- @type table<string, integer>
local STAT_DECIMALS = { damage = 0, accuracy = 0, firerate = 0, reliability = 1, recoil = 1 }

--- Round half away from zero to a number of decimals.
--- @param v number value
--- @param decimals integer places to keep (0 or more)
--- @return number
local function round(v, decimals)
    local m = 10 ^ decimals
    if v >= 0 then
        return math.floor(v * m + 0.5) / m
    end
    return -math.floor(-v * m + 0.5) / m
end

--- Format a number with at most `decimals` places, dropping trailing zeros
--- ("42.2", "100", not "100.0").
--- @param v number value
--- @param decimals integer|nil maximum places (default 0)
--- @return string
function Format.number(v, decimals)
    decimals = decimals or 0
    local r = round(v, decimals)
    if decimals == 0 or r == math.floor(r) then
        return string.format("%d", math.floor(r))
    end
    local s = string.format("%." .. decimals .. "f", r)
    s = s:gsub("0+$", ""):gsub("%.$", "")
    return s
end

--- Durability text: a percent when the max is 100, else "current / max".
--- @param current number current durability
--- @param max number max durability
--- @return string
function Format.durability(current, max)
    if math.abs(max - 100) < 1e-6 then
        return Format.number(current, 1) .. "%"
    end
    return Format.number(current, 1) .. " / " .. Format.number(max, 1)
end

--- Displayed value of a stat, in the stat's own unit.
--- Reliability is stored as a fraction and shown as a percent.
--- @param kind string damage|accuracy|firerate|reliability|recoil
--- @param v number raw value from the game
--- @return string
function Format.statValue(kind, v)
    if kind == "reliability" then
        return Format.number(v * 100, STAT_DECIMALS.reliability) .. "%"
    end
    return Format.number(v, STAT_DECIMALS[kind] or 1)
end

--- Whether a change from base to upgraded is an improvement.
--- @param kind string stat kind
--- @param base number value without upgrades
--- @param upgraded number value with upgrades
--- @return boolean|nil true better, false worse, nil no change
function Format.isBetter(kind, base, upgraded)
    if base == upgraded then
        return nil
    end
    if LOWER_IS_BETTER[kind] then
        return upgraded < base
    end
    return upgraded > base
end

--- Stat row text and its direction.
--- Shows the value alone when there is no base or the two read the same,
--- else "base → upgraded".
--- @param kind string stat kind
--- @param base number|nil value without upgrades (nil when unknown)
--- @param upgraded number value with upgrades
--- @return string text
--- @return boolean|nil better true green, false red, nil normal color
function Format.stat(kind, base, upgraded)
    local now = Format.statValue(kind, upgraded)
    if base == nil then
        return now, nil
    end
    local before = Format.statValue(kind, base)
    if before == now then
        return now, nil
    end
    return before .. " " .. Format.ARROW .. " " .. now, Format.isBetter(kind, base, upgraded)
end

--- Stat text split for two-color display: the base part ("600 →", shown
--- in the normal color) and the value part ("800", colored by direction).
--- @param kind string stat kind
--- @param base number|nil value without upgrades (nil when unknown)
--- @param upgraded number value with upgrades
--- @return string|nil basePart nil when there is no change to show
--- @return string valuePart
--- @return boolean|nil better true green, false red, nil normal color
function Format.statParts(kind, base, upgraded)
    local now = Format.statValue(kind, upgraded)
    if base == nil then
        return nil, now, nil
    end
    local before = Format.statValue(kind, base)
    if before == now then
        return nil, now, nil
    end
    return before .. " " .. Format.ARROW, now, Format.isBetter(kind, base, upgraded)
end

--- Recoil shown for a gun: the larger vertical kick, ignoring its sign.
--- @param minV number VerticalRecoil.Min
--- @param maxV number VerticalRecoil.Max
--- @return number
function Format.recoil(minV, maxV)
    return math.max(math.abs(minV), math.abs(maxV))
end

--- Money as a whole number.
--- @param v number price
--- @return string
function Format.money(v)
    return Format.number(v, 0)
end

--- Sell value per kilogram, or nil when the weight can't divide.
--- @param price number current sell price
--- @param weight number current item weight in kg
--- @return number|nil
function Format.valuePerKg(price, weight)
    if type(weight) ~= "number" or weight <= 0 or type(price) ~= "number" then
        return nil
    end
    return price / weight
end

--- The three value lines for the simple panel (Value/kg dropped when nil).
--- @param base number|nil Value Base (nil when unknown: line dropped)
--- @param current number Value Current
--- @param weight number current weight in kg
--- @return string[]
function Format.valueLines(base, current, weight)
    local lines = {}
    if base ~= nil then
        table.insert(lines, "Value Base: " .. Format.money(base))
    end
    table.insert(lines, "Value Current: " .. Format.money(current))
    local perKg = Format.valuePerKg(current, weight)
    if perKg ~= nil then
        table.insert(lines, "Value/kg: " .. Format.money(perKg))
    end
    return lines
end

--- Price lines (no Value/kg): "Value Base: X", "Value Current: Y".
--- @param base number|nil Value Base (nil when unknown: line dropped)
--- @param current number Value Current
--- @return string[]
function Format.priceLines(base, current)
    local lines = {}
    if base ~= nil then
        table.insert(lines, "Value Base: " .. Format.money(base))
    end
    table.insert(lines, "Value Current: " .. Format.money(current))
    return lines
end

--- Price lines fitted into at most `maxRows` rows: one row holds both
--- (two spaces apart), no rows gives no lines.
--- @param base number|nil Value Base
--- @param current number Value Current
--- @param maxRows integer rows available (0 or more)
--- @return string[]
function Format.fitPriceLines(base, current, maxRows)
    if maxRows <= 0 then
        return {}
    end
    local lines = Format.priceLines(base, current)
    if maxRows == 1 and #lines > 1 then
        return { table.concat(lines, "  ") }
    end
    return lines
end

--- Separator and label of the Value/kg text appended to the Weight line.
--- @type string
Format.PER_KG_SUFFIX = "  Value/kg: "

--- The Weight line with Value/kg after it. Any Value/kg already on the
--- text (from an earlier call) is replaced, so the call can repeat.
--- @param weightText string the line as the game wrote it (or as last written)
--- @param current number|nil Value Current
--- @param weight number|nil current weight in kg
--- @return string
function Format.weightWithValue(weightText, current, weight)
    local at = string.find(weightText, Format.PER_KG_SUFFIX, 1, true)
    if at then
        weightText = string.sub(weightText, 1, at - 1)
    end
    local perKg = Format.valuePerKg(current, weight)
    if perKg == nil then
        return weightText
    end
    return weightText .. Format.PER_KG_SUFFIX .. Format.money(perKg)
end

--- Condition title for the simple panel: "Condition 42.2%".
--- @param current number current durability
--- @param max number max durability
--- @return string
function Format.condition(current, max)
    return "Condition " .. Format.durability(current, max)
end

return Format
