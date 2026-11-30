-- Empire QoL :: 64_HomeBags.lua
-- What you take out of a kept bag goes back into it once you are done with it (30 Nov 2026, King: "i have several bags
-- on me for different things like one is the tool one... whenever i use tool can it automatically put it back into that
-- bag so when im at base sort it doesnt just sort it out of my regular inventory? and also same as mags i have a mag
-- storage thign").
--
-- WHICH BAGS: the ones marked "Empire: Keep this bag" (right-click the bag; EmpireSortAll's md.empireKeepBag). The base
-- sort already leaves a kept bag's contents alone. What was missing is the way back: the game moves a tool into the main
-- inventory to use it (building, crafting, repairing, equipping), an ejected magazine lands there too, and the next auto
-- sort at base files them into the base boxes.
-- HOW (single player; one look every 2 s of real time, nothing per frame):
--   LOOK  walk the bags on you (in the inventory, worn, on the belt, a bag inside a bag, 3 deep). Each item in a kept bag
--         is remembered by its id -> that bag. A magazine is also remembered by its type, so a mag that comes out of the
--         gun (eject, swap) goes to the bag that holds that kind of mag although it was never in it. An item found in a
--         bag that is not kept forgets its home (you put it there on purpose).
--   BACK  an item loose in the main inventory with a home goes back once no timed action is running or queued and it has
--         been loose for two looks in a row (a craft step or a quick swap is not fought), when it is not in your hands,
--         worn, on the belt / hotbar or a favourite, and its bag is still on you and has room. Moved the way the
--         quartermaster moves items (44_CraftFromBase: Remove, then addItem; put back if the add fails). One halo a look.
--   SORT  the arrival auto sort (13_AutoChores) skips an item that is waiting to go back: EmpireHomeBags.waiting(it).
--   HAND  what YOU take out stays out (30 Nov 2026, King: "if i manually take things out it takes it back into it... so now
--         i can't take the mag out if i want another gun"). A transfer into your main inventory that you made yourself
--         (dragging, Grab, the loot window: an ISInventoryTransferAction with no other kind of action queued after it)
--         marks the item as taken by hand: it forgets its bag, a magazine too. When the game moves an item out for you (a
--         craft, building, eating, equipping or reloading queues its own action after the transfer) the item still goes
--         back. Put it back in a kept bag yourself and it is remembered again.
-- Not verified in the engine: hasModData / getModData on a bag item, ISTimedActionQueue.isPlayerDoingAction on 42.22,
-- isItemAllowed on a mag pouch, the halo wording on screen.
EmpireHomeBags = EmpireHomeBags or {}
local H = EmpireHomeBags

local CFG = { ON = true, LOOK_MS = 2000, LOOSE_LOOKS = 2, DEPTH = 3, MAX_MEMORY = 4000 }
H.cfg = CFG

local home, homeN = {}, 0   -- item id -> bag item id
local magHome = {}          -- magazine full type -> bag item id
local loose = {}            -- item id -> looks in a row it sat loose while you were idle
local bags = {}             -- bag item id -> { item, cont } as of the last look
local noRoomSaid = {}       -- item id -> true once "no room" was printed
local lastLook = -1e12
local byHand = {}           -- item id -> true: you took it out yourself, it stays where you put it

local function idOf(it) local id = nil; pcall(function() id = it:getID() end); return id end
local function isBag(it) local b = false; pcall(function() b = instanceof(it, "InventoryContainer") end); return b == true end
local function fullType(it) local ft = nil; pcall(function() ft = it:getFullType() end); return ft end
local function nameOf(it)
    local s = nil
    pcall(function() s = it:getDisplayName() end)
    if not s then pcall(function() s = it:getName() end) end
    return tostring(s or "?")
end

local function kept(bag)
    local k = false
    pcall(function()
        if bag.hasModData and not bag:hasModData() then return end
        local md = bag:getModData()
        k = md ~= nil and md.empireKeepBag == true
    end)
    return k
end
H.kept = kept

-- the same test as 39_TopOffMags
local function isMagazine(it)
    local ok = false
    pcall(function()
        local m = it:getMaxAmmo()
        if m and m > 0 and it:getAmmoType() and not instanceof(it, "HandWeapon") then ok = true end
    end)
    return ok
end

local function remember(id, bagId)
    if home[id] == nil then
        if homeN >= CFG.MAX_MEMORY then home, homeN = {}, 0 end
        homeN = homeN + 1
    end
    home[id] = bagId
end
local function forget(id) if home[id] ~= nil then home[id] = nil; homeN = homeN - 1 end end

local function walk(cont, depth, bagId, isKept)
    local items = nil
    pcall(function() items = cont:getItems() end)
    if not items then return end
    for i = 0, items:size() - 1 do
        local it = items:get(i)
        local id = idOf(it)
        if id ~= nil then
            if isKept then
                byHand[id] = nil   -- back in a kept bag: it has a home again
                remember(id, bagId)
                if isMagazine(it) then local ft = fullType(it); if ft then magHome[ft] = bagId end end
            else
                forget(id)
            end
            if depth < CFG.DEPTH and isBag(it) then
                local sub = nil
                pcall(function() sub = it:getInventory() end)
                if sub and sub ~= cont then
                    bags[id] = { item = it, cont = sub }
                    walk(sub, depth + 1, id, kept(it))
                end
            end
        end
    end
end

local function homeOf(it)
    local id = idOf(it)
    if id ~= nil and byHand[id] then return nil end
    local b = id and home[id]
    if b and bags[b] then return b end
    if isMagazine(it) then
        local ft = fullType(it)
        b = ft and magHome[ft]
        if b and bags[b] then return b end
    end
    return nil
end

local function busy(player)
    local b = false
    if ISTimedActionQueue and ISTimedActionQueue.isPlayerDoingAction then
        pcall(function() b = ISTimedActionQueue.isPlayerDoingAction(player) == true end)
        return b
    end
    pcall(function() local q = player:getCharacterActions(); b = q ~= nil and not q:isEmpty() end)
    return b
end

local function inUse(player, it)
    local u = false
    pcall(function() u = it:isEquipped() == true end)
    if u then return true end
    pcall(function() u = player:getPrimaryHandItem() == it or player:getSecondaryHandItem() == it end)
    if u then return true end
    pcall(function() u = it:isFavorite() == true end)
    if u then return true end
    pcall(function() local s = it:getAttachedSlot(); u = type(s) == "number" and s ~= -1 end)
    return u == true
end

-- One look: learn where things live, then put back what has been loose long enough. Returns the number moved.
function H.look(player)
    bags = {}
    local main = nil
    pcall(function() main = player:getInventory() end)
    if not main then return 0 end
    local items = nil
    pcall(function() items = main:getItems() end)
    if not items then return 0 end
    local candidates = {}
    for i = 0, items:size() - 1 do
        local it = items:get(i)
        local id = idOf(it)
        if id ~= nil then
            if isBag(it) then
                local sub = nil
                pcall(function() sub = it:getInventory() end)
                if sub then
                    bags[id] = { item = it, cont = sub }
                    walk(sub, 1, id, kept(it))
                end
            else
                candidates[#candidates + 1] = it
            end
        end
    end
    local idle = not busy(player)
    local nowLoose, moved, names, lastBag = {}, 0, {}, nil
    for _, it in ipairs(candidates) do
        local b = homeOf(it)
        local id = idOf(it)
        if b and idle and not inUse(player, it) then
            local n = (loose[id] or 0) + 1
            if n >= CFG.LOOSE_LOOKS then
                local bag = bags[b]
                local fits = false
                pcall(function() fits = bag.cont:hasRoomFor(player, it) and bag.cont:isItemAllowed(it) end)
                local ok = false
                if fits and pcall(function() main:Remove(it) end) then
                    ok = pcall(function() bag.cont:addItem(it) end)
                    if not ok then pcall(function() main:addItem(it) end) end
                end
                if ok then
                    moved = moved + 1
                    remember(id, b)
                    if #names < 3 then names[#names + 1] = nameOf(it) end
                    lastBag = nameOf(bag.item)
                else
                    nowLoose[id] = n
                    if not noRoomSaid[id] then
                        noRoomSaid[id] = true
                        print("[EmpireHomeBags] no room in " .. nameOf(bag.item) .. " for " .. nameOf(it) .. "; it stays in your inventory")
                    end
                end
            else
                nowLoose[id] = n
            end
        end
    end
    loose = nowLoose
    if moved > 0 then
        local what = table.concat(names, ", ") .. (moved > #names and (" +" .. (moved - #names)) or "")
        local msg = "Back in " .. (lastBag or "your bag") .. ": " .. what
        pcall(function() HaloTextHelper.addTextWithArrow(player, msg, "[br/]", false, HaloTextHelper.getColorGreen()) end)
        pcall(function() ISInventoryPage.dirtyUI() end)
        print("[EmpireHomeBags] " .. msg)
    end
    return moved
end

-- For the auto sort: true when this loose item is waiting to go back into a bag you carry.
function H.waiting(it)
    if it == nil then return false end
    local inMain = false
    pcall(function() inMain = it:getContainer() == getSpecificPlayer(0):getInventory() end)
    if not inMain or isBag(it) then return false end
    return homeOf(it) ~= nil
end

H.memory = function() return homeN end

-- You took it out yourself: it stays out (and is not counted as waiting for the auto sort).
function H.takenByHand(it)
    local id = idOf(it)
    if id == nil then return end
    byHand[id] = true
    forget(id)
    loose[id] = nil
end

-- Did the player make this transfer, or did the game queue it for something else? Another kind of action queued after
-- it (craft, build, eat, equip, reload, insert magazine) means the game moved the item for that action.
local function madeByHand(action)
    local chr = action and action.character
    if not chr then return false end
    local q = nil
    pcall(function() q = ISTimedActionQueue.getTimedActionQueue(chr).queue end)
    if type(q) ~= "table" then return false end
    local after = false
    for _, a in ipairs(q) do
        if a == action then after = true
        elseif after and getmetatable(a) ~= ISInventoryTransferAction and a.Type ~= "ISInventoryTransferAction" then
            return false
        end
    end
    return after
end

-- Wrap the game's transfer once: items that land in your main inventory by your own hand are marked.
function H.hookTransfer()
    if not ISInventoryTransferAction or ISInventoryTransferAction.empireHomeBagsHooked then return false end
    local orig = ISInventoryTransferAction.perform
    if type(orig) ~= "function" then return false end
    ISInventoryTransferAction.empireHomeBagsHooked = true
    ISInventoryTransferAction.perform = function(self, ...)
        local items, hand = nil, false
        pcall(function()
            local main = self.character:getInventory()
            if self.destContainer == main and madeByHand(self) then
                hand = true
                items = {}
                local first = self.queueList and self.queueList[1]
                if first and type(first.items) == "table" then
                    for _, it in ipairs(first.items) do items[#items + 1] = it end
                elseif self.item then
                    items[1] = self.item
                end
            end
        end)
        local r = { orig(self, ...) }
        if hand and items then
            for _, it in ipairs(items) do
                pcall(function()
                    if it:getContainer() == self.character:getInventory() then H.takenByHand(it) end
                end)
            end
        end
        local unp = table.unpack or unpack
        return unp(r)
    end
    return true
end

local function onTick()
    if not CFG.ON then return end
    local t = 0
    pcall(function() t = getTimestampMs() end)
    if t - lastLook < CFG.LOOK_MS then return end
    lastLook = t
    local mp = false
    pcall(function() mp = isClient() end)
    if mp then return end
    local p = nil
    pcall(function() p = getSpecificPlayer(0) end)
    if not p then return end
    local dead = false
    pcall(function() dead = p:isDead() end)
    if dead then return end
    pcall(H.look, p)
end
Events.OnTick.Add(onTick)
H.hookTransfer()
if Events.OnGameStart then Events.OnGameStart.Add(H.hookTransfer) end
