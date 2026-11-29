-- Empire QoL :: 50_Cheats.lua  (28 Nov 2026, B42.22)
-- King: "how do i cheat in items did you also make our own?"  (and earlier: "i just want to cheat in the big truck")
-- No debug flag needed. The game's own cheat windows are ordinary Lua UIs that the debug menu merely hides
-- behind -debug; opening them needs no debug check (ISItemsListViewer.OnOpenPanel, ISSpawnVehicleUI:new), and
-- what they call in single player (instanceItem + AddItem, addVehicle) has no debug gate in the 42.22.2 jar.
-- This file is only the door: a right-click submenu and two keys. No per-frame work.
--   Numpad 4  Item list: type a name in the filter box, double-click an item to add it, right-click for x2/x5/xN.
--             Lists every item of every enabled mod (screwdriver, Marz guns, ammo cartons...). The first open
--             builds the list of all items, so allow a second.
--   Numpad 6  Spawn vehicle window: pick a vehicle (Tatra815 and the rest), Spawn puts it next to you;
--             Get Key gives the key of the vehicle beside you, Repair fixes it.
--   Right-click > Empire: Cheats > the same two, plus a switch for "zombies attack my walls" (below).
--   Walls switch: ZombieLore.ThumpOnConstruction. OFF = zombies leave player-built walls, fences and doors alone
--   (the base stays up while you are away; zombies only chase you). Same call the game's own sandbox panel uses
--   (getSandboxOptions():set + toLua), so it persists in the save like the debug Sandbox panel would.

EmpireCheats = EmpireCheats or {}
local C = EmpireCheats
local vehUI = nil

function C.openItems()
    if not (ISItemsListViewer and ISItemsListViewer.OnOpenPanel) then
        print("[EmpireCheats] ISItemsListViewer is missing in this build")
        return false
    end
    ISItemsListViewer.OnOpenPanel()
    return true
end

function C.openVehicles()
    if not (ISSpawnVehicleUI and ISSpawnVehicleUI.new) then
        print("[EmpireCheats] ISSpawnVehicleUI is missing in this build")
        return false
    end
    local p = getSpecificPlayer(0)
    if not p then return false end
    if vehUI then pcall(function() vehUI:destroy() end) end   -- one window at a time
    vehUI = ISSpawnVehicleUI:new(0, 0, 200, 300, p)
    vehUI:initialise()
    vehUI:addToUIManager()
    return true
end

local THUMP = "ZombieLore.ThumpOnConstruction"

local function say(player, msg, kind)
    if player then
        pcall(function()
            local c = HaloTextHelper.getColorWhite()
            if kind == "ok" then c = HaloTextHelper.getColorGreen()
            elseif kind == "bad" then c = HaloTextHelper.getColorRed() end
            HaloTextHelper.addTextWithArrow(player, msg, "[br/]", false, c)
        end)
    end
    print("[EmpireCheats] " .. msg)
end

-- true = zombies can destroy player builds, false = they leave them alone, nil = unknown
function C.thumpOn()
    local v
    pcall(function() v = getSandboxOptions():getOptionByName(THUMP):getValue() end)
    return v
end

function C.setThump(player, on)
    local ok = pcall(function()
        local so = getSandboxOptions()
        so:getOptionByName(THUMP):setValue(on)
        so:set(THUMP, on)
        so:toLua()
    end)
    local now = C.thumpOn()
    if ok and now == on then
        say(player, on and "Zombies attack your walls again" or "Zombies now leave your walls alone", "ok")
    else
        say(player, "Could not change the walls setting (see console)", "bad")
    end
    return ok and now == on
end

function C.toggleThump(player)
    local cur = C.thumpOn()
    if cur == nil then say(player, "Walls setting not found in this build", "bad"); return false end
    return C.setThump(player, not cur)
end

Events.OnFillWorldObjectContextMenu.Add(function(playerNum, context, worldobjects, test)
    if test then return end
    local p = getSpecificPlayer(playerNum)
    if not p then return end
    local opt = context:addOption("Empire: Cheats")
    local sub = ISContextMenu:getNew(context)
    context:addSubMenu(opt, sub)
    sub:addOption("Item list (search, double-click adds)", p, C.openItems)
    sub:addOption("Spawn a vehicle (key + repair buttons)", p, C.openVehicles)
    local cur = C.thumpOn()
    if cur ~= nil then
        sub:addOption(cur and "Zombies attack my walls: ON (click: leave them alone)"
                          or "Zombies leave my walls alone: ON (click: attack again)", p, C.toggleThump)
    end
    if C.toggleEasyAim then
        sub:addOption(C.easyAimOn() and "Easy aim: ON (click: normal shooting)"
                                      or "Easy aim: OFF (click: guns hit 80%+)", p, C.toggleEasyAim)
    end
end)

Events.OnKeyPressed.Add(function(key)
    local k4, k6 = 75, 77   -- lwjgl KEY_NUMPAD4 / KEY_NUMPAD6
    pcall(function()
        if Keyboard and Keyboard.KEY_NUMPAD4 then k4 = Keyboard.KEY_NUMPAD4 end
        if Keyboard and Keyboard.KEY_NUMPAD6 then k6 = Keyboard.KEY_NUMPAD6 end
    end)
    if key == k4 then pcall(C.openItems) elseif key == k6 then pcall(C.openVehicles) end
end)

-- Delete a vehicle (29 Nov 2026, King: "i need to delete that tatra its just not running"). The one vanilla
-- would interact with (the vehicle beside you), never the one you sit in. The first press names it and arms
-- for 10 s; the second press removes it and everything in it.
local armed = nil   -- { id = vehicle id, untilMs = timestamp }
local function vehLabel(veh)
    local name = "vehicle"
    pcall(function()
        local s = veh:getScript():getName()
        local t = getText("IGUI_VehicleName" .. s)
        name = (t and t ~= "" and t ~= "IGUI_VehicleName" .. s) and t or s
    end)
    return name
end
local function nowMs() local t = 0; pcall(function() t = getTimestampMs() end); return t end

function C.deleteNearest(player)
    player = player or getSpecificPlayer(0)
    if not player then return false end
    local inside = nil
    pcall(function() inside = player:getVehicle() end)
    if inside then say(player, "Get out first: I won't delete the vehicle you're in.", "bad"); return false end
    local veh = nil
    pcall(function() veh = ISVehicleMenu.getVehicleToInteractWith(player) end)
    if not veh then say(player, "Stand right next to the vehicle you want deleted.", "bad"); return false end
    local id = nil
    pcall(function() id = veh:getId() end)
    local label = vehLabel(veh)
    if not (armed and armed.id == id and nowMs() <= armed.untilMs) then
        armed = { id = id, untilMs = nowMs() + 10000 }
        say(player, "Delete the " .. label .. " and everything in it? Press Delete vehicle again within 10 s.", "bad")
        return false
    end
    armed = nil
    local ok = false
    if not (isClient and isClient()) then ok = pcall(function() veh:permanentlyRemove() end) end
    if not ok then ok = pcall(function() sendClientCommand(player, "vehicle", "remove", { vehicle = id }) end) end
    say(player, ok and ("Deleted the " .. label .. ".") or ("Could not delete the " .. label .. "."), ok and "ok" or "bad")
    return ok
end

-- ---- Spawn furniture by name (29 Nov 2026) --------------------------------------------------------------
-- King: "i saw this wood top workbench literally in game ... when i search it in the list nothing shows up".
-- Furniture is not an item script. The game makes the pick-up item from the tile you lift
-- (instanceItem("Moveables.Moveable") + item:ReadFromWorldSprite(sprite), as its own debug menu does), so the
-- item list never shows tables, workbenches or shelves. This searches every moveable tile by the name you see
-- when you pick it up (GroupName + CustomName, read the way ISMoveableSpriteProps.new reads them) and puts the
-- one you choose in your inventory; right-click it there > Place. The list is built on the first search only.
local furnIndex = nil

local function moveableName(raw)
    local s = raw
    pcall(function() local t = Translator.getMoveableDisplayName(raw); if t and t ~= "" then s = t end end)
    return s
end

function C.furnitureIndex()
    if furnIndex then return furnIndex end
    local list, seen = {}, {}
    local world = getWorld()
    local sets = nil
    pcall(function() sets = world:getAllTilesName() end)
    if not sets then return list end
    for i = 0, sets:size() - 1 do
        pcall(function()
            local tiles = world:getAllTiles(sets:get(i))
            for j = 0, tiles:size() - 1 do
                local sn = tiles:get(j)
                if type(sn) ~= "string" then sn = sn:getName() end
                local spr = getSprite(sn)
                local props = spr and spr:getProperties()
                if props and props:has("IsMoveAble") and props:has("CustomName") then
                    local raw = (props:has("GroupName") and (props:get("GroupName") .. " ") or "") .. props:get("CustomName")
                    if not seen[raw] then
                        seen[raw] = true
                        local nm = moveableName(raw)
                        list[#list + 1] = { name = nm, key = (nm .. " " .. raw):lower(), sprite = sn }
                    end
                end
            end
        end)
    end
    table.sort(list, function(a, b) return a.name < b.name end)
    furnIndex = list
    print("[EmpireCheats] furniture list built: " .. #list .. " pieces")
    return list
end

-- every word of the query must appear in the name ("wood workbench" finds "Wood Top Workbench")
function C.findFurniture(query, max)
    local words = {}
    for w in tostring(query or ""):lower():gmatch("%S+") do words[#words + 1] = w end
    local out = {}
    if #words == 0 then return out end
    for _, e in ipairs(C.furnitureIndex()) do
        local hit = true
        for _, w in ipairs(words) do
            if not e.key:find(w, 1, true) then hit = false; break end
        end
        if hit then
            out[#out + 1] = e
            if #out >= (max or 30) then break end
        end
    end
    return out
end

function C.spawnFurniture(player, sprite, label)
    player = player or getSpecificPlayer(0)
    if not (player and sprite) then return false end
    local item = nil
    local ok = pcall(function()
        item = instanceItem("Moveables.Moveable")
        item:ReadFromWorldSprite(sprite)
    end)
    if not (ok and item) then say(player, "Could not make " .. tostring(label or sprite) .. ".", "bad"); return false end
    player:getInventory():AddItem(item)
    say(player, "Added " .. tostring(label or sprite) .. ". Right-click it in your inventory > Place.", "ok")
    return true
end

local function onFurnitureName(target, button, playerNum)
    if button.internal ~= "OK" then return end
    local p = getSpecificPlayer(playerNum or 0)
    local q = nil
    pcall(function() q = button.parent.entry:getText() end)
    if not (p and q) then return end
    local hits = C.findFurniture(q, 30)
    if #hits == 0 then
        say(p, "No furniture called \"" .. q .. "\". Try one word, like workbench.", "bad")
        return
    end
    if #hits == 1 then C.spawnFurniture(p, hits[1].sprite, hits[1].name); return end
    local menu = ISContextMenu.get(playerNum or 0, getMouseX(), getMouseY())
    for _, h in ipairs(hits) do
        menu:addOption(h.name, p, function(pl) C.spawnFurniture(pl, h.sprite, h.name) end)
    end
end

function C.askFurniture(player)
    player = player or getSpecificPlayer(0)
    if not player then return false end
    local pn = 0
    pcall(function() pn = player:getPlayerNum() end)
    local modal = ISTextBox:new(0, 0, 320, 180, "Furniture name (e.g. workbench, wood top, shelf):",
        "", nil, onFurnitureName, pn, pn)
    modal:initialise()
    modal:addToUIManager()
    return true
end

-- ---- Easy aim (29 Nov 2026) -------------------------------------------------------------------------------
-- King: "im tired for the new b42 type shooting where i actually have to aim". 42.22 has no auto-aim setting. A
-- shot at the zombie you point at lands with chance = clamp(gun + Aiming skill - distance, aim time, walking,
-- pain, moodles, weather, MINIMUM_TO_HIT_CHANCE 5, MAXIMUM_TO_HIT_CHANCE 100) (CombatManager.calculateHitChanceData
-- in the 42.22.2 jar). Sandbox "Firearms Use Damage Chance" does not help: it only decides whether a failed roll
-- is a clean miss or a hit that does no damage. Easy aim raises the floor to 80 % and drops the walking penalties,
-- through the Lua global getCombatConfig() (the game's own debug Combat Config values), and turns the moodle and
-- weather penalties off in Sandbox. Combat values live in memory only, so the switch is kept in the save's ModData
-- and applied again at every game start. Off puts every value back to the game default.
local EASY = { MINIMUM_TO_HIT_CHANCE = 80, MOVING_TO_HIT_PENALTY = 0, RUNNING_TO_HIT_PENALTY = 5 }
local EASY_SANDBOX = { FirearmMoodleMultiplier = 0.0, FirearmWeatherMultiplier = 0.0 }
local NORMAL_SANDBOX = { FirearmMoodleMultiplier = 1.0, FirearmWeatherMultiplier = 1.0 }

local function cheatData()
    local d = nil
    pcall(function() d = ModData.getOrCreate("EmpireCheats") end)
    return d
end

function C.easyAimOn()
    local d = cheatData()
    return d ~= nil and d.easyAim == true
end

-- returns true when the hit-chance floor is where the switch says it should be
local function applyEasyAim(on)
    local cfg, okAll = nil, true
    pcall(function() cfg = getCombatConfig() end)
    for name, v in pairs(EASY) do
        local ok = pcall(function()
            local key = CombatConfigKey[name]
            cfg:set(key, on and v or key:getDefaultValue())
        end)
        okAll = okAll and ok
    end
    pcall(function()
        local so = getSandboxOptions()
        for name, v in pairs(on and EASY_SANDBOX or NORMAL_SANDBOX) do
            so:getOptionByName(name):setValue(v)
            so:set(name, v)
        end
        so:toLua()
    end)
    local floor = nil
    pcall(function() floor = cfg:get(CombatConfigKey.MINIMUM_TO_HIT_CHANCE) end)
    local want = on and EASY.MINIMUM_TO_HIT_CHANCE or 5
    pcall(function() if not on then want = CombatConfigKey.MINIMUM_TO_HIT_CHANCE:getDefaultValue() end end)
    return okAll and floor ~= nil and math.abs(floor - want) < 0.01
end

function C.setEasyAim(player, on)
    local d = cheatData()
    if d then d.easyAim = on and true or false end
    local ok = applyEasyAim(on)
    if ok then
        say(player, on and "Easy aim ON: guns hit at least 80% of the time, no panic or weather penalty"
                        or "Easy aim OFF: normal Build 42 shooting", "ok")
    else
        say(player, "Could not change the gun settings in this build (see console)", "bad")
    end
    return ok
end

function C.toggleEasyAim(player) return C.setEasyAim(player, not C.easyAimOn()) end

Events.OnGameStart.Add(function()
    if C.easyAimOn() then
        local ok = applyEasyAim(true)
        print("[EmpireCheats] easy aim " .. (ok and "applied" or "could not be applied") .. " for this session")
    end
end)

print("[EmpireQoL] Cheats loaded: Numpad 4 = item list, Numpad 6 = spawn vehicle, right-click > Empire: Cheats")
