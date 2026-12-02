-- Mock test for 48_QuickReplace.lua: one visible action, one allocator, no queue.
local handlers = {}
Events = setmetatable({}, { __index = function(t, name)
  local e = { Add = function(fn) handlers[name] = handlers[name] or {}; handlers[name][#handlers[name] + 1] = fn end,
              Remove = function() end }
  rawset(t, name, e); return e
end })
local function fire(name, ...) for _, fn in ipairs(handlers[name] or {}) do fn(...) end end

local output, halos = {}, {}
local realprint = print
function print(...) local row = {}; for i = 1, select("#", ...) do row[#row + 1] = tostring(select(i, ...)) end; output[#output + 1] = table.concat(row, " ") end
local function lineWith(text) for _, line in ipairs(output) do if line:find(text, 1, true) then return line end end end

HaloTextHelper = { addTextWithArrow = function(_, text) halos[#halos + 1] = text end,
  getColorWhite = function() return "white" end }

local player, vehicle = {}, {}
function getSpecificPlayer() return player end
ISVehicleMenu = { getVehicleToInteractWith = function() return vehicle end }
local cachedCalls, freshCalls = 0, 0
function EmpireQoL_BaseContainersCached() cachedCalls = cachedCalls + 1; return { {} } end
function EmpireQoL_BaseContainers() freshCalls = freshCalls + 1; return { {} } end

local calls, pending = 0, nil
EmpireQoL_QuickRepair = function(p, v, step, session)
  calls = calls + 1
  pending = session.onDone
  return nil -- stand in for a future asynchronous server transaction
end

assert(load(SRC, "quickreplace"))()
local checks, failed = 0, 0
local function expect(name, value)
  checks = checks + 1
  if value then realprint("PASS " .. name) else failed = failed + 1; realprint("FAIL " .. name) end
end

expect("exports one public vehicle command", type(EmpireQoL_FixVehicle) == "function")
expect("the old replacement export is only a compatibility alias", EmpireQoL_QuickReplace == EmpireQoL_FixVehicle)

local ctx = { options = {} }
function ctx:addOption(label, p, fn, v) self.options[#self.options + 1] = { label = label, p = p, fn = fn, v = v } end
fire("OnFillWorldObjectContextMenu", 0, ctx, {}, false)
expect("right-click shows exactly one Quick fix vehicle option", #ctx.options == 1 and ctx.options[1].label == "Empire: Quick fix vehicle")
expect("right-click uses only the cheap cached base-presence read", cachedCalls == 1 and freshCalls == 0)

ctx.options[1].fn(ctx.options[1].p, ctx.options[1].v)
expect("a click invokes the unified allocator immediately", calls == 1 and type(pending) == "function")
EmpireQoL_FixVehicle(player, vehicle)
expect("a second click is blocked while the transaction is active", calls == 1 and halos[#halos] == "Quick fix vehicle is already running")
pending()
expect("completion clears the active guard", lineWith("QuickFixVehicle: complete") ~= nil)
EmpireQoL_FixVehicle(player, vehicle)
expect("the command can run again after completion", calls == 2)
expect("there is no timed queue or OnTick replacement watcher", ISTimedActionQueue == nil and #(handlers.OnTick or {}) == 0)

-- Synchronous allocator: onDone runs inside the call and the result is returned.
EmpireQoL_QuickRepair = function(_, _, _, session)
  calls = calls + 1; session.onDone({ repaired = 3 }); return { repaired = 3 }
end
pending() -- finish the second mocked asynchronous run
local result = EmpireQoL_FixVehicle(player, vehicle)
expect("synchronous workshop result is returned to callers", result and result.repaired == 3)

realprint(string.format("%d checks, %d failed", checks, failed))
if failed > 0 then os.exit(1) end
