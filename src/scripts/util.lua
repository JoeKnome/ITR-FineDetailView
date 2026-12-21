--[[
  Shared UE4SS / UObject helpers.
  Keep this free of mod policy (no pin rules, no visibility, no I/O paths).
]]

local Util = {}

--- Return whether a value is a live UE4SS UObject (userdata + IsValid()).
--- Never call methods on values that fail this check.
--- @param value any candidate object
--- @return boolean true only when userdata and IsValid() reports true
function Util.isValidUObject(value)
    if type(value) ~= "userdata" then
        return false
    end
    local ok, valid = pcall(function()
        return value.IsValid ~= nil and value:IsValid()
    end)
    return ok and valid == true
end

--- Unwrap UE4SS out-params / shared-ref wrappers that expose `:get()`.
--- Non-userdata values (and userdata without get) are returned unchanged.
--- @param value any hook Context / out-param / plain value
--- @return any unwrapped object or the original value
function Util.unwrapParam(value)
    if value == nil then
        return nil
    end
    if type(value) == "userdata" then
        local ok, got = pcall(function()
            if value.get ~= nil then
                return value:get()
            end
            return nil
        end)
        if ok and got ~= nil then
            return got
        end
    end
    return value
end

--- Best-effort string for an FGameplayTag (or similar) without crashing UE4SS.
--- @param tag any FGameplayTag userdata, string, or nil
--- @return string tag name, or "" on failure
function Util.tagToString(tag)
    if tag == nil then
        return ""
    end
    local ok, s = pcall(function()
        if tag.TagName ~= nil then
            local name = tag.TagName
            if type(name) == "string" then
                return name
            end
            if name.ToString ~= nil then
                return name:ToString()
            end
        end
        if tag.ToString ~= nil then
            return tag:ToString()
        end
        return tostring(tag)
    end)
    if ok and type(s) == "string" then
        return s
    end
    return ""
end

--- Convert an FString (or Lua string) to a Lua string.
--- Never use tostring() on FString — it yields "FString: 0x…".
--- @param value any FString userdata, string, or nil
--- @return string contents, or "" on failure
function Util.fstringToLua(value)
    if value == nil then
        return ""
    end
    if type(value) == "string" then
        return value
    end
    local ok, s = pcall(function()
        if value.ToString ~= nil then
            return value:ToString()
        end
        return nil
    end)
    if ok and type(s) == "string" then
        return s
    end
    return ""
end

--- Short class leaf from GetFullName (e.g. "BP_Foo_C").
--- Prefer this over GetName() — GetName hard-faults on some nullptr instances.
--- @param actor any UObject
--- @return string class leaf, or "" if invalid
function Util.shortClassName(actor)
    if not Util.isValidUObject(actor) then
        return ""
    end
    local ok, full = pcall(function()
        return actor:GetFullName()
    end)
    if not ok or type(full) ~= "string" then
        return ""
    end
    local leaf = string.match(full, "([^%s%.]+)$")
    return leaf or full
end

--- Read a boolean field from a UObject without throwing.
--- @param obj any UObject
--- @param field string property name
--- @return boolean|nil field value, or nil if missing / not boolean
function Util.readBool(obj, field)
    if not Util.isValidUObject(obj) then
        return nil
    end
    local ok, value = pcall(function()
        return obj[field]
    end)
    if ok and type(value) == "boolean" then
        return value
    end
    return nil
end

--- Monotonic-ish millisecond clock for debouncing (os.clock based).
--- @return number milliseconds since Lua VM start (approx)
function Util.nowMs()
    return math.floor(os.clock() * 1000)
end

return Util
