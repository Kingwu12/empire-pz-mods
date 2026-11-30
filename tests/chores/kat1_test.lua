-- Mock test for 70_Kat1Suspension.lua (30 Nov 2026): KI5 General Fixes' KAT1 anti-sinking patch runs at world load even
-- though its sandbox option is off in the save, in either event order; it never stacks; nothing happens without KI5GF or
-- without the KAT1. The KI5GF mock follows ki5gf_kat1_suspension.lua (Enabled -> shipped-values check -> Load once).
-- Run: node tests/chores/runner.js EmpireQoL/42/media/lua/client/70_Kat1Suspension.lua tests/chores/kat1_test.lua
local handlers = {}
local lines = {}
local realprint = print
function print(...) local t = {}; for i = 1, select("#", ...) do t[#t + 1] = tostring((select(i, ...))) end; lines[#lines + 1] = table.concat(t, " ") end
local n, fails = 0, 0
local function expect(name, c, info) n = n + 1; if c then realprint("PASS " .. name) else fails = fails + 1; realprint("FAIL " .. name .. (info and ("  -- " .. info) or "")) end end
local function said() local c = 0; for _, l in ipairs(lines) do if l:find("[EmpireKat1]", 1, true) then c = c + 1 end end return c end

-- the KAT1 script as the game holds it after Loaded(): model scale 0.9 applied to travel and rest length
local script, loads
local function newScript()
  loads = 0
  script = { stiff = 41, damp = 3.88, comp = 4.83, rest = 0.15 * 0.9, travel = 14 * 0.9 }
  function script:getSuspensionStiffness() return self.stiff end
  function script:getSuspensionDamping() return self.damp end
  function script:getSuspensionCompression() return self.comp end
  function script:getSuspensionRestLength() return self.rest end
  function script:getSuspensionTravel() return self.travel end
  function script:getModelScale() return 0.9 end
  function script:Load(name, patch)
    loads = loads + 1
    self.stiff = tonumber(patch:match("suspensionStiffness = ([%d%.]+)"))
    self.damp = tonumber(patch:match("suspensionDamping = ([%d%.]+)"))
    self.travel = tonumber(patch:match("maxSuspensionTravelCm = ([%d%.]+)"))
    self.rest = tonumber(patch:match("suspensionRestLength = ([%d%.]+)"))
  end
end

-- KI5 General Fixes' Apply, reduced to what it does
local function ki5gf()
  KI5GF = {}
  KI5GF.ApplyKat1Suspension = function()
    if not (SandboxVars and SandboxVars.KI5GF and SandboxVars.KI5GF.FixKat1Suspension == true) then return end
    local s = ScriptManager.instance:getVehicle("80manKat1")
    if not s then return end
    if math.abs(s:getSuspensionStiffness() - 100) < 0.005 then return end -- already done
    if math.abs(s:getSuspensionStiffness() - 41) >= 0.005 then return end -- not KI5's shipped values
    s:Load("80manKat1", string.format("{ suspensionStiffness = %s, suspensionDamping = %s, maxSuspensionTravelCm = %s, suspensionRestLength = %s, }",
      100, 4.88, 20 * 0.9, 0.5 * 0.9))
  end
  Events.OnInitGlobalModData.Add(KI5GF.ApplyKat1Suspension)
end

local function reset(withKat1)
  handlers = {}; lines = {}; EmpireKat1 = nil
  Events = { OnInitGlobalModData = { Add = function(f) handlers[#handlers + 1] = f end } }
  newScript()
  ScriptManager = { instance = { getVehicle = function(_, name) if withKat1 and name == "80manKat1" then return script end return nil end } }
  SandboxVars = { KI5GF = { FixKat1Suspension = false } }
end
local function worldInit() for _, h in ipairs(handlers) do h() end end
local function fixed() return script.stiff == 100 and math.abs(script.travel - 18) < 0.01 and math.abs(script.rest - 0.45) < 0.01 end

-- 1. KI5 General Fixes loads first, ours second (its handler runs first and does nothing: option off)
reset(true); ki5gf(); assert(load(SRC, "kat1"))()
expect("nothing before the world loads", loads == 0 and said() == 0)
worldInit()
expect("KI5GF first: the KAT1 gets the anti-sinking suspension", fixed(), string.format("%s/%s/%s", script.stiff, script.travel, script.rest))
expect("patched once", loads == 1)
expect("the option now reads on", SandboxVars.KI5GF.FixKat1Suspension == true)
expect("one console line with before and after", said() == 1 and lines[#lines]:find("save had false", 1, true) ~= nil
  and lines[#lines]:find("travel 12.6 cm", 1, true) ~= nil and lines[#lines]:find("travel 18 cm", 1, true) ~= nil, lines[#lines])

-- 2. ours loads first: we set the option and run their patch; their own handler then sees it done
reset(true); assert(load(SRC, "kat1"))(); ki5gf()
worldInit()
expect("ours first: patched, and only once", fixed() and loads == 1, tostring(loads))

-- 3. a second world-init (or the shared tree loading twice) never stacks
worldInit()
expect("second run changes nothing", fixed() and loads == 1 and said() == 1)

-- 4. the option already on in a save: still patched once, the line says so
reset(true); SandboxVars.KI5GF.FixKat1Suspension = true; ki5gf(); assert(load(SRC, "kat1"))()
worldInit()
expect("option already on: patched once", fixed() and loads == 1 and lines[#lines]:find("save had true", 1, true) ~= nil, lines[#lines])

-- 5. no KI5 General Fixes: nothing touched, no line, no error
reset(true); KI5GF = nil; assert(load(SRC, "kat1"))()
local ok = pcall(worldInit)
expect("no KI5GF: quiet, the truck is left as KI5 ships it", ok and loads == 0 and said() == 0 and SandboxVars.KI5GF.FixKat1Suspension == false
  and EmpireKat1.apply() == false)

-- 6. the KAT1 not installed: the option is not touched
reset(false); ki5gf(); assert(load(SRC, "kat1"))()
worldInit()
expect("no KAT1: option left alone, no line", SandboxVars.KI5GF.FixKat1Suspension == false and said() == 0)

-- 7. KI5GF's patch throws: one line, no error out of the event
reset(true); ki5gf(); KI5GF.ApplyKat1Suspension = function() error("boom") end; assert(load(SRC, "kat1"))()
ok = pcall(worldInit)
expect("a failing patch is reported, not thrown", ok and said() == 1 and lines[#lines]:find("failed", 1, true) ~= nil)

-- 8. no SandboxVars.KI5GF table (an old save): created, patched
reset(true); SandboxVars = {}; ki5gf(); assert(load(SRC, "kat1"))()
worldInit()
expect("no KI5GF sandbox table: created and patched", fixed() and SandboxVars.KI5GF.FixKat1Suspension == true)

realprint(n .. " checks, " .. fails .. " failed")
if fails > 0 then error("kat1: " .. fails .. " failed") end
