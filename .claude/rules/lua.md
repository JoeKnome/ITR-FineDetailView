---
paths:
  - "src/**/*.lua"
  - "scripts/**/*.lua"
---

# Lua standards

Ported from LootMap's Cursor rule `lua-doc-comments.mdc`.

## Document every function

Every Lua function, **including `local` helpers**, gets LuaLS (EmmyLua) annotations directly above it:

1. A short description of purpose and any non-obvious behavior, constraints or side effects (I/O, hooks, game thread).
2. `--- @param name type` for **every** parameter. Use `any` only when UE4SS userdata really has no better type; `type|nil` when nil is allowed.
3. `--- @return type` for every return value (one line per value).

Module-level public API (`function M.foo`) and module tables are documented the same way. Don't skip "obvious" locals. Keep comments accurate when behavior changes, in the same edit.

```lua
--- Sell value per kilogram, or nil when the weight can't divide.
--- @param price number current sell price in roubles
--- @param weight number current item weight in kg
--- @return number|nil roubles per kg
function Stats.valuePerWeight(price, weight)
```

## Also

- Bump `src/scripts/version.lua` on every shippable edit.
- Console output goes through `Log.debug` (or `Log.always` for the load line, config warnings and hard errors only).
- Never `require` type dumps or `ue4ss-shared` stubs.
- Put logic that doesn't touch UE4SS in a pure module and cover it in `scripts/Test-Config.ps1` (or a sibling test script).
