# Play-ready: what was decided, and the one command (26 Nov 2026, Build 42.22.2)

**Bottom line (27 Nov).** Every Workshop item the pack needs is subscribed and downloaded (the old H.E.C.U. is unsubscribed; the five Guns of Marz items were added later the same day), and the check said READY for the earlier 178-mod list (every requirement present and in load order). The Guns of Marz list is also 178 mods and has not been through the check yet. `EmpirePlay` is already the default mod list on the PC and its sandbox preset has the NPC settings. The one thing left is to push the repo and pull it on the PC: until then the PC has the Empire mods from `8aca8cd`, without the newer automation (needs, farm, production, restock).

**Update (27 Nov, later): the guns changed.** Guns of '93 was only boring real guns, so the pack now runs **Guns of Marz** instead (section "Guns" below). Its five Workshop items are subscribed and downloaded. Checked since: each mod's real `mod.info` (ids, requirements, incompatible list), a recipe-reference scan of the whole new list (the 17 rows it flags are the same ones that loaded cleanly in your last run, none from a gun mod), and the Empire chore tests. Not checked: the world actually loading, which only your next new game shows. Run `ready-to-play.ps1` again after the repo is pushed and pulled on the PC. The preset is still 178 mods.

```
.\tools\ready-to-play.ps1          (PowerShell on the PC, game closed; -Check only reports)
```

If a Workshop item ever needs subscribing again, `.\tools\open-workshop-pages.ps1` opens each page in your signed-in Steam client, one click each.

## The decisions

| Question | Decision | Why |
|---|---|---|
| Java mods or Lua? | **Lua only.** | The Indie Stone (21 Oct) support Lua only; Java mods break on updates, need a loader, and the Java NPC mod (Knox Survivors) was the one that froze 1-2 s. Java is faster per operation, but our lag is how often code runs, not the language. |
| NPCs | **Bandits NPC + NPC Crew** (Lua, no loader). Alternative if it disappoints: Stay With Me. | Best colony features among Lua mods (beacon, zones, sorters, farmer, builder, hunter, loot runs). Cost grows with zombie count, so population is lowered below. |
| Which pack | **`EmpirePlay`: 201 mods.** Fallback `EmpireB42-22-lean` (35 mods, the performance control). | Your 184-mod pack minus 20 (12 cut, 7 replaced, 1 Knox-only window), plus 7 maintained additions, the two libraries Evolving Traits World needs (Moodle Framework, Unified Carry Weight Framework) and the Louisville Shipping Port with the 4 tile packs its B42 version needs. |
| Zombie population | **High** (1.2, set by you in game on 30 Nov). The **Low** preset from the start never took: the multiplier stayed at Normal (0.65). Respawn stays off for good (your call, 1 Dec). | Areas you had already visited keep the count they had then; High fills places you reach for the first time. |
| JVM heap | **-Xms2048m -Xmx6144m**, applied. | Steam's update had reset it to stock 3 GB, probably the biggest cause of the old lag. Re-run the script after every game update. |
| Sorting and chores | **Automatic** (`13_AutoChores`): corpse looting, base sort, park and unload, one 10-minute beat, no per-frame work. Numpad 5 turns it off. | "I love empire building but dont like the sorting and small things." |

## What the 7 additions are

Subscribe (Steam page > Subscribe):

1. [Common Sense B42.20+ (VB_CommonSense)](https://steamcommunity.com/sharedfiles/filedetails/?id=3750253491), replaces the old Common Sense that throws on 42.21+. `ReloadAllMagazines` is dropped because this one already reloads all.
2. [Evolving Traits World](https://steamcommunity.com/sharedfiles/filedetails/?id=2914075159), replaces More Traits Legacy (unsupported). Turn dynamic gain and loss off. It also needs [Moodle Framework](https://steamcommunity.com/sharedfiles/filedetails/?id=3396446795) (`MoodleFramework`, now subscribed and in the preset) and Unified Carry Weight Framework (already installed, now in the preset).
3. [Bandits NPC](https://steamcommunity.com/sharedfiles/filedetails/?id=3268487204), the NPC base.
4. [NPC Crew](https://steamcommunity.com/sharedfiles/filedetails/?id=3800132623), the colony jobs on top of it.
5. [H.E.C.U. B42.20](https://steamcommunity.com/sharedfiles/filedetails/?id=3737864976), same mod id as your old H.E.C.U. **Then unsubscribe the old item** [3452711271](https://steamcommunity.com/sharedfiles/filedetails/?id=3452711271): two items with one id fight each other.
6. [KI5 Vehicle Performance Patch](https://steamcommunity.com/sharedfiles/filedetails/?id=3808100388) and 7. [KI5 General Fixes](https://steamcommunity.com/sharedfiles/filedetails/?id=3789366983): the 12 KI5 vehicles each add a per-frame handler; these remove part of that cost and the vehicle-load stutter. The performance patch is unofficial (its author promises no support).

Wait for Steam to finish the downloads (the port and its tile packs are listed in the next section), then run the script again. It prints the exact list of anything still missing, and when all is well it makes `EmpirePlay` the default mod list for new games.

## The shipping port (added at your request)

The mod you meant is **Louisville Shipping Port** by Simon MD: a map mod just west of Louisville Airport (cells 41:15, 41:16, 42:16) with two docked ships, a military vessel and a freighter, and rows of shipping containers full of loot. Its loot respawns. It is tagged Build 42 and was updated 5 Nov. No map mod already in the pack overlaps those cells (checked against the installed ones on the PC). The game orders map mods itself, so the preset has no map entry.

Subscribed on 27 Nov (the port's Subscribe-to-All also pulled in three old B41-era tile packs):

1. [Louisville Shipping Port](https://steamcommunity.com/sharedfiles/filedetails/?id=3149613879) (mod id `SimonMDLVHarbor`, 15 MB)
2. [Simon MD's Tiles](https://steamcommunity.com/sharedfiles/filedetails/?id=2852704777) (`simonMDsTiles`, 809 MB)
3. [Melos Tiles for Miles Tilepack](https://steamcommunity.com/sharedfiles/filedetails/?id=2879745353) (`melos_tiles_for_miles_pack`, 1.6 GB)
4. [Community Tile Pack](https://steamcommunity.com/sharedfiles/filedetails/?id=3628736763) (`UnofficialMappersCommunityTilePack`, 220 MB)
5. PertsPartyTiles (already in the pack)

The port's own B42 `mod.info` (its `42` folder, which the game reads on 42.22) requires exactly those four tile packs. Its old B41 file also lists Daddy Dirkie's, Dylan's and throttlekitty's tiles; those are not needed on B42, so they are **not** in `EmpirePlay`. They are still subscribed (about 140 MB, harmless): unsubscribe them if you want a tidier library. The script now reads only the `mod.info` the game would use, so it does not ask for them.

Tile packs hold no Lua, so they add loading time and some texture memory, not per-frame work. The port itself is unmeasured: if the frame rate drops near the docks, that is the place to look.

`Containers!` (the placeable shipping containers, `isoContainers`) is a different mod. It stays in the pack as TEST.

## Realism and crafting (27 Nov, your call: loot respawn is not realistic, ammo must be craftable)

What the preset had before: loot respawned every 200 hours; food, medical, ammo, guns, mechanics and materials were all "abundant"; tools and recipe parts were "rare"; and three mods made zombies drop ammo, magazines and guns from about half of all bodies. That is the opposite of a crafting game.

What it is now (`docs/presets/EmpirePlay-mod-options.cfg`, written into `Sandbox Presets\EmpirePlay.cfg` by the script):

| Setting | Before | Now | Why |
|---|---|---|---|
| `HoursForLootRespawn` | 200 | **0 (off)** | A looted shelf stays empty. The world is finite, so farming, trapping and crafting matter. |
| `AmmoLootNew`, `RangedWeaponLootNew` | abundant (3.0) | **normal (1.0)** | A global squeeze hits gun shops and armories as hard as a random shelf, which is not realistic or fun. The dial stays at normal and the Empire Stockpiles mod (below) decides where the supply sits. |
| `ToolLootNew`, `RecipeResourceLoot` | rare (0.6) | **normal (1.0)** | Crafting is the main loop, so the things recipes need are not scarce. |
| Zombie ammo, magazine and gun drops | 3 Guns of '93 add-on mods (ammo from about 55 percent of ALL bodies) | **Guns of Marz's own armed zombies** | Marz spawns zombies carrying a gun by outfit (civilian, police, army); each one drops that gun, a few magazines and a box of the right calibre when it dies. Police stations, army bases and prisons pay out; the suburbs do not. The rate is Marz's own: tune it after the first police station with `MarzGuns.LootMultiplier`. |

**Ammo from found things: Ammo Maker** (Workshop 2788256295, mod id `ammomaker`, 330k subscribers, updated 11 Nov with a 42.22.2 hotfix). Vanilla 42.22.2 cannot make or reload any ammo (it only boxes, unboxes, and breaks a round down to gunpowder). Ammo Maker adds gunpowder (nitre beds), lead and brass casting, a reloading press and casings, for over 80 calibres, and Guns of Marz ships a table built for it. Primers are off by default (sandbox `ammomakerOptions.Primers`); turn them on later for the harder version. It is script and art only (no Java), it overrides no vanilla functions, and its loot hooks are two ten-minute handlers plus the container-fill hook. Its licence forbids patching or forking it, so anything we add goes in a separate mod. Not tested in the game yet.

## Guns (27 Nov, second pick: Guns of Marz)

You said Guns of '93 was "all boring old guns", so it is out. The pack now runs the **Guns of Marz** stack, read from the real mod files:

| Mod | Workshop | Mod id | What it does |
|---|---|---|---|
| Gunworks Framework | 3722064198 | `SWMG` | Library Guns of Marz needs: folding stocks, bipods, bayonets, underbarrel launchers, mixed ammo, real rate of fire. |
| Guns of Marz | 3722134990 | `GunsOfMarz` | About 90 guns and 150 ammo and magazine items (below). Enable `GunsOfMarz` only, never `MarzGuns` (the old version; the mod itself lists it as incompatible). |
| Gunworks Heavy Ordnance | 3802070967 | `HeavyOrdnance` | RPG-7 rocket launcher with visible rockets and explosions that throw zombies. |
| Reload Your Weapons Again | 3837229266 | `ReloadBackAgain` | Fixes the endless reload errors that vanilla 42.22 throws with ALICE-pack style gear. |
| Gun Hit Fix 42.22 | 3837999415 | `GunHitFix42_22` | Vanilla 42.22 bug: with Sandbox "Firearms Use Damage Chance" on, bullets that "hit" can do no damage. This makes connecting bullets always hurt. |

**The fun, from the files:** an M60 machine gun, an AA-12 full-auto shotgun, an M79 and M203 grenade launchers (HE, buckshot and incendiary 40mm rounds), the CAR-15 and M16A2 with underbarrel M203, a silenced AS Val, an SVD and PSG-1 for sniping, a BAR, M1 Garand, Thompson, MP5 family, MAC-10, Tec-9, AKs, FAMAS, G36, Desert Eagle, lever-action rifles, M67 and M18 grenades, and bayonets you can fix. Guns have real automatic rates, several magazine sizes (drums, 100-round mags) and mixed ammo types. It is still real-world guns set around 1993, not sci-fi.

**Checked:** mod ids and requirements come from each `mod.info` (Marz requires only `SWMG`; Hot Brass is NOT required and is left out). None of Marz's listed incompatible mods (`RAF`, `VFExpansion*`, `MarzGuns`) are in the preset. I scanned every installed mod for the reload, rack and magazine functions Gunworks and Marz change: only CleanUI touches one (it rewrites `doMagazineMenu`), and Marz wraps whatever is there and loads after CleanUI in the preset, so both apply. N.W.M.F. Weaponry is melee only, All Shots Fired and MSXBow only add XP and hit hooks. Marz inserts its loot as `MarzGuns.*_Spawner` items, which Empire Stockpiles already recognises (test added). Ammo Maker has a built-in Marz table.

**Left out on purpose:** US Military Grenades (`Explosives`: grenades, claymores, mines, flashbangs). Marz and Heavy Ordnance already bring grenades and launchers, and a second explosives mod is the likeliest thing to clash. It can come back after the first clean load. Also out: Z'Ware flamethrowers (untested on 42.22.2 and fire can burn the base) and Guns of Tien (more ammo types, realism). Guns of '93 and its ammo-drop add-on stay installed on the PC as a fallback until Marz has been played; unsubscribe them after.

## Where the guns and ammo are (27 Nov, your call: stockpiles where it makes sense, still hard, still fun)

You asked for fun guns, mods and vehicles, with ammo piled up in the places that would really have it. Guns of Marz is in the pack (it adds the guns, the ammo calibres and its own spots for them: gun stores, police, army and army surplus, pawn shops, garages and hunters' lockers, and its zombies carry guns by outfit). The mistake was my global "rare" dial, which squeezed gun stores and armories as hard as a random shelf. So the dial is back at normal and a new small mod, **Empire Stockpiles** (`EmpireStockpiles/`), decides where the supply sits. It only edits vanilla loot lists once while the game loads (no events at runtime, no per-tick cost), and every list name was checked against vanilla 42.22.2.

| Place | What changes | Roughly |
|---|---|---|
| Gun stores (counter, shelves, cases, mag racks), pawn shops | more rolls on the ammo and gun lists | ammo x2.5, guns x1.5: about two and a half times what vanilla puts on the ammo shelves, across ten calibres |
| Police stations and evidence rooms | more rolls on ammo, guns, evidence | ammo x3, guns x2, evidence x3 |
| Army storage, hangars, surplus | more rolls on ammo, guns, ammo boxes | ammo x3, guns x2, boxes x2 |
| Louisville port | its warehouse and cargo rooms had **no** vanilla loot table, only generic crate junk. Cargo rooms now use a warehouse copy where each container has a 12 percent chance of an army ammo shipment, 8 percent gun-store ammo, 4 percent army guns, 4 percent police ammo. The port's army hangar and gun-store back room borrow the vanilla army-storage and gun-store-storage tables | about 100 cargo rooms, 8 hangar rooms and 2 gun back rooms (counted from the port map files) |
| Homes | gun and ammo entries already in the bedroom, closet, wardrobe, garage and hunting-locker lists are 1.5 to 2 times likelier, and those spots get the odd box of ammo (9mm, .38, .45, shotgun shells, .308, .30-30) at 0.2 to 5 percent per roll | "sometimes in people's homes" |

Everything else (random houses, shops, streets) stays at the normal dial, and zombies only carry ammo if they were armed outfits, so the open world is still tight. All numbers are at the top of `EmpireStockpiles.lua` if it feels too rich or too poor. A mock test runs the mod against the real vanilla loot tables (19 checks, `tests/chores/stockpiles_test.lua`). **Not tested in the game yet:** the first thing to check is the line `[EmpireStockpiles] applied: rolls on 19 lists, ... 3 port rooms` in `console.txt`, then open the first gun store and the port.

## Looking through base storage (27 Nov, your call: no opening chests one by one)

- **Proximity Inventory is back in the pack** (`ProximityInventory`, 178th mod). It adds one "Proximity" tab to the loot window that lists everything in the containers around you. I had cut it for cost (it rebuilds that list on every refresh, so it gets slower with thousands of items nearby), which was the wrong trade for how you play.
- It sees what the loot window sees (the containers next to you), not the whole base. For the whole base: **Numpad 2** (or right-click inventory, "Find item in base...") types a name and lights up every chest holding it, within 14 tiles, all floors.
- EmpireSortAll does not read the loot window, so the two do not collide. If a big base makes the Proximity tab stutter, switch the mod off in the Mods screen and rely on Numpad 2 plus auto-sort.
- Its own keys were Numpad 1 (turn the tab off/on) and Numpad 0, the Travel and Empire menu keys, so opening Travel hid the tab. Since 29 Nov EmpireQoL (`22_KeyClash.lua`) unbinds them at game start and turns the tab back on once. Rebind them in Options > Mods if you want them.

## What the check found (so you do not have to)

- Every required mod is in the pack, and every mod loads after the mods it needs (six were in the wrong order and are fixed).
- **Tank Water is cut**: its own `mod.info` says it is incompatible with Starlit Library, which two other mods in the pack need, so the game could not enable both.
- EmpireCommand (the Knox roster window) is out: Knox Survivors is cut.
- Every mod has a version folder that matches 42.22.2 (including the Neat mods, which shipped a 42.22 folder).
- Old `EmpireStable.txt` and `EmpireLean.txt` in `Zomboid\mods` are the pre-audit presets (they still include Knox). Do not use them.

## First play session

1. New Game > Mods: pick preset `EmpirePlay` and check that the list shows Proximity Inventory and Guns of Marz (the script rewrites the game's own saved copy of the preset, `Zomboid\Lua\pz_modlist_settings.cfg`, which is what that screen reads; on 27 Nov that copy was stale and a world got the old guns and no Proximity Inventory). Sandbox: pick preset `EmpirePlay`. The NPC and trait settings are already in that preset (written by the script from `docs/presets/EmpirePlay-mod-options.cfg`): no hostile bandits, at most 12 crew per player (the mod default is 30), no self-evolving traits. Raise the crew cap once the frame rate is known.
2. Once in the game press **Numpad 9** and read the `[EmpireTest]` lines in `Zomboid\console.txt`. Any `FAIL` names the Empire feature that did not wire up on 42.22.2.
3. After a session, search `console.txt` for `[EmpireAutoChores] auto-sort took`. Over about 250 ms means the base sort is too heavy: say so.
4. Frame rate: if it is bad, switch the mod list to `EmpireB42-22-lean` on a new save and compare. The bake-off steps are in `PLAYTHROUGH-B42.22.md`.

## Solar and the 29 Nov additions (your call: "solar so much better than having a generator")

Nine Workshop items added on 29 Nov 2026. Each was checked on the Steam API: updated in October or November, and made for B42 (most name 42.22). None is an NPC, map or Java mod, and none does a job an Empire mod already does.

| Mod | Mod id | What it gives the empire |
|---|---|---|
| [Plysken Solar Revolution](https://steamcommunity.com/sharedfiles/filedetails/?id=3725311427) | `PSR` | Solar panels, battery banks and a Solar Computer. Powers the whole building without fuel. A failsafe can start a generator when the batteries run low |
| [More Builds](https://steamcommunity.com/sharedfiles/filedetails/?id=515555911) | `MoreBuilds` | Vanilla-style furniture, storage, appliances, lights, walls and fences to build |
| [Ladders?! B42.22+](https://steamcommunity.com/sharedfiles/filedetails/?id=3629835761) | `Ladders4222` (only this one of its three ids) | Ladders you can carry, place and craft: roofs and upper floors |
| [Repair Wall](https://steamcommunity.com/sharedfiles/filedetails/?id=3006882690) | `KAMER_RepairWall` | Right-click a damaged wall to repair it |
| [Show Wall Health](https://steamcommunity.com/sharedfiles/filedetails/?id=3002666175) | `KAMER_WallHealth` | Wall and gate health, for raids |
| [ShelterHold: Beehive](https://steamcommunity.com/sharedfiles/filedetails/?id=3596827035) | `ShelterHold_Beehive` | Bees and honey (needs NeatUI Framework, already in the pack) |
| [Auto Tailoring](https://steamcommunity.com/sharedfiles/filedetails/?id=3388183573) | `AutoTailoring` | One button patches clothes and trains tailoring |
| [Mini Health Panel](https://steamcommunity.com/sharedfiles/filedetails/?id=2866258937) | `MiniHealthPanel` | Wounds shown on the HUD |
| [Read While Walking](https://steamcommunity.com/sharedfiles/filedetails/?id=2845952197) | `SimpleReadWhileWalking41` | Read while you move |

- **Learning solar in a save you're already playing:** the recipes come only from the magazine *New Advancements: Energy From The Sun*. It spawns in electronics stores, and in the Solar Box crates found in sheds, garages, storage units and farm storage. Loot is rolled when an area first loads, so places you have already been will not have it; look further out. No sandbox option unlocks the recipes.
- **The sorter and the battery bank:** the bank is a container that takes only solar batteries (PSR stamps it with `AcceptItemFunction.PSR_Batteries`). Back in Build 41, F9 pulled the working battery out of the old ISA solar box, so `psr_batteries` is now on the sorter's skip list (`EmpireSortAll_Config.lua`, `EXCLUDE_ACCEPTITEM_SUBSTR`, sorter test section 9). F9, Numpad 7 and the auto-sort never touch a battery bank.
- **Read While Walking** shows SearchModeAPI as required on its Steam page. Its B42 version carries its own copy, so SearchModeAPI (2851764922) got subscribed along with it but is not in the preset.
- Rejected, with reasons: in the research notes of 29 Nov (LG Extended Plumbing and Plysken Irrigation duplicate Empire plumbing and the farm chore; Building Craft overlaps More Builds; Modern Status overlaps CleanUI; Better Sorting and Proximity Inventory have not been updated since 28 Sep).

## Trolleys, zombies on the minimap, easier guns (29 Nov, later)

| Mod | Mod id | What it gives the empire |
|---|---|---|
| [SaucedCarts - Pushable Carts](https://steamcommunity.com/sharedfiles/filedetails/?id=3651954650) | `SaucedCarts` | Push shopping carts and trolleys to haul loot. 103k subscribers, updated 5 Oct, needs 42.15+ |
| [SaucedTrolleys - Custom Carts](https://steamcommunity.com/sharedfiles/filedetails/?id=3653487630) | `SaucedTrolleys` | More trolley types for SaucedCarts (loads after it). Its `mod.info` is in `common/`, which B42 reads |
| [Zombies On Map](https://steamcommunity.com/sharedfiles/filedetails/?id=3764035961) | `ZombiesOnMap` | A dot for every loaded zombie on the minimap and the world map |

- **Zombies On Map and lag:** it walks the whole loaded zombie list and draws each one, every frame the minimap or the map is on screen. Cheap in the country, a real cost in a city horde. The zombie button left of the world map's buttons switches the dots off (minimap too). If it stutters in towns, say so: a cheaper Empire version (positions read a few times a second, not every frame) is a small job.
- **Easier guns:** no Workshop mod makes B42 guns easier to hit with. The B42 ports of Advanced Trajectory (3388409893, 3777026775) and its Realistic Overhaul (3036878362) make shooting physical, which means more aiming, not less; B41 Gun AimOutLine (3387165490) only redraws the aim outline and has not been updated since Dec 2024; B42 Controller Aim Assist (3731886676) is for gamepads. So the pack keeps the Empire **Easy aim** switch (Numpad 0 > Cheats, or right-click > Empire: Cheats): guns hit at least 80% of the time, no movement, panic or weather penalty. It sets the game's own hit-chance numbers (`getCombatConfig()`) and the two firearm sandbox multipliers, and it is off until you turn it on.

## Base storage window, furniture, car parts (29 Nov, evening)

- **Base storage (Numpad 2 in the base, or Numpad 0 > Base storage):** one window with everything in your base boxes. Type to search (every word must match, "double bed" finds "Bed (Double)"), pick a kind (Furniture is first), sort A-Z or most first. Pick a row, set How many, then **Take to my inventory** or **Drop at my feet**; **Take all / Drop all**; double-click a row takes it. Items move at once, no walking. It picks the best ones first (fresh food, rotten last; the axe in the best condition). **Light the boxes** makes the boxes holding it glow for 30 seconds. Outside a base Numpad 2 is still the find-nearby prompt.
- What you take stays on you: the auto-sort leaves it alone until your next trip.
- **Furniture is never auto-sorted.** The auto-sort runs on its own when you come home with 5+ new items (or unload a truck at the dock); it now skips furniture you carry in, so you can place it first. Numpad 3 (Sort the base) still files everything you carry, furniture too. Numpad 5 turns all auto-chores off.
- Furniture from the boxes: take it, then right-click it > Place.
- **Car parts:** bandit and wild-NPC gunfire no longer damages or deletes car doors, windows and tyres (`51_BanditCarParts.lua`), and Bandits' tyre theft (mechanic bandits taking tyres off hotwired cars) is off in the save. Parts already gone: Numpad 0 > Quick replace fills empty slots from base spares.
- A Workshop mod does the storage list too (Storage Network Terminal, 3800072114), but it needs a built, powered terminal with Electrical 2, a drawn area of about 12x12 tiles, and you standing within 3 tiles of it. Ours reads the whole base you already painted, so the pack uses ours.

## Storage: clearer categories, and a re-tagged box lets go of the wrong items (30 Nov)

- **"Survival" is gone.** Right-click a box > Empire Storage now shows: Food & drink, Weapons, Medical, Building & crafting, Tools & tech, Outdoors, Clothing & bags, Home & books. Medical is one click on its own row.
- **Materials is split in three.** Building materials (wood, planks, nails, screws, hinges, glass, bricks, concrete, plaster, paint, sandbags, tarps, rope, wire, tape, glue, sheet metal, welding rods, propane). Leather & fabric (hides, leather, strips, sheets, thread, yarn, fabric, flax). Smithing & pottery (ores, ingots, metal scrap, blades and tool heads, moulds, crucibles, anvils, raw clay and unfired pots, charcoal). They sit under Building & crafting.
- **Your old Materials boxes keep working.** A box tagged Materials before today now reads "Any material" and still takes all three kinds, so nothing gets moved out of it. If you tag a box for one kind, new loot of that kind goes there first.
- **Re-tagging a box now works on the next Numpad 3.** Before, when you carried any loot (you always do), the sort skipped moving things out of boxes, so a box you tagged for something new kept its old items. A box you tagged now always lets go of what its tags don't cover. If those items have no box of their own, they stay put and a red halo names the category to tag a box for. They are never pushed into another wrong box.
- **A two-tile shelf is one box for tags.** Tagging either half (or marking it PRIMARY, or clearing it) now does the whole shelf, the way stacked crates already shared a tag. A shelf you tagged on one half before today: the other half now reads that tag too, so Numpad 3 treats the whole shelf as that kind.

## Reorganize the whole base: every kind in one box (30 Nov)

- **Empire menu (Numpad 0) > Base > "Reorganize the whole base".** Numpad 3 only adds copies to the box that already holds the most of them. When that box is full, the rest stay where they are, and it never moves anything else out to make room. That's why same items stayed scattered.
- **Reorganize lays the whole base out again.** Each kind goes into one box when any box has room for all of it, preferring the box that already holds most of it, so a tidy base barely moves. A kind too big for one box fills its homes one after another. It moves other things out of the way to do it. When two full boxes need to swap, one item goes onto a free shelf and on from there.
- **It keeps Numpad 3's rules.** Tagged boxes come first, then fridges, freezers and type boxes, then untagged shelves (a room that suits the kind first). A tagged box only takes its tags. Fresh food goes to the fridge, and the freezer takes the overflow. Favourites, equipped items, keys, rotten food, compost bins, placed ammo cans and crew crates are never touched. No box goes over its weight limit.
- **It tells you what it did.** "Reorganizing the base: N items to move", then "Base reorganized: N items moved, X of Y kinds in one box each". A red line says how many stayed put and why: their boxes are full, or no box is tagged for them. A big base moves 200 items a frame, so it takes a few seconds, not one long freeze.

## Travel with the truck: long trips send it ahead (30 Nov)

- **Why the truck lagged behind or turned up later.** On a long trip the game unloads the old area at once but only queues its save, and it reads the new area from the save first. So the truck was saved after the new area had already looked for vehicles, and it only showed up after a reload. Your console had it on every long trip: the truck never loaded, or the trailer didn't. A truck stuck in between also gets dropped into the ground (the game sets its height as if it were in metres), which is likely the sunk truck and "missing" lower parts you saw.
- **Now a long trip sends the truck ahead first.** You step out, the halo says "Sending the ... ahead", the truck and trailer are saved straight to their spot at the destination and leave the world, you stand still about half a second, then you jump. They load at the destination from that save, you're put back in the driver's seat and the trailer is hitched again.
- **Short trips** (the place is already loaded around you) move the truck the old way.
- **Heights fixed.** A saved spot on another floor used to add floors as metres. Now it uses the game's own 2.45 m per floor.
- If the save call ever fails, nothing leaves the world and the trip falls back to the old move. Every step is in console.txt as `[EmpireWaypoints]` lines.

## Travel: home is your Empire base, and the error spam is gone (30 Nov)

- **No more built-in "Base" place.** The one at the Riverside police and fire station was the wrong spot, and you couldn't delete it. It's removed from your save. Home now means your painted Empire base: Go Home and Shift+Numpad 1 take you to River Patrol, the place you saved inside it. If you have no saved place inside the base, they take you to the middle of the painted base. Any place can be deleted now.
- **The red errors were from two of our mods, not the car.** Every right-click threw one (Unstick read the game's vehicle list the wrong way, so it never found a vehicle near you). The Storage overview threw one on every frame for boxes north of you. Both are fixed. That was 427 errors in your last session.

## The crew's base area draws itself from your Empire base (30 Nov)

- **You don't draw the crew's base area any more.** NPC Crew does nothing at home until it has one: no eating from base boxes, no ammo refills, no storing loot, no beds. Your save had none. A few seconds after the game loads, EmpireQoL draws it over the Empire base you already painted, up to 75 tiles from the beacon. It goes through the crew mod's own rules, so the crew mod treats it like one you drew.
- **Food just works then.** The crew eats from any box in the base area that has food in it. No labels needed.
- **Ammo: Empire menu, "Arm the crew with spare guns".** It hands out your weakest spare guns with mags and rounds, and turns on auto-refill. Crew top up from your ammo boxes when they're back at base. Your tagged Empire boxes get labelled for the crew straight after the area is drawn, if you're standing in the base.
- **It follows your Empire base and its yard by itself** (next section). If you clear or redraw the area in the crew's window, it leaves yours alone.
- **Fishing and forest zones are still yours to draw.** Farms come from your Empire farm zones (next section).

## The crew's base area reaches 75 tiles (30 Nov)

- **NPC Crew only works what you draw around its beacon.** Its base area must sit within a set distance of the beacon. Your game had it at 45 tiles, the default. Your Empire base reaches 49 tiles east of the beacon, so its east end was out of reach. EmpireQoL now raises it to 75, the most the crew mod allows, and saves it with the game.
- **Farm fields, forest, fishing and animal zones already reach 75 tiles** from the beacon. River Patrol is 30 tiles away, well inside.
- **75 is a real ceiling.** The game only keeps about 75 tiles around you loaded. Past that the crew can't work while you are at the beacon, whatever the setting.
- **The base area draws itself from your Empire base, and fields from your Empire farms** (sections above and below).

## Your base reaches outdoors, the crew follows it, a crew farm, and your own bed (30 Nov, late)

Your calls: the crew's base should be the base you defined, it should reach some way outdoors, and the crew should not sleep in your bed.

- **The base reaches 6 tiles outdoors now.** Before, only the painted indoor tiles counted. Now every ground-floor tile within 6 tiles of the painted base counts as base too: crates, rain barrels and fields there are base storage, the base sort reaches them, and a truck parked there docks. Basements and upper floors get no extra ring. Empire menu (Numpad 0) > switches > "Base yard: 6 tiles" switches 6, 10, 3, off.
- **Add an open area to the base with two corners (1 Dec, evening).** Right-click the ground > Empire Zones > "Add rectangle to base: corner 1 here", then right-click the opposite corner > "Add rectangle to base: FINISH here". That rectangle of ground (the floor you clicked) joins the base, at most 60 tiles a side; for a bigger area add a second rectangle next to it. Use it for the open ground beside the base where a pen, bird feeders, nitre beds and the manure crate go: the crew only works those inside the base. Building there already takes materials from the base boxes (anything within 40 tiles of the base does). "Add to base here" still does buildings and walled yards, and "Patch: add 5x5 here" still fills small holes. Not tried in the game yet.
- **A neighbour's house within 6 tiles counts as base too** (its ground floor). If that pulls in boxes you don't want, set the yard to 3 or off.
- **The crew's base area is your Empire base plus the yard, and it keeps following it.** Paint more base or change the yard and the crew area is redrawn within ten game minutes (the yard button redraws it at once).
- **Pieces of your base that stood apart are joined now.** Last session 457 of your 1,304 base tiles were in pieces the crew could not use, because they did not touch the beacon's piece. The yard joins pieces up to 12 tiles apart. A piece still cut off gets a one-tile path to the nearest joined piece when the gap is 30 tiles or less. The console line `[EmpireCrewBase] beacon ...: joined to the beacon now N, not joined M` says how many tiles are joined.
- **An area you draw or change in the crew's window is left alone** and stops following. "Crew area = Empire base" in the Empire menu takes it back. If NPC Crew refuses a new area, the old one stays.
- **A crew farm of its own.** Right-click the ground > Empire Zones > "Farm: corner 1 here", then on the opposite corner "Farm: FINISH here (the crew farms it)". That paints an Empire farm, and the crew gets it as a field in NPC Crew's Fields tab at once. The crop picks itself (see "Crew fields pick their own crop"), and the hourly jobs pass gives someone the farm job. "Farm: delete this farm" on a farm tile removes the farm and its field.
- **How far:** a farm must be within 75 tiles of a beacon, counted like the base (the farthest tile, along x or y). It goes to your nearest beacon. Tiles past 75 are left out. A farm past 75 from every beacon is not farmed, and the console says that a beacon within 75 tiles of it would make it a crew farm.
- **How big:** one field is at most 400 tiles (20 by 20). A bigger farm becomes several fields. A painted farm is at most 60 tiles a side, and one beacon holds at most 64 fields.
- **Seeds and water:** the farmer takes seeds and buckets from the base boxes even when the farm is outside the base area. Water comes from the nearest water tile (river, pond) within 45 tiles of the plot, or from the rain barrel set for the field in NPC Crew's Fields tab. Whether a tap counts is not known. (Read in NPC Crew's code, not seen in play.)
- **The field is striped, not planted wall to wall.** Each field runs path, bed, bed, path... along its longer side, so the farmer can walk in. A full 20 by 20 field has 13 bed rows (260 of its 400 tiles). The stripes restart at each 20-tile field edge of a big farm. Fields need a produce crate (or the collection crate) for the harvest: with neither, or both full, the farmer stops harvesting.
- **Farms stay farms.** The yard never covers a farm, and farm tiles are never part of the crew's base area. Fields you draw yourself in the crew's window are never touched, and a field of ours you delete there is not made again until you change that part of the farm.
- **Your bed is yours.** The bed you sleep in becomes yours and the crew keeps off it. Sleep in another bed and that one is yours instead. Right-click a bed: "Empire: My bed (crew keep off)" marks it, "Empire: Let the crew use this bed" shares it. A crew member you gave your bed in the crew's window loses it and takes a free bed, so put enough beds in the crew quarters.
- **Not seen in play yet.** The `[EmpireCrewBase]`, `[EmpireCrewFarm]` and `[EmpireKingsBed]` lines in console.txt say what happened each time.

## Foresters stay near the base, and the wood yard says how full it is (2 Dec)

You said: "i just had charles davis crew like so far away from the base wtf? i never sent hm out? he is the forester wtf?" and "it says wood yard is full even when i had a decent sized area drawn".

Why it happened:
- **Charles:** NPC Crew lets a forester work any clearing, however far, and our crew jobs gave a forester the base's first clearing without looking where it was. His post ended up at 5905,5300, about 190 tiles west of the base.
- **The full yard:** the game only keeps the world loaded about 70 tiles around you. When you walked away, NPC Crew saw no room on yard tiles that weren't loaded, and we said "the wood yard is full".

What you see now:
- **Foresters only work clearings and planting areas in the base or up to 60 tiles past its edge** (or 75 tiles from the beacon). A farther one says "too far out, the foresters skip it" in Work areas, and nobody is given it.
- **A forester with no clearing near the base goes to relax at the base.** Their row in the crew window says "needs you: no clearing near the base: draw one in Work areas".
- **One forester at a time unless logs run short.** Crew relaxing at the base get a second forester's job only while the base is short of logs, like food. Otherwise the console says "no job here needs more hands (logs are not short)".
- **A crew member found far out while you're in the base** is named in the console with where they are, their job and why. One with a base job and no body there is brought back next to you after a minute (NPC Crew's own Bring here, twice at most).
- **The Wood yard line counts:** "Wood yard: 12 of 40 spots used." It also says which tiles take no bundle and why (too far from you to count, drawn upstairs, a tree or a wall, things lying there). It says full only when it is.

What you do: if a clearing reads "too far out", draw one nearer the base. If the yard says some tiles were drawn upstairs, draw it again standing on the ground floor.

Console lines start with `[EmpireCrewNear]` and `[EmpireWoodYard]`. Not seen in play yet: the 60-tile limit against your real Clearing 1 (if it reaches far out, the whole of it is skipped and you redraw it nearer), and Bring here of a far member.

## The hourly stutter, while you sleep or fast-forward too (2 Dec)

Your 2 Dec console log timed the hourly work at 450-580 ms most game hours (867 ms at worst), so every game hour froze the game for about half a second, most of all while you slept or fast-forwarded. Three files read your base storage each hour, each in a single frame: the crew's auto jobs (424 ms, mostly the restock reading the base), the crew pipelines (about 250 ms) and the auto label. The solar base check took about 50 ms every ten game minutes.

- **Base storage is read once an hour, a small piece each frame.** The crew's auto jobs, restock, auto label and the food card all use that one read now. None of the hourly work reads the base inside a single frame any more.
- **Every item counts.** The read used to stop at 6000 items, so on your base (about 23,000) the crew's counts were short. Now every item in every box is counted.
- **The hourly jobs run a few milliseconds a frame** after the read is in, instead of all at once on the hour. They come out the same.
- **While you sleep or fast-forward,** the crew's hourly jobs, pipelines and auto label run every 3 game hours instead of every hour. The day's goods come out the same (they are counted per day, and the first hour of the day and the evening report always run). A crew member without a job may wait up to 2 extra game hours for one, and a new box is labelled up to 2 hours later.
- **The crew's crates are filed while you sleep.** Sleep used to count as busy, so nothing was filed all night.
- **The solar base check** no longer re-reads your painted base every ten minutes, only when you paint.
- **What's different:** the auto label no longer labels Ammo Maker's feeders, nitre beds and electrolysis setups (they are not storage). The restock no longer takes guarded items from a box marked keep, or anything from an Ammo Maker feeder. The food card's calories are as of the last hourly read.

Not checked in the game yet: the real frame cost. The tests count work, not real milliseconds. In your next console log, compare these EventTimer lines with the 2 Dec ones:
- EveryHours `63_CrewAutoJobs.lua:2309` (was `:1569`, 424 ms), `75_CrewWork.lua:4131` (was `:3590`, about 250 ms), `54_CrewQoL.lua:439` (was `:302`). They should be far lower.
- EveryTenMinutes `73_SolarBase.lua:126` (was `:107`, about 50 ms).
- New OnTick lines for a few frames after each hour: `75_CrewWork.lua:1597`, `63_CrewAutoJobs.lua:2233`, `54_CrewQoL.lua:346`, each about 4 ms.
- `[EmpireCrewWork] base read took N ms over T ticks, worst tick W ms` shows only when a frame of the read passes 20 ms.

## The crew eat like people: 2 meals a day (2 Dec)

Asked how much the crew should eat, you said: "Realistic, 2 a day".

Before: NPC Crew counted any piece of food as a full meal, a crisp the same as a pot of stew, and a crew member got hungry so slowly they ate one item every two to three days. The food in the base lasted far longer than it should.

What happens now, with nothing to click:
- **Each crew member eats about 2,200 calories a day, in two meals.** They get hungry about every 12 hours. A meal is what its calories are worth: a small piece is only part of a meal, so they eat several, and a big pot of stew feeds several meals, eaten a part at a time while the rest stays in the pot.
- **A food the game gives no calories** still counts as a full meal, as before.
- **NPC Crew's needs rate setting (NeedsRateMult) no longer changes how fast they get hungry,** only thirst and the other needs. Set it to 0 and the crew never get hungry and eat nothing (NPC Crew's own off switch).
- **Out of food:** they stay hungry, and from 90 hunger they do no work until there is food again. An empty food crate no longer feeds a hungry member for nothing (NPC Crew used to), and they stop walking back to it until food is in it again.
- **While you're away:** the same meals come out of base storage for the days missed.
- **Crew economy window:** the Economy tab's Food line ("6 meals" a day) counts meals by calories (1,100 a meal); hover it for the calories. "Food lasts" counts only food the crew may eat, by its calories, for the whole crew at two meals a day each.
- **Hands off tab:** when the food in storage lasts under 5 days, a card says so ("Food for 3.4 days: ...") with a Best jobs button. Under 2 days the card and the tab's badge are red. With 5 days or more it is one line at the top.
- **Best jobs** plans food workers from the same days: "Food lasts 6 days (8 meals a day, 52,800 kcal in storage)".

Water is realistic too now: see the next section.

Console: one `[EmpireCrewHunger]` line a game, "realistic: 2 meals a day (2200 kcal), 5.83 a game hour, NeedsRateMult 1". Not seen in play yet: it was tested against stand-ins of NPC Crew. Watch the first real week: the stew keeping its rest (also after a reload), the food card's days, and a member who runs out of food.

## The crew drink like people: 2 l a day (2 Dec)

You said: "yes make water realistic".

Before: a crew member drank about 0.6 l of water a day, and any sip counted as a full drink.

What happens now, with nothing to click:
- **Each crew member drinks about 2 l a day.** They get thirsty about every 10 hours and drink 0.84 l. Relaxing, they drink smaller amounts more often.
- **A drink is what it holds.** From bottles they drink what they need, bottle after bottle. A barrel with only a little left gives only that, and they look for water somewhere else. The water really leaves the barrel, sink or bottle.
- **Taps on running water and wells are free and endless.** Your save turns the water off on day 120. After that, rain barrels and stored water bottles are what the crew drink.
- **Out of water:** they stay thirsty, and from 90 thirst they do no work ("Too thirsty to work -- needs water first."). They don't keep walking to an empty barrel.
- **While you're away:** the same 2 l a day comes out of the base's water for the days missed.
- **Hands off tab:** right under the food, "Water for 3.3 days: 20 l stored, the crew of 3 drink 6 l a day." Under 5 days it is a card; under 2 days it is red. With running taps it says "the taps run: free and endless".
- **Crew economy window:** water is in litres: "Water: 1.3 l today, 4.8 l a day".
- **NPC Crew's needs rate setting (NeedsRateMult)** no longer changes how fast they get thirsty. At 0 they never get thirsty (NPC Crew's own off switch).

Not counted on the card: water left in sinks, toilets and baths after the shutoff, so the card may say fewer days than you have. Frozen barrels in winter are not handled and not seen yet.

Console: one `[EmpireCrewThirst]` line a game, "realistic: 2 l a day, 6.94 a game hour, NeedsRateMult 1". Not seen in play yet: it was tested against stand-ins of NPC Crew. Watch: a barrel going down about 0.84 l a drink, the card's days after day 120, and a member who runs out of water.

## Cans: the crew open them with a can opener (2 Dec)

You said: "they should be able to open cans with tools". NPC Crew never let the crew eat a sealed can or jar on its own.

What happens now, with nothing to click:
- **A can opener or a sharp knife in a crew base box, or in their own bag,** and a hungry crew member opens and eats tinned food. The empty can is left behind. A dull or broken one opens nothing.
- **Jars and pull-tab cans** (sardines and the like) open by hand, no tool needed.
- **No can opener anywhere:** the cans are not counted as food. Hands off has the to-do "3 cans the crew can't open: put a can opener or a sharp knife in a crew box. They aren't counted as food until then." The Economy tab says the same at the top. Every food figure says it leaves them out: the food line ends "3 sealed cans not counted: no can opener", and the "All food" row says "not counting 3 sealed cans". Put a can opener in a crew base box and all of it goes away.
- **Food you locked in NPC Crew's food list stays locked.**
- **One number for food days.** The Food lasts tile, the Economy tab's food line, the Hands off food line and Best jobs all show the same days: food the crew can eat, by its calories, over what the crew eat in a day.
- **The Work areas tab** no longer stops with an error when it says which way an area is from the base.
- **The Economy tab's ledger** no longer prints an error for each food kind it checks.

- **A crew member at a bench eats before the next batch.** NPC Crew only lets a bench worker eat between batches, and it gave them one moment to do it, so a worker could go batch after batch hungry. Now a worker who is hungry when a batch ends eats before starting the next one; the card says "Eating before the next batch." The batch they are on is never cut. Thirsty works the same ("Drinking before the next batch."). With no food or water anywhere, they carry on working and Hands off says there is no food.
- **"Hungry" and "thirsty" on the crew card start where the crew go to eat or drink** (70, or 40 while relaxing), not at 50. A crew member who eats normally no longer reads hungry a third of the time.

Console: one line per meal (`meal: Luca ate Tinned Beans + 2 more (1200 kcal) from the crate at 5,5,0`), one when a crew member finds no food they may eat (`no meal: ...` and why), and, once a member is well past hungry with no meal, `hungry: Luca hunger 84 (eats at 70), last meal 6 h ago: ...` saying what is in the way. A bench worker kept back to eat: `hold: Luca hunger 75 (eats at 70): eats before the next batch`. At most one of each a crew member an hour.

Not seen in play yet: the can opener check against real items, the empty can left behind, a bench worker going to eat between batches, and the console lines in your game.

## The crew go to bed at night, each in a bed of their own (1 Dec, night)

You said: "NPCs arent going to bed and sleeping at night... coudl we have each NPC literally claims a bed and bed influences their happiness? so we need to build beds? and have rooms quaters?"

Why they stayed up: NPC Crew only sends someone to bed while they stand around or relax and are already tired. Anyone with a job worked through the night until they dropped.

What happens now, with nothing to click:
- **Bed at 22:00, up at 6:00.** At 22:00 every crew member on a job at a crew base gets NPC Crew's own shift plan switched on: their job by day, Sleep at night. NPC Crew walks them to their bed and wakes them at 6:00, and then the plan is switched off again, so they go back to the job they had (and back on Auto if they were).
- **Your own shift plans are never touched.** A plan you set up or switched on in NPC Crew's Orders tab stays yours, and so do followers, guards and crew you told to stay. Switch someone's plan off at night and they stay up that night.
- **Each member takes a crew bed of their own.** Never your bed (the one you sleep in or marked "My bed"), never two in one bed. A bed you gave someone by hand in the Orders tab stays theirs. Pick a bed up, sleep in it yourself, or lose a member, and the bed goes to someone else within the hour.
- **Crew quarters.** Crew economy window > Work areas > Crew quarters > "Draw crew quarters", then drag over the rooms. Beds in there are given out first, and by day someone sleeping elsewhere moves into a free one. The list shows who sleeps there.
- **When beds run short,** the Hands off tab says "Beds: 4 of 6 crew have a bed. Build or bring 2 more beds." with a Crew quarters button. Until then the ones without a bed sleep in any free bed NPC Crew finds, or on the floor.
- **Each crew card** says where they sleep: "Sleeps in: good bed, crew quarters", or "no bed of their own yet" in amber.

Does a better bed make them happier? Honest answer: NPC Crew has no happiness, and it never looks at how good a crew member's bed is. What does count is ours: a member with a bed of their own gets a wellbeing bonus, and sleeping keeps tiredness down, so they earn more work points the next day. A good bed and a bad bed count the same for now. If you want a good bed to earn more, say so and it goes into the work points.

Console lines start with `[EmpireCrewSleep]`: one per plan on or off and per bed taken or given up. Not seen in play yet: the crew really walking to bed for every kind of job, the 6:00 switch-off, and the night when you sleep through it.

## Best jobs: one click sorts the whole crew (2 Dec)

You said: "i can't just one click assign all to best positions right? most needed things... like right now we have two on foresting... no need like idk everything sitll bit confusing werid".

Now you can. **Empire menu > Crew > Best jobs**, or the **Best jobs** button in the Crew economy window, opens the same window. Read it top down, then press **Assign all**:
- **The top line counts your crew by area:** "Water 1 | Food 3 | Logs 1 | Benches 4 | Waiting 2 | Following 1". Under it one line: how many move, how many wait for you, how many to-dos, how long food lasts.
- **One lit line per member who moves:** "Ana  Forester -> Farmer  second one: food lasts 4 days". Amber means they wait for you, blue means they start later by themselves.
- **For you to do:** one line each (draw a farm field, build a smithing bench...), with an Open button where NPC Crew has a tool for it.
- **No change:** everyone else, quiet, one line each.
- **Assign all** moves everyone on a lit line, the most needed job first: water, food, upkeep, raw materials, then the benches. Cancel closes it.

How it decides:
- **One worker per job first.** A second one only when it's needed: food running short, logs running short, or every needed job already has someone and nothing better is left. The line says which. Two foresters with food for 4 days: the second one goes to the fields.
- **A member keeps their job only when it's still their best place.** Someone good at their job (level 4 or more) stays unless food is under 3 days or someone else is 3 levels better.
- **Never moved:** crew following you, on guard, told to stay, on a shift plan, and anyone you keep. **Click a name to keep them where they are**; click again to let them go. Nothing else locks anyone, so a job you gave by hand earlier is sorted too (the preview shows it first).
- **Away, unwell or asleep crew** are planned and start by themselves when they're back, well, or up at 6:00. Nobody is woken for it.
- **Re-plan every morning** (on): at 6:00 at most one member moves, only for a clear gain, never anyone you keep or gave a job by hand.

Not seen in play yet: the window in the game's own font (the checks measure a fixed-width font, normal and 2x), NPC Crew's own job windows being noticed, a bench handed from one worker to the next inside one click, and a sleeper's move landing after 6:00. On an older save, a name you clicked before this version is not kept any more: click it again. Console lines start with `[EmpireQoL] Best jobs:`.

## Why crew show as "away" (30 Nov, night; fixed 1 Dec)

You asked why survivors sometimes show "away" ("Out of range - waiting where you left them") when they never left the base.

- **"Away" only means the game isn't running that crew member right now.** NPC Crew marks a card away whenever that member's body isn't loaded. Nobody is deleted: the 30 Nov log has no crew removed.
- **When you're far away it's normal.** After a trip the base isn't loaded until you come back, so everyone there shows away for a moment.
- **The bug, now fixed:** when a body failed to load back in, NPC Crew only rebuilt that member at their post while you stood within 25 tiles of it, and your base is about 87 by 72 tiles. Your 1 Dec log showed it: posts 36 and 42 tiles from you stayed missing while the near ones came back. Now, while you are in the base, our pack rebuilds anyone whose post is in the base and loaded once they have been missing for 30 seconds, through NPC Crew's own rebuild.
- **What you do now:** nothing. A post at the far edge of the base comes back once you are close enough for that spot to load. "Bring here / unstick" on a roster card still works, and a worker you bring over goes back to their job by themselves about 20 seconds after they reach the base. Press Follow on their card if you want them to keep following you.
- **New recruits:** they follow you at first. After half an hour in the base they go relax there and the hourly job pass gives them a job. Press Follow on their card to keep one with you. In the Crew economy window, anyone following you or staying put says so, with a "Give a job" button.
- **In console.txt:** `[EmpireCrewPresence]` lines say each rebuild (name, post, how far), each worker put back after Bring here and each recruit sent to relax. The `[EmpireCrewAway]` lines still say who went away and when they came back.

## Crew who slept upstairs come back (2 Dec)

You said: "and many npc are missing didn't we say we fix this". The rule stays: everyone is in the world whenever you're in the base.

- **What went wrong.** Your 2 Dec console had six crew (Lincoln, Mia, Luca, Charles, Noah, Gabriel) whose saved spot was an upstairs bed. When the base unloads while someone sleeps, NPC Crew saves the bed itself as their spot, and it only rebuilds someone on a tile you can stand on. A bed isn't one, so it said no every time, and our fix gave up after five tries without telling you. Wyatt and Lucy, whose spots were open floor, came back fine.
- **Now:** a missing member whose spot is a bed or furniture, or a tile someone else already has, gets the nearest free floor in the same room, each their own tile. They come back there and walk to bed at night as usual. The new spot is saved, so a reload keeps it.
- **If someone still isn't back** after five tries, their card in the crew window says "Not back" with the reason in plain words, what you can do, and a **Bring here** button that builds them next to you (they keep their job). It keeps trying once a minute while you're in the base.
- **Bring here on someone asleep:** they go back to bed by themselves once they're in the base, unless it's morning by then; then their day job takes over.
- **In console.txt:** `[EmpireCrewPresence]` lines say each spot moved (old spot, why, new spot), each refusal with NPC Crew's own answer and the plain reason, and when someone is not back after five tries.
- **Not seen in play yet:** that the game agrees with the test about which tiles are free and reachable, and that the six come back next to their beds on your save.

## Cleared trees end up tied in the wood yard (1 Dec, night)

You said: "i defined a log zone but the workers arent bringing the logs there and packing it nicely" and "i just want one to chop down all the wood of the near lake place so we can build farm".

What you see now:
- **The forester clears your Clear trees area and carries the logs to the wood yard.** Once 16 logs lie on the ground, felling pauses: the forester ties them 4 to a bundle, stacks the bundles in the wood yard, then goes back to felling. When the last tree is down, the area disappears as before, and the carrying goes on until every log in it is in the yard. Twigs and branches are picked up by NPC Crew's usual rules.
- **Nothing is replanted.** No sapling goes into the cleared ground, and trees the crew planted are left standing.
- **Leftovers:** under 4 logs left over (not a bundle) go to the collection crate, and from there into your Empire storage.

What you do:
- **Keep rope in Empire storage.** 2 ropes tie 4 logs (sheet rope works too). On the hour the crew take what the logs need, up to 16 ropes each (this rides on the hourly "Crew auto jobs" switch in the Empire menu, on unless you switched it off; with it off, the crew only use rope in their own crew bins, and the window says so). With no rope, nothing is carried and the logs wait where they fell: the Work areas tab shows "The wood yard needs rope to tie logs: 2 ropes per 4 logs" under Wood yard, and Hands off shows a "Needs you" card.
- **Draw a wood yard** at the base if you haven't. Without one, cleared logs stay where they fell, and the Clear trees kind says so. A yard drawn later starts the carrying.
- **If the yard fills up**, draw a bigger one or a second one. Until then, the logs left wait in the field, and Work areas and Hands off say so.

Console lines start with `[EmpireWoodYard]`: when an area is cleared and how many logs wait, when carrying starts and stops, one line per batch stacked, when an area is done, and rope fetched or missing. Not seen in play yet: the whole thing against NPC Crew in a real save (tested on a stand-in of its forester), and a forester who also has a shift plan.

## Crew hands off: one store, crates set for you, animals set up (1 Dec, night)

You said: "do we really need produce crate? ... they just put things whereever appropraite best... like if food or meat needs fridge it puts into fridge space... and again atuomae as much as possible" and "i want to be as hands off as possible".

What you no longer have to do:
- **Empty the crew's crates.** What the crew drop in the collection crate, the produce crate and the fish crate is filed into your Empire boxes by the same rules as Sort all: fresh food to the fridge, raw meat and fish to the freezer, everything else to the box it belongs in. It happens every 10 game minutes while you are in the Empire base and not busy (no zombies close, not driving). It also happens while you sleep (2 Dec).
- **What stays in the crew's crates, because a crew job reads it there:** seeds and seed packets (the farmer sows from them), up to 20 of a vegetable a field grows from vegetables, animal feed in the collection crate (the keeper feeds from it), the crew's tools in the collection crate (rake, scythe, shears, cleaning tools, dig, cut and felling tools: 3 of each; buckets and water carriers: 6; a butchering knife only while butchering is on), plant care supplies (spray, fertilizer, compost bags: 10 of each), a crew standing order's output up to its target (the crew count that stock only in their own crates; the rest is filed), favourites and rotten food. The manure crate is never emptied.
- **Cheap.** One filing run per pass for the base you stand in, however many crew beacons share it. When nothing can move (no box with room, a bag with things in it), the next try waits longer each time, up to 2 game hours, until something new lands in a crate.
- **No back and forth.** While this is on, the crew's crates belong to the crew: Sort all never puts anything into them, and the crew's hauler only takes out of them. Each box has one owner, so nothing moves back and forth. Workers still get their materials back through crew restock.
- **Set a collection crate.** A crew base without one gets the nearest EMPTY plain Empire box within 45 tiles of the beacon: never a box with a storage tag, a PRIMARY box, a fridge, freezer, wardrobe, dresser or medicine cabinet, a compost bin, a box with anything in it, a labelled crew box or one you keep the crew out of. The produce crate follows the same rule, since the food is filed into the fridge from there. No box like that: nothing is set, and a red halo and console line say once "No free box for the crew's collection crate within 45 tiles of the beacon. Place an empty crate there." A full collection crate stays where it is.
- **Set a manure crate.** A base with an animal zone of its own gets one on the empty plain box nearest the pens (a compost bin keeps its compost job).
- **A crate you set yourself on a fridge or a tagged box keeps that box's job:** it stays in Sort all and the base index, and nothing is filed out of it.
- **Set up animal zones.** For every animal zone within 75 tiles of a crew beacon: a zone nobody tends goes to the base's animal keepers, every trough without a role gets one (a trough with water is a water trough, one with feed a feed trough; empty ones nearest the water barrel are water first, then at least one feed trough), and manure raking is switched on. Slaughter is never switched on. When a keeper dies, leaves the crew or moves to another base, the next keeper takes the pen. A pen within 75 tiles of two of your crew beacons counts for both in NPC Crew, so it is left to you (one console line says which).

Your choices always win: a crate, keeper, trough role or raking switch you set, change or clear is yours from then on and is never touched again. Taking a pen off a keeper who still keeps other pens counts as your choice.

What still needs your hands:
- Recruit an animal keeper (Best jobs plans one when there is an animal zone) and keep a rake in crew storage, or manure raking does nothing.
- If a crew worker can't find filed goods, use Empire menu > "Label my boxes for the crew" once, so the crew see your boxes as their bins.
- Rotten food stays in the crew's crates; clear it out now and then.

Console lines start with `[EmpireCrewHandsOff]`: one per crate set, zone set up and filing (what went where). Not seen in play yet: the filing from crates you are not standing next to, the keeper and trough buttons acting from the timer the way the Animals tab does, and the trough water and feed readings.

## Crew work days: the crew bring goods in every day, and one window runs the crew economy (1 Dec)

You said: "make them basically stable source of income... they work and just gather and get those things instead of just being a crafting transform", "we want them to keep crafting 5.56 and 7.62 51s", and for the window: "show me what input im putting like what food consuming... and what output im getting... who is doing what job and see their stats and conditions and also assign them and see how much they produce".

How the crew work now:
- **Every trade worker brings goods in each day** without materials: the reloader makes ammo with no gunpowder, the hunter brings meat, hides and bones, the mechanic scrap and sheet metal, the carpenter planks and nails, medicine bandages and pills, and so on. The old material lines are still in each list.
- **How much depends on her:** skill (grows with the days she works), wellbeing (fed, watered, rested, not bored, clean, her own bed, not hurt, no crew death this week) and her bench (better bench, more goods). Starving or exhausted: no work that day.
- **When her points for the day are spent** she says "Done for today" and does a base job (sorting, fishing...) until tomorrow. Her "keep N in stock" still stops her when the shelves are full.
- **The reloader** has 5.56 (keep 2000) and 7.62x51 (keep 1000) at the top of her order, and they take turns. 7.62x51 needs the powered tier-3 press, so Mia on a tier-1 bench makes 5.56 until the press is built.
- **At 20:00** one line tells you what each worker brought in that day.

**Empire menu > Crew economy** opens one window with three tabs. You can resize it (800 x 600 or bigger). **Text size: Small / Medium / Large** changes the text size, and it remembers.
- **Top tiles:** Crew at work ("3 of 8"), Food lasts (red under 3 days), Runs out first (the good and its days), Bring back, and Water ("16 l a day": what the whole crew drink, 2 l each; "taps: endless" when the taps run). On a small window or with big text the tiles use smaller text or go to two rows; none is left out. Hover a tile for more. **Best jobs** (opens the job planner), **Work days: ON/OFF** and **Text size** are on the tab row; when they don't fit beside the tabs they use shorter titles, then a row of their own.
- **Crew tab:** one card for each crew member: a round badge with her initials, her name (it gets the room first and is cut with "..." only when it has to be), her trade on a small chip ("Reloading", "No job"), and a status of up to two lines with a coloured dot (green working, amber short of something, yellow idle, blue resting, red unwell, grey away). Scavengers say "Out scavenging" and what they bring back. Click a card to see her on the right: her picture (the game's 3D model, her whole body; her initials badge until it draws, and "away" when she is not loaded), her trade, her skill and days to the next level, her wellbeing and its five needs, then Made today, Short of and Rare finds lined up under each other.
- **Change her job:** pick a trade or a base job in the Job box and press **Assign**. A new trade goes to a free bench of that trade, a base job to the base's own work. If it can't be done, the window says why, with a button when there is something to open or draw.
- **Change what she makes:** her standing order shows her lines with **Keep** (the target) and **Have** (in storage now; amber when below the target), then the Add row right under them. Click a line, type a number in the **Keep** box and press **Set keep**. **Up** and **Down** change the order, and **Take out** removes the line. To add one, pick it in the Add box and press **Add line**.
- **Economy tab** (new 2 Dec): what the crew bring in for free, where it all goes, and what the benches make.
  - **The top line** says what the numbers are and how many crew were near you: "A day, 7-day average (today small under it). 12 crew, 4 here most of the week." The game only runs crew within about 70 tiles of you, and they only get hungry while near you, so 12 crew with 4 here eat like 4. When that is why the food is low, the line says "Food: crew near you 33% of the time." Hover it for the whole reason.
  - **Comes in free:** a row for each good the crew gather or scavenge: fish, logs, crops, eggs and milk, and each salvager's finds ("Scavenged (salvage)"). Each row shows how many a day (today small under it), a bar of where it goes (eaten, each bench in its own colour, banked), how many are in stock, and how it is going: **building up** (green), **steady** (grey), **drawing down, 12 days** (amber), **short, 2 days left** (red). A surplus is never red. Days are counted for food as a whole and for what a bench works, never for one food on its own: the crew eat whatever food there is, so a lollipop never shows "used up in 2 days". Each bar is that good's own: a full bar means "all of what comes in", not "as much as the biggest good". An amber mark on a bar means more goes out than comes in. "Food (all kinds)" is the first row, with the meals the crew ate; with realistic hunger its second line counts the meals by calories ("16 meals a day (17,600 kcal)", or as much as fits), its days are how long the food in storage lasts the whole crew (the same count as the Hands off food card), and its name becomes "All food (pieces)": what comes in, the stock and the bar count pieces of food (a fish, an egg, a tin), and several pieces can make one 1,100 kcal meal. After 8 rows the rest fold into "and 3 more, all building up"; press **Show** to see them. A row that is short or drawing down is never folded.
  - **Water:** one row: the litres the crew drink a day (the same number as the Water tile and the Hands off tab), today's so far small under it, the litres stored and how many days they last ("3.3 days left", amber under 5 days, red under 2), or "taps: endless" when the taps run.
  - **Made at benches:** a chain that stopped comes first, as a card with where it stopped, why (in red) and a button when there is something to open ("Open the Animals tab", "Best jobs"). Then a row for each good a bench makes: what it takes and what it makes a day ("Log 4, Nails 2 -> 8"; on a narrow window the materials are cut, never the "-> 8"), stock, and the material that runs out first ("Log: short, under a day left"). The tab's name shows how many chains stopped.
  - **Click any row** for that good's page (**< Back** returns): who brings it in ("Fishing  Charles"), **You / other** (what changed in stock that nobody booked: what you hauled in, under Comes in; what you took out or what spoiled, in amber under Goes out; each section's total counts it, so the lines add up), where it goes ("Carpentry -> plank"), and under **Standing orders** the keep lines that pause a bench ("Plank keep: 200, have 140 (Sam's order)", "Wooden Crate keep: 4, have 1; it uses plank (Sam's order)"; **Set keep** opens Sam's order on the Crew tab with that line picked), and when it runs low, what to add ("Short of egg? Add an animal keeper.") with **Best jobs**.
  - What to do with it: when a row turns amber or red, open it and either add the job it names (Best jobs), haul some in, or lower the keep of the bench that eats it. You / other shows whether your own hauling is what keeps a good going.
- **Stock tab:** every good the crew make or use, with a raw / goods / loot tag, in stock, made, used and net a day, and days left. The goods that run out soonest are at the top (red under 3 days). Net is green when stock grows and red when it shrinks; a good made as fast as it is used says "steady", one that grows says "growing" under days left, and "-" means nothing there. You can filter to raw, goods or loot.
- With no crew yet, the Crew tab is one message saying how to recruit.
- Lists scroll a card or a row at a time with the mouse wheel, or with a click on the bar. Hover anything cut short with "..." to read all of it.
- With big text in a small window, the profile on the right uses a smaller text size so every box and button fits. If even the smallest size does not fit (a 2x game font scale), the profile scrolls with the wheel or its bar.

Not checked in the game yet: that NPC Crew's catches, harvests, eggs, logs and water really get booked on the Economy tab (the console says "5 of 5 NPC Crew deliveries booked" when they are; milk in buckets, eggs picked off the ground and anything you haul show only in You / other); the 3D picture in this window (NPC Crew's own windows show it the same way; when NPC Crew draws it, NPC Crew's framing is used), the real font widths and the resize corner, that meals and drinks really get counted in the live game, and Assign in the live game. The layout was tested with stand-in fonts at all three text sizes, at 800 x 600 and 1280 x 800, with long names everywhere, and with fonts 10-15% wider and at a 2x font scale. At a 2x font scale in a window narrower than 1440, the tab row is still too crowded. If a meal shows as "food (kind not seen)", the count is right but the food's name was not caught.

## Crew who are stuck say so, downed crew get helped up (1 Dec, night)

- **Crew economy window:** a member who is stuck no longer says "working". You see **Needs you** with one line: "no
  saw", "the fish crate is full", "their bench has no power", "nowhere to put what they made"... A code the mod
  doesn't know shows "paused: <code>". Where there is a fix, a button sits under the job (Turn work days on, Find a bench,
  Help up).
- **Tools:** when someone is missing a tool and base storage has none, Best jobs' to-do list says "Craft or find a saw
  for <name>". If a working one is in storage and Auto jobs are on, the hourly restock hands it over and nothing is asked of
  you.
- **Downed crew:** helped up by themselves once no zombies are within 12 tiles and no horde is on, then back to work.
  Crew who fell far away are brought to you when you are back at a base, awake and on foot. The row says what it waits
  for, and **Help up** does it now. The console prints one `[EmpireCrewHelpUp]` line each time.

## The crew keep working while you're away (1 Dec, night)

You said: "also teh crew away thing is kinda fucked beacuse they stop logging when im away... like do they still do the jbo? didnt we say we can fake it by sure we dont render it but it all calculates after them rendering in?"

- **Yes, now they do.** While you're away the game doesn't run the base, so nobody there works. When a crew member's body loads in at the base again, the days they missed are worked out in one go, at the same rates as live work: the same points, skill, lines and keep targets, and inputs taken from base storage. A smith away three days comes back with the same nails as three days worked in front of you.
- **They eat and drink from the base for those days:** two meals a day by calories, as at home (see "The crew eat like people" above), and about 2 l of water a day. With no food or no water in the base they work less, and not at all once starving or parched.
- **Up to 7 days.** A longer trip pays the last week.
- **What you see:** a note over your head, "While you were away: Sam made 120 nails", with "(short of sheet metal)" when something ran out, and "While you were away: 2 horde nights came to the base" when a horde night hit it. The crew window's Made today tip shows the same for a day. Console lines start with `[EmpireCrewCatchUp]`.
- **Not caught up:** fishers (NPC Crew already does that itself), farmers and animal keepers (the game grows crops and moves animals on while you're away anyway), cooking and other recipes that use NPC Crew's own crates, and the hunter's fresh meat (it would arrive days old in a warm box). Foresters: see below.
- A crew member who stays missing while you're in the base (the far side of a big base) is caught up once the body loads back in.

Not seen in play yet: it was tested against stand-ins of NPC Crew and the base (food, water spots, a reload in the middle).

## Foresters keep felling while you're away (2 Dec)

Same request: "do they still do the jbo?"

- **Yes, foresters now do.** When you come back and a forester is at work again with the Clear trees area loaded, the trees that forester would have felled while you were gone come down, a tree at a time over a minute or two, at the live speed. The speed comes from NPC Crew's own timings: the axe blows a tree needs, walking from tree to tree, and carrying and tying the logs.
- **How much:** about 7 trees per game hour of work when the logs just lie where they fell, about 2 when they are also tied and carried to a wood yard 30 tiles away. Work hours are 6:00 to 22:00. At most the last 7 days count.
- **The logs go where they would have gone:** tied 4 to a bundle with 2 ropes and stacked in the wood yard. The rope comes from the forester's bag first, then from your Empire storage. With no rope, no wood yard or a full yard, the logs wait where they fell, as they do live, and the forester carries them once you add rope or room.
- **What you see:** a note over your head, "While you were away: Ana felled 12 trees (48 logs; 12 bundles tied and stacked in the wood yard)". The logs also count in the crew economy window for the days they were felled. Console lines start with `[EmpireCrewCatchUp]`.
- **Quiet:** the catch-up makes no chopping or falling sounds and no noise that draws zombies, so arriving at the base doesn't set off minutes of axe noise. The trees just come down, and leave the same logs, branches and stumps a normal felling leaves.
- **The axe wears as if it had done the work:** it loses about the condition (and sharpness) those blows would have cost it, and a dull axe takes more blows. If it would break, it breaks: the forester takes the spare axe from the bag if there is one, or waits for a new axe.
- **It waits when it has to:** a forester who is in bed, downed or without an axe, or an area only partly loaded, carries on when that changes, for up to a day. Nothing is felled twice, even if you save and reload in the middle.
- **Not caught up, and why:** farmers (the game already grows, dries and rots crops while you're away, so watering or harvesting afterwards would undo what it did), animal keepers (what the game does with animals while you're away can't be seen from a mod, so adding eggs or milk could double them), and replanting (the trees in planting areas keep growing while you're away, so they wait for the forester).

Not seen in play yet: tested against stand-ins of NPC Crew's forester, the wood yard and the base. In a real save it still needs a look at the speed, that the trees come down quietly with their logs, and the bundles in the yard.

## New mods and house rules (1 Dec, evening)

New mods (nothing is on the PC yet; steps in `docs/ADD-MODS-2026-12-01.md`):
- **Military Drop** (with Tooltiplib, Belt Walkie-Talkie, Signal Smoke): call a supply airdrop from a military radio. Set to bring no guard zombies.
- **Zombie Visibility Fix (+ Stair-O-Vision):** a fix for how zombies are seen, including on stairs; replaces the old Check Around.
- **Julles Tanker Trucks:** tanker vehicles to find, loot and haul. Only in areas you have not explored yet.
- **Second Back Slot:** one more slot on your back for a second long gun. Check your hotbar keys once.
- **Johnson's Weapon Racks:** buildable gun racks and cabinets for weapons and ammo.
- **Barricade The Door:** lock a door with a chair so it takes zombies longer to get in.

Removed from the mod list, each for one reason:
- **ProximityInventory: NOT removed after all (put back the same evening).** The review said our base registry did the same job. It does not: the registry is the crew's list of base containers, while Proximity Inventory is your "Proximity" tab in the loot window that shows everything in the containers next to you, so you don't open chests one by one (your 27 Nov call). It only does anything when you stand by storage. It is back in its old spot after Accessible Containers.
- **KnownAndCollected (and its patch):** a duplicate of Has Been Read, and it threw a warning.
- **GenRange:** a duplicate of Better Generator Info.
- **IMWSEnergyDrinks (old id):** kept for now. It is the old copy of Energy Drinks, but taking it out could delete its drinks from your world, so we test that first.
- **Dead Workshop items** (Guns of 93, Knox Survivors, Check Around and 12 more): not enabled anyway; unsubscribed to free disk space.

House rules (your words: "we never want respawn... there are soo many zombies on map to clear anyways" and "we dont want randomly spawning zombies"). The game enforces them at every start (`77_HouseRules`):
- Zombies never respawn, and cleared areas do not refill from outside (migration off, no shuffling into empty cells).
- The zombie count does not climb with the days (population peak is held at the starting level).
- Reactive Sound Events no longer spawns zombie or scream scenes (corpses, loot and gunfights stay).
- Military Drop brings no guard zombies.
- Generators burn fuel at the normal rate (your call, 1 Dec: "Normal fuel use"). The save had 0.01, almost free fuel. Expect to refuel a generator every few days of game time again; Better Generator Info shows how much is left.
- Changes reach cells you have not loaded yet; a cell you already visited keeps the zombies it has.

## Removing stairs you built wrong (1 Dec, evening)

You said: "i buitl a stair wrong but can't get rid of it."

- **Right-click any step > Empire: Furniture > "Remove these stairs (no tool needed)".** The whole flight goes: all three steps, and the floor tile at the top if nothing else joins it (the same pieces a sledgehammer would take).
- The vanilla way still works too: a sledgehammer in hand, right-click > Destroy, then click a step.
- It does not refund the planks and nails.
- **Run-over cones and other street junk (you said: "cones once ran over i can't do anything to it"):** right-click it (or the road next to it) > Empire: Furniture > *Remove knocked-over cone*. The same works for knocked-down signs, parking meters, mailboxes and bins, broken barriers, trash and broken glass; one on the next tile shows "(next tile)".
- *Clear small clutter around here...* asks once, then removes all of that street junk within 5 tiles outdoors. Fences, lamp posts, poles, roads, walls, trees, cars, furniture and items on the ground always stay.

## A cleaner, wider Empire menu (1 Dec, evening)

You asked: "the empire menu is getting hectic and large... the base zone hide and show outline we can just make toggle right? and just make it all nicer... and maybe wide as well?"

- **Numpad 0 opens one wide, short window.** No more long list.
- **On/off switches sit in a strip at the top and light up green when on:** Auto-chores, Crew auto jobs, Crew farm auto, Horde nights, Base outline, Base yard (6 / 10 / 3 tiles / off), Easy aim, Zombies attack walls. Clicking a switch flips it and the menu stays open.
- **Base outline is one switch now.** It replaces the old Show and Hide pair.
- **Actions sit below in four columns:** Base, Crew (and You), Vehicle, Travel (and Cheats). Clicking one runs it and closes the menu.
- **Labels are short; hover a button to see what it does.** Delete vehicle and Clear this room are tinted red.
- **Crew economy** sits in the Crew column and opens the crew economy window (see the crew work days section).
- The numpad keys still work, and a button shows its key.

## Place trailer (1 Dec, night)

You said trailers are super hard to park, and asked how a menu click could see the parking space. It reads the game's own tile data, not the picture.

- **Unhitch the trailer. Right-click it > Empire: Place trailer.** Or Numpad 0 > Vehicle > Place trailer, with a trailer within 8 tiles of you.
- **Its outline follows your mouse.** Green tiles are free. Red tiles are blocked. A line by the mouse says why: wall or furniture, tree, another vehicle, no floor, too far. The white tile is the hitch end.
- **R turns it 90 degrees. Left-click puts it there. Right-click or Esc cancels.**
- Clicking a red spot only tells you why. Pick another spot.
- It is the same trailer, so everything inside stays inside. It lands level and settles onto its wheels.
- A tile is free when it has floor on your level, nothing solid on it, no wall or fence running through the outline, and no other vehicle. Half a tile of room is kept all round.

Limits:
- Unhitched trailers only.
- Within 20 tiles of where it stands now.
- Four directions only.
- Single player only. Greyed out while a zombie is chasing you or very close.
- If it ever clips into something, use Unstick.

Not checked in the game yet: how the tiles look, that the outline lines up with your mouse, how the trailer behaves after the move, and that trees, fences and furniture all show red. After your first try the console has a `[EmpireTrailerPlace] settled` line. It says where the trailer ended up and whether its real outline stayed inside the green tiles.

## Building from base storage no longer stutters (1 Dec, night)

You asked: "for base storage... why does it have to keep scanning? surely we can basically treat the whole base as one and jsut take and do things right? does that make even crafting and building better?"

Yes, and now it does. The mod keeps one list of everything in your base (about 23,000 items in 550 boxes). It used to re-read the whole base inside a single frame (about a tenth of a second) every time something moved, and while you laid wood floors every plank taken set it off. That was the stutter.

- **The base list is rebuilt in the background, a small piece each frame.** You keep using the last full list until the new one is ready, then it switches over in one go. The game no longer freezes for a tenth of a second.
- **Building no longer triggers a rebuild.** When the quartermaster takes planks and nails from a box, it just subtracts them from the list.
- **The build window only gets the boxes that hold building stuff.** That means materials and tools any build recipe can use (planks, nails, logs, metal, bricks, hammers, saws and so on), plus any box the list has not seen yet. Your food, clothes and books boxes are left out, so the game has far fewer items to re-read each time the window refreshes. On a base like yours that is roughly 90 boxes instead of 550. Everything you can build from base materials still shows. Right after you move items, the build window gets every box again until the background rebuild catches up (a second or two).
- **The craft windows still get every box.**
- **If a click comes up short** (build, craft or a Base storage take), the mod rebuilds the list once on the spot and tries again. That covers the case where you just put the planks in a new crate. If the base really has none, it does not keep rebuilding.
- The Base storage window's Refresh button still rebuilds at once.

What you should notice: laying floors and walls from base storage without the stutter every few placements, and a faster build window.

Not checked in the game yet: how much each frame's slice really costs on your base, and how much faster the build window gets. Your console will tell us. Look for two kinds of line:
- `[EmpireBaseCache] ... (built in N ms over K ticks (M ms worst tick))`. The worst tick should be a few ms.
- `CraftFromBase: build window: N of M base boxes`.

## Crew jobs take benches from old trades; crated ammo counts (1 Dec, afternoon)

- "No bench" with benches built: a crew member keeps a claim on the bench of every trade she was once put on. Lucy
  (a cook) still held the mechanic's bench, so Luca the mechanic got "every mechanic's bench here is taken". Crew jobs
  now takes a bench over from an old, parked trade when no bench of that kind is free (NPC Crew's own "Take it over?",
  answered yes). A bench someone is working at right now is never taken.
- The reloader's "keep N in stock" now counts Guns of Marz crates (4 cartons each, what Pack ammo makes), so a crated
  stock no longer reads as empty.

## Horde nights: real zombies walk to your base (1 Dec)

Your call: "we dont want randomly spawning zombies... if i cleared river side then those zombies to form that horde will need to basically start walking ages ago". No zombie is ever spawned.

- **Every 4 to 6 days, at 16:00**, a red message says where it comes from: "A horde is gathering to the north-east. It should reach the base around midnight."
- **How:** a noise only zombies hear starts 220 tiles out on that side and creeps toward the base. The real zombies living along that side follow it, including ones in areas you are nowhere near (the same thing the helicopter does). A side you have already cleared sends very few.
- **An hour before** they arrive: "The horde is close: north-east side." From about 23:00 to 02:00 the noise sits 12 tiles outside your wall on that side and holds them there. Zombies can now break walls, so fortify that side.
- **Each horde** comes from a different side than the last, and the noise reaches further each time (80 tiles, growing to 200).
- **Empire menu (Numpad 0):** the "Horde nights: ON/OFF" switch (hover it to see the day of the next one); Base > "Horde night: tonight" calls one early.
- The switch "Zombies attack walls" must stay ON (it is ON in the save now). Turning it off makes walls safe again.
- Not checked in the game: how far zombies in far-off areas really walk and how tightly they stay together. After the first horde, console.txt `[EmpireHordeNight]` lines say how many arrived, so the distance and loudness can be tuned.

## A harder game: walls can break, darker nights, survival pressure (1 Dec)

Your call: "make base able to be broken so i have to fortify more... no runners, we also want survival pressure... no bandit raids... power and water goes off maybe half at 120". Changed in the save while the game was closed (backup of the old settings: `C:\Users\user\claude-backups\map_sand-2026-12-01-before-difficulty.bin`):

- **Zombies can damage what you build** (walls, gates, barricades). Before, they could not touch it at all.
- **Nights are Normal dark** (were Bright). **Distant gunshots and screams happen Often** (were Sometimes): they move real zombies around the map.
- **Zombies see and hear normally** (were "random between normal and poor"). Still no runners.
- **Survival:** hunger and thirst Normal (were Very Slow), food rots at Normal speed (was Slow), injuries Normal (were Low), bones can break, hits from behind hurt more (High, the game's default), gas pumps run dry (were infinite).
- **Power and water go off on day 120** (were about day 217 and 251).
- Unchanged: no zombie respawn, no hostile bandits, crew cannot die.
- Not checked in the game: that moving the shutoff day on a running save takes effect.

## Pack ammo button, and how ammo making works (1 Dec)

You asked for a button that packs ammo into cartons and then crates.

- **Empire menu (Numpad 0) > Base > "Pack ammo".** It goes through every box in the base and packs what Guns of Marz lets you pack by hand: loose rounds into boxes (20 a box for 5.56 and 7.62x51; 50, 25 or 10 for other calibres), 12 boxes into a carton, and 4 cartons into a crate. One press does it all, with no crafting time. The same rounds go in as come out.
- **It keeps 40 loose rounds of each calibre** (was 200, which meant most calibres never got a single box). "Top off mags" only uses loose rounds, so one gun's worth stays loose. The crew open boxes and crates themselves, so they need no loose stock.
- New boxes, cartons and crates go into the box that held the most of that ammo (after Numpad 3, your Ammo box). Anything short of a full box, carton or crate stays as it is.
- **It adds everything up across the whole base first**, so 15 rounds on each of ten shelves still make boxes, and boxes spread over many shelves make cartons and crates. Ammo in ammo cans you placed counts too. If the box that held the ammo is full, the new pack goes to any other box with room (before, one full shelf stopped that calibre and you had to pack the rest by hand).
- It leaves alone: what you carry, favourites, fridges and compost. Cars, bags you carry and boxes in unloaded areas are not in the base, so they are not counted.
- After a press the console and the screen say it per calibre, for example `556x45 1,240 rounds -> 1 crate, 2 cartons, 3 boxes, 14 loose`, and say plainly if a calibre had no room for more.
- To use packed ammo, take a crate from base storage and open it the normal way (right-click > Open): a crate gives 4 cartons, a carton gives 12 boxes, and a box gives the rounds.
- Console line: `[EmpireSortAll] pack ammo: ... made: box=N carton=N crate=N noRoom=N reserve=40`, then one line per calibre.

**Making your own ammo (Ammo Maker, already in the pack).** Read from Ammo Maker's own files (42.20 folder) and your save's settings on 1 Dec: defaults, primers off. Guns of Marz maps its rounds to Ammo Maker (`SWMG.556x45_Bullet` = 5.56x45mm NATO, `SWMG.762x51_Bullet` = 7.62x51mm NATO), so what you make loads in your guns.

- **The easy way is the crew.** The reloader (Mia) makes 5.56 every work day with no materials: 40 rounds per 10 work points (about 26 a day at skill 1 on a tier-1 bench, more as she levels). 7.62x51 needs her bench at tier 3. Crew Reloading Bench tiers: 1 Wood Workbench (Woodwork 2: 6 planks, 8 nails); 2 Steel Workbench (Woodwork 3, Metalworking 2: 4 scrap metal, 2 small sheet metal, 6 screws); 3 Steel Workbench plus a Reloading Press on it (Metalworking 3, Electricity 2: 2 small sheet metal, 2 electric wire, 6 screws; needs power). Each tier also gives x1.0 / x1.25 / x1.5 output.
- **A round by hand** = gunpowder grains + a casing + a bullet head. "Make 5.56x45mm NATO" (hammer) makes 1 from 50 grains; "Make 7.62x51mm NATO" takes 86 grains. "Produce ..." on a reloading press makes 10 at a time.
- **Gunpowder chain:**
  - Bird droppings: build a **Bird Feeder** (Woodwork 4: hammer, saw, 2 planks, 4 nails) in the base and put seeds or insects in it. From 5am to 9pm it turns them into droppings, about 1 per seed (1 per 20 g), the odd feather too. Droppings also turn up when foraging, and chicken or turkey dung counts the same.
  - "Dissolve Bird Excrement": 100 droppings + a cooking pot + 1.5 L water. Then "Extract Nitre": the pot + 2 filter paper + 2 ripped sheets = **20 nitre** (the pot comes back). Filter paper: "Make Filter Paper" from any paper (notebook, letters, brochures) with scissors or a sharp knife.
  - Or a **Nitre Bed** (Woodwork 4: hammer, saw, shovel, 4 planks, 4 branches, 4 nails): put animal dung in, after 7 days each turns into nitre: cow 0.8, pig 0.7, sheep or deer 0.5, rabbit or raccoon 0.3, nettles or comfrey 0.1.
  - "Make Charcoal Powder": 1 charcoal + mortar and pestle = 80 powder. "Extract Sulfur from Stones": 6 stones + an empty sack + hammer = 10 sulfur.
  - "Make Gunpowder": 15 nitre + 3 charcoal powder + 2 sulfur + mortar and pestle = a gunpowder jar 40 percent full (4 uses).
  - "Weigh Gunpowder Grains" on a Gunpowder Scale ("Make Gunpowder Scale": plank, 2 nails, 2 scrap metal, 6 jewelry chain pieces from "Recycle Jewelry Chain" on necklaces; hammer, saw): each use of gunpowder = 700 grains. One Make Gunpowder batch = 2,800 grains = 56 rounds of 5.56 or 32 of 7.62x51. One pot of droppings is about 75 rounds of 5.56.
  - Found jars of gunpowder work too (a full jar is 10 uses = 7,000 grains).
- **Bullet heads:** "Make Mold" (3 sandbags, 2 clay, plank, 2 nails; hammer, saw). "Make Mold Bullets": the mold + one bullet of that type as the pattern (kept) + 0.5 L water. Get the pattern from "Disassemble Ammo" on one round (pliers). "Make Bullets Rifle S" at a primitive furnace: prepared mold + a small piece of iron scrap + an empty ceramic crucible + tongs + charcoal = **100 small rifle heads (5.56)**; Rifle M = 50 heads (7.62x51). The mold comes back plain; prepare it again each cast.
- **Casings:** fired casings drop at your feet and last 7 days on the ground. A brass catcher in your inventory catches them: Improvised (burlap piece, 2 duct tape, wire; scissors or knife, pliers) catches some, Advanced (Metalworking 3: the improvised one, 2 small sheet metal, 4 screws, blowtorch) catches all. 9 in 10 are ready to reload; 1 in 10 comes out old and needs "Polish Casing" (polishing compound + toothbrush, grill brush or steel wool). New ones: brass sheet (2 recycled brass, Blacksmithing 1, primitive forge) makes 25 small rifle casings (5.56) or 15 medium (7.62x51) at an advanced forge.
- **Reloading press** (for "Produce ..."): forge 5 parts (base, die plate, die set, linkage, handle) from iron scrap or sheet metal with a ball-peen hammer, tongs, metalworking punch and charcoal, then "Make Reloading Press" with 10 screws, a can of paint, screwdriver, pliers and a paintbrush.
- Calibres you don't use: "Disassemble Ammo" with pliers gives a casing, a bullet head and grains per round.
- Not checked in the real game: the pack-ammo button, the bird feeder and nitre bed in your base, and the recipe names as they show in your crafting window.

- **The crew can still get packed ammo.** When the crew top-up finds only crates of a round, it opens one crate into 4 cartons and one carton into 12 boxes, in the same box, and hands her the boxes she needs.

## The narrowest tagged box fills first (1 Dec)

You said: "more specific niched defined storage should be prioritized over more general... so if we have ammo defined all ammo should first go into that ammo storage then the weapon general storage".

- **The rule:** when two boxes are tagged for the same kind, the one tagged for fewer kinds fills first. An Ammo box goes before an Ammo + gun mags box, which goes before an "All weapons" box. That holds even when the wider box is marked main. Between boxes with the same tags, main still goes first.
- **Numpad 3:** loot you carry home goes to the Ammo box. When it's full, the rest goes to the All weapons box, not a random shelf. Rounds already in the All weapons box move up to the Ammo box whenever it has room, and they stay there on the next press.
- **Reorganize the whole base:** works through the narrowest boxes first. Keeping a kind in one box still comes first: if a kind of round won't fit in the Ammo box as a whole, it goes whole into the All weapons box, and the smaller kinds fill the Ammo box.
- **Food:** a main fridge or freezer still takes fresh food before any shelf, as before. A main fridge now also beats a main food shelf, so perishables gather in the fridge.
- Not checked in the real game: your own armoury.

## Reorganize really puts the same items together now (1 Dec)

You said: "the reorganize whole base should literally put the same items together as much as possible right? but i swear its not doing that right now". You were right. Your console shows the last two runs: 1,641 items stuck the first time and 1,801 the second, with only 745 of 2,546 moves done.

- **Why it stopped short (1):** it weighed items without what is inside them. The game counts a bottle with its water, a bag with its contents and a gun with its loaded rounds. So the plan put items into boxes that the game then said were full, and those moves never happened.
- **Why it stopped short (2):** it gave up after 40 rounds. When two full boxes had to swap, it set one item on a free shelf only now and then, so a long chain of swaps ran out of rounds.
- **Now:** it weighs items the way the game does. Every move that waits for room starts again the moment that room opens up. When nothing can move, it sets one item down on a box with room to spare (an untagged one first) and carries on from there. It only stops when everything is placed or nothing at all can move.
- **The halo is honest:** "Base reorganized: N items moved, X of Y kinds in one box each" now counts a kind as together only when every copy really ended up in one box.
- Console line: `[EmpireSortAll] reorganize: ... moved=N stuck=N ... split=N apart=N parked=N attempts=N ticks=N`. `apart` is how many kinds still sit in more than one box.
- Not checked in the real game: a run on your 525-box base. It should take a few seconds longer than before, because it now finishes the job.

## Crafting from base storage no longer walks off or gives up (30 Nov, late night)

You said: "im crafting but then it just nothing happens", and a batch of 20 earbuds "takes 50 screw drivers into my inventory and makes my character walk somewhere". Both came from our pack working against Neat Crafting.

- **Why the craft gave up:** Neat Crafting moves each input into your inventory with the game's own move, and that move walks you to the box it sits in. Our pack showed Neat every shelf in the base, so Neat picked shelf copies and walked off to them. If the walk stopped (no path, another floor, a key press, or the game sped up past 2x), Neat dropped the whole craft a moment later. Your console shows exactly that: "Recovering abandoned batch".
- **Why 50 screwdrivers:** our fetch counted a kept tool once per craft in the batch.
- **Now:** when you press Craft, the quartermaster brings the materials from base storage into your inventory at once, with no walking: one screwdriver (or saw, or any tool the recipe keeps) per batch, and none if you already carry one. Until the batch ends, the craft window only sees what you carry and the boxes right beside you, so Neat has nothing to walk to. When the batch ends, base storage shows in the window again.
- The items you picked in the window are the ones fetched, and extra copies come in the kind you picked.
- The extra screwdrivers from earlier are still on you. Press **Numpad 3** at base and they go back on the shelves.
- Console lines: `craft QM: Neat batch of N '<recipe>', M item(s) fetched` when you press Craft, and `Neat batch ended` when it is done.
- Not checked in the real game: that the craft no longer walks, and that a batch of 20 finishes. Building through Neat Building is unchanged.

## One battery bank powers the whole base (30 Nov, late night)

You asked: "can you not just make the power bank power everything we defined as base?" Now it does. While any battery bank standing on a tile you painted as base is switched on and has charge, every tile painted as base gets power, on every floor you painted, however far it is from the bank. When no bank on the base is running, those tiles go back to normal.

- **How to use it:** put the bank in a room with a roof, on a tile painted as base. Batteries inside, panels outside, connect the panels, switch it on. The rest of the base follows within 10 in-game minutes.
- You no longer need "Connect this area to the Power Bank" for buildings inside the base.
- Only the bank's own building draws on the batteries. The rest of the base runs without using up charge.
- Tiles you have not painted (the yard ring, farm zones) are not included.
- Console lines: `[EmpireSolarBase] base power ON ...` and `... OFF ...`, one per change.
- Not checked in the real game: that the lights and fridges on the far side of the base come on.

## One solar battery bank for all your buildings (30 Nov, night)

You asked for one bank to power all three buildings. The solar mod (Plysken Solar Revolution) lets a bank power the building it stands in; adding another building that came with the map needed its setting "Allow connecting map buildings", which was off in your save. Our pack now turns it on each time the save loads.

- **How to use it:** keep the bank inside a room with a roof. Walk into each other building, right-click a wall or the floor, and pick **Connect this area to the Power Bank**. The mod joins it to the nearest bank within 20 tiles (and 8 floors). Do it once per building.
- Every connected building runs off the same batteries, so they drain faster: add batteries or panels to match.
- Panels still have to be outside under open sky, and within 20 tiles and 3 floors of the bank.
- A building more than 20 tiles from the bank cannot join it: it needs its own bank.
- One console line on load says the setting is on (`[EmpireSolar]`).
- Not checked in the real game: that the option shows on a map building and powers it.

## The KAT1 stops sinking into the ground (30 Nov, night)

You said Unstick lifts the truck and it sticks straight back into the ground. Your log shows it was the MAN KAT1: after each lift it dropped back below the ground (height 0.00, then -0.13 twice) and in gear it made 0 km/h at 2070 rpm.

- **The truck itself sinks.** KI5's KAT1 ships with only 14 cm of suspension travel for its weight, so loaded, the wheels bottom out and the body drops through the ground with no travel left to climb out. Unstick lifts it and the same springs put it straight back.
- **The cure was already in your pack, switched off.** KI5 General Fixes has a setting that gives the KAT1 longer, stiffer suspension so it climbs back out instead of staying sunk. It is off by default and off in your save. Our pack now turns it on each time the save loads. Nothing else about the truck changes.
- It takes effect when you next load the save. Then a KAT1 already sunk should rise onto its wheels by itself; if it doesn't, Unstick it once.
- One console line on load says the KAT1's suspension before and after (`[EmpireKat1]`).
- Not checked in the real game: that the truck now sits on its wheels and drives when loaded. The mod's author says the numbers make it usable, not perfect: its wheel size and spacing are still KI5's.

## Getting back in the truck after a trip (30 Nov, night)

You said you could not get in the truck after a trip. Your log shows the same thing after both trips home (18:53 and 19:43): each time you tried to get in, the truck knocked you back. No zombie was involved, and it never happened before the first trip. The game only lets a vehicle knock you back while it is moving, so the truck was still shoving after it landed. The trip set the truck's centre on the waypoint's saved truck spot but kept the heading it had where you left, and nothing checked its outline, so a long Tatra could land across the station wall or the compound fence.

- **It now lands clear.** When the truck has loaded, the trip reads its outline from the game and checks every tile for a wall, a fence it would straddle, a tree, water or another vehicle. If anything is in the way, it moves the truck to the nearest clear spot within 8 tiles before you are put in the seat. The halo then says "parked clear of a wall" (or of whatever was in the way). If no spot is clear, it stays and the halo points you to Unstick in the Empire menu.
- **Out of the seat and back in, the game's own way.** Before the jump you now get out as the game's own exit does: outside the door, standing pose. On arrival you are seated in the driver's seat as the game does after a load: inside the cab, seated pose. Before, you were seated at the door position, half in.
- Each arrival writes one console line with the truck's speed and whether its engine runs (`[EmpireWaypoints] ... at rest check`). If the problem comes back, that line shows whether the truck was moving.
- Not checked in the real game: that this was the cause, and that the game's outline test gives what the mock gives.

## The crew restock their own crates and find work when idle (30 Nov, night)

- Every in-game hour, a crew member working her trade gets the materials for her standing order carried from base storage (boxes, fridges, freezers, crew bins) into her ingredient crate. She gets enough for about three batches, never more than the crate holds.
- Nothing is taken from other workers' crates, the collection crate, compost bins, stoves, vehicles, bags, your inventory or your favourites. Milk lines are left alone.
- When her targets are met, or nothing in storage fits her recipes, she takes a base job (sorting, farming, fishing and so on) instead of standing at her bench. When her stock drops or materials arrive, she goes back to her bench on her own. Crew whose job you change yourself are never pulled back.
- New food and medicine lines now aim to keep 8 batches in stock instead of 4. Plans already running keep their numbers.
- Not checked in the real game: that items moved out of a fridge keep their freshness and count for her planner, and that a worker sent to a base job comes back to her bench cleanly.

## What you take out of a kept bag yourself stays out (30 Nov, night)

Your call: "if i manually take things out it takes it back into it... so now i can't take the mag out if i want another gun".

- **Drag something out of a kept bag into your inventory and it stays there.** That goes for a magazine too. It forgets its bag until you put it back in a kept bag yourself.
- **What the game takes out for you still goes back.** Crafting, building, eating, equipping or reloading takes a tool or mag out and queues its own action after it. Those items return to their bag as before, and ejected magazines still go to the pouch that holds that kind.
- **Not seen in play yet.** Check: drag a mag out of the pouch, wait 10 seconds, it should still be in your inventory.

## Hauled-out shelves look empty (30 Nov, night)

- **After "Haul this building into the truck", the shelves, fridges and crates it emptied now show empty.** The items moved, but the picture of a full shelf stayed, because the haul did not redraw it. It now does what the game does after a normal transfer. Only containers something was taken from are redrawn.

## Fast-forward works next to your crew (30 Nov, night)

Your call: fast-forward kept stopping at base, "even though it's my crew".

- **Your crew no longer costs you fast-forward.** NPC Crew already puts the speed back when only your own crew is close, but it refused whenever anything else stood within 10 tiles, on your floor or the one above or below, and said "Not safe to fast-forward - something is close." A zombie at the fence or in the basement was enough.
- **Now it stops only for what the game itself would stop for:** something that is not your crew within 7 tiles on your own floor. That is never looser than the game without a crew.
- **Still stops it:** zombies within 7 tiles on your floor, a survivor who has not joined your crew ("Fast-forward stops near survivors who are not in your crew"), a hostile bandit within 30 tiles, being in a car or aiming.
- **Not seen in play yet.** The console shows one `[EmpireFastFwd]` line at load.

## Rotten food waits for the compost bin, never the floor (30 Nov, night)

Your call: rotten food should go straight to the compost bin, not onto the floor beside the fridge.

- **Numpad 3 (the full tidy) moves rotten food into a compost bin** that takes it and has room. The 10-minute auto sort only puts away what you carry, so it leaves rot alone.
- **The bin now counts anywhere in the base or its yard.** Numpad 3 from inside the base sweeps the whole base rectangle on every floor, and now also the ground floor of the base yard (Empire menu "Base yard: N tiles"), for compost bins only. Before, a bin outside the base rectangle only counted when you stood within 12 tiles of it, which is why it only worked next to the bin. Away from the base the sort still reaches 12 tiles round you.
- **No bin in reach, or every bin full: the rot stays in its box** and goes to the bin on a later Numpad 3. It used to be dropped on the floor beside the box. A red halo says how many are waiting.
- **The sort never takes anything out of a compost bin.** The one exception was already there: a bin over its weight limit sheds the excess to another bin.

## Crew fields pick their own crop, and the harvest has a crate (30 Nov, night)

Your call: as hands off as possible, you have lots of seeds, food should go to the food storage, and the crew should get seeds to plant again by itself.

- **An empty crew field picks its own crop.** Every ten game minutes, a field with no crop gets the crop you have the most seeds of that can be sown this month. Seeds count loose and in packets (a packet is 5), in the crew's boxes, in what the farmer carries, and in your other Empire boxes within 45 tiles of the beacon. The hourly jobs pass then gives someone the farm job.
- **Seeds come back by themselves.** The crew mod's seed beds are on by default: the farmer leaves some plants to go to seed and puts the spare seeds in the produce crate, where she finds them next time.
- **When the season ends or the seeds run out, the field switches crop**, but only after the old crop's plants are harvested. It never sows something out of season.
- **A crop you pick is yours.** A field where you picked, changed or cleared the crop in the crew's Fields tab is never touched again.
- **The harvest goes to your food storage.** A crew base with no produce crate gets the Empire food box (fresh, dry or frozen food, or a fridge or freezer) nearest its fields, within 45 tiles of the beacon, with 5 kg free. With no food box in reach it takes the nearest Empire box. When that box is full it moves to the next one. A produce crate you set, move or clear is yours.
- **Seeds only in boxes the crew doesn't use?** The console says so. Empire menu > "Label my boxes for the crew" fixes it.
- **Off switch:** Empire menu > the "Crew farm auto" switch.
- **Not seen in play yet.** The `[EmpireCrewCrop]` lines in console.txt say each crop picked, each crate set and why a field was left alone.

## Unstick frees the trailer too (30 Nov)

- **Unstick now finds the vehicle you are standing at, trailer included.** It used the game's own "vehicle near you" pick, which only looks 4 tiles from a vehicle's centre and takes the first one it finds. Beside a hitched trailer that was the truck, and the bed of a long trailer reaches about 6 tiles from its centre. It now measures to the body, so the end of the trailer counts.
- **It frees the whole rig.** Use it on the truck or the trailer: it unhitches, levels and lifts both, then hitches the trailer again about a second later. If the hitch does not take, it says so; hitch it from the vehicle menu (V).
- **A vehicle sunk below the ground comes back up.** The old lift worked inside the floor the vehicle sat on, so a trailer that had sunk through the ground got pushed further down. It is now raised onto your floor first.
- **Haul names the truck.** Picking the trailer to haul into said "into the TrailerM127stake and its trailer". It now names the truck at the front and fills its trunk first.

## Crew beacon and crew stations use the base (30 Nov)

- **The beacon upgrade counts what is in your base.** NPC Crew only counted the materials on you. The "Needed to upgrade" list in the beacon window now counts you plus the base shelves (the same boxes the build quartermaster uses), so a line goes green when the base has it.
- **When the upgrade finishes, the quartermaster brings just what is missing.** It moves the shortfall from the shelves into your inventory and the crew mod pays as usual. A green halo says what came from the base. Cancel the job and nothing moves.
- **Workstation builds and upgrades work the same way**, since they use the same crew payment.
- **All or nothing.** If you and the base together are short on any line, nothing moves and the window says what is missing.

## Haul keeps the seats clear (30 Nov)

- **The haul and "Move the load" never put anything on a seat.** The game counts a seat holding more than a quarter of its room as taken, so a haul that spilled onto the seats locked you out of the driver's seat. Loot now goes into trunks, beds and cargo boxes (a toolbox) only, truck first and then the trailer. "Move the load" still empties the seats of the vehicle you move it out of, which is how you got back in tonight.
- **"Full" means full.** The haul takes 600 items per click. Tonight it said "9 left behind (truck and trailer full)" when it had only hit that limit. It now says "9 more on the next click".
- **A big building no longer stops the haul (1 Dec).** Twice in your last session "Haul building to truck" did nothing: the game's sort ran out of stack on a long list (a low-value item first, hundreds of good ones after). The haul now orders by value in one pass with no sort, so any size of building works, 600 items per click, best first.

## More vehicles: military and civilian (30 Nov, night)

Your call: "add more military vehicles and some civilian cars too". Nothing was ever cut for lag; the pack already had 12 KI5 vehicles. These 11 are KI5 too, so they use that DAMN Library (already in the pack) and KI5 General Fixes covers their containers. All were checked on the Steam API and their Workshop pages on 30 Nov; none has a 42.22.2 crash report.

| Vehicle | Mod id | Notes |
|---|---|---|
| ['74 AM General M151A2 MUTT](https://steamcommunity.com/sharedfiles/filedetails/?id=2785549133) | `74amgeneralM151A2` | Military jeep. Updated 3 Nov |
| ['97 ADI Bushmaster](https://steamcommunity.com/sharedfiles/filedetails/?id=2897390033) | `97bushmaster` | Armoured military truck. Rare: county barricades and hidden spots |
| ['62 Daimler Ferret](https://steamcommunity.com/sharedfiles/filedetails/?id=3787530735) | `62daimlerFerret` | Armoured scout car (the turret is for show) |
| ['84 Mercedes Benz W460](https://steamcommunity.com/sharedfiles/filedetails/?id=2805630347) | `84merc` | G-Wagen, civilian and military |
| ['86 Chevrolet CUCVs + M101A2](https://steamcommunity.com/sharedfiles/filedetails/?id=3428008364) | `86chevyCUCV` | Military pickups and Blazer, plus a trailer. Last updated before 42.21: watch for errors |
| ['87 Chevrolet Suburban](https://steamcommunity.com/sharedfiles/filedetails/?id=3196180339) | `87chevySuburban` | SUV, with a military variant |
| ['84 Jeep XJ Cherokee](https://steamcommunity.com/sharedfiles/filedetails/?id=3409287192) | `84jeepXJ` | SUV |
| ['82 Jeep J10](https://steamcommunity.com/sharedfiles/filedetails/?id=2886832257) | `82jeepJ10` | Pickup, police and ranger versions |
| ['89 Ford Bronco](https://steamcommunity.com/sharedfiles/filedetails/?id=2886833398) | `89fordBronco` | SUV |
| ['92 Jeep YJ Wrangler](https://steamcommunity.com/sharedfiles/filedetails/?id=3287727378) | `92jeepYJ` | Jeep. Leave its second mod id (`92jeepYJJP18`, the film-themed one) off |
| ['90 Ford F350 Ambulance](https://steamcommunity.com/sharedfiles/filedetails/?id=2952802178) | `90fordF350ambulance` | Ambulance |

- **Getting them:** close the game, run `.\tools\open-workshop-pages.ps1` on the PC and click Subscribe on each page it opens (it skips what you already have). When Steam has downloaded them, `.\tools\add-to-save.ps1` adds them to the running save, after the other KI5 cars.
- **Where they show up:** a map cell makes its cars the first time it loads, so the new ones appear in places you have not been yet, not in streets you already explored. They use KI5's own spawn lists (traffic jams, parking, about 1% each); whether Vehicle Military Zones also puts the military ones at army sites is not checked.
- **Left out, and why:** '84 LAV-300 (multiplayer and seat-loot bugs), '86 Oshkosh P19A (stale, overlaps the M911), Lock-Mart M577 (stale, wrong wheels), '49 Power Wagon (library errors on 42.22.2 in late-Nov comments), '91 Range Rover (library errors 5 Nov), '93 Ford F-Series (the 12 Nov update made cars invisible), '93 Suburban/Silverado and '86 E150 (56 MB each, not checked), Filibuster Rhymes' Used Cars (not built for SVU3 or Vanilla Vehicles Animated), '99 Crown Vic (stale), Tatra 815 (no 42.21 or 42.22 update yet; sinks when full). No B42 M113, Stryker, Bradley or LMTV mod exists yet.
- **Cost:** each KI5 vehicle mod adds a small check every frame. 23 should still be fine on your PC (not measured); if driving in a city ever stutters, the CUCV and Ferret are the first to drop.

## The crew gets its own ammo, gear in one click, tools go back in their bag (30 Nov, evening)

- **The crew reads Guns of Marz boxes and cartons.** Lucy ran dry because NPC Crew only knew vanilla ammo boxes: the 12 loose rounds she was handed were all she could count. Guns of Marz boxes and cartons (not crates) now count as their rounds, and a crew member opens them in her bag the way she opens vanilla boxes.
- **She tops herself up from the base.** Every ten game minutes, a crew member with a gun who is at the base or within 40 tiles of it, and is below half her Keep amount (60 rounds when you set none), takes ammo from the base boxes. She takes loose rounds first, then as few boxes as cover the gap. When there are only cartons, she opens one into 12 boxes in its crate. Mid-fight she only does this when her gun is empty. A halo says what she took. Favourites stay put.
- **Gear up the crew (Numpad 0 > Base)** replaces "Arm the crew". One click gives every crew member near the base a spare gun and ammo, the best spare armour for each body slot when it clearly beats what she wears, the biggest empty bag and a melee weapon. Foresters and farmers keep their work tool. Favourites and broken, wet or bloody pieces are never used, and anything she takes off goes back into the box.
- **The reloader makes Guns of Marz ammo.** 19 Guns of Marz calibres are added to the reloader's list, for rounds that exist in the game. Boxed and carton ammo now counts toward its standing orders, so it no longer crafts forever while your ammo sits in boxes.
- **Station upgrades use a base hammer.** Building or upgrading a crew station needed a hammer on you. A usable hammer in a base box now counts, and the quartermaster hands it to you when the build starts. Materials already came from the base.
- **F6 no longer opens the crew window.** Your mouse side button sends F6 for 3x speed, and NPC Crew's "Open the crew window" key was also F6. At game start that key moves to Home, or the first free key after it, and a halo says which. Change it in Options > Mods > NPC Crew.
- **Tools and mags go back into their bag.** Right-click a bag > "Empire: Keep this bag" (your tool bag, your mag pouch). The base sort already leaves a kept bag alone. Now anything you take out of a kept bag to use it goes back in about 4 seconds after you finish: a tool after building or crafting, a mag you ejected (it goes to the bag that holds that kind of mag). Things in your hands, on your belt, worn or favourited stay put. To take something out for good, drag it straight to a box, the floor or another bag.
- **The crew finds its own jobs.** Every game hour, a crew member relaxing at the base with no job gets one. Her own trade comes first, at a free bench of that trade (its crate is set up, up to three products planned, Auto on). Then come sorter, farmer, animal keeper, fisher, forester and water carrier, the best skill first, and each job gets one worker before any gets a second. Nobody is taken off a job, and anyone on a shift plan is left alone. "Best jobs" (Numpad 0 > Base) plans every job at once, shows the plan and its to-dos, and sets it on Apply (it replaced "Give the crew jobs" on 1 Dec). "Crew auto jobs: ON/OFF" turns the hourly pass off. It cannot build benches or draw zones and fields for you; the console says which one is missing (for example "build a reloading bench").
- **Orders and Job are one setting.** In NPC Crew the Orders tab and the Job tab set the same thing, so the last one pressed wins: Follow (and Stay, Guard) takes her off her job, and a new recruit starts on Follow. Her bench and crate stay hers. To put her back to work, press Best jobs (Empire menu > Base) and Apply, or Start on the Job tab; relaxing at the base, the hourly auto jobs pass does it for you.
- **A crew member standing in a corner** was NPC Crew's normal "relax" with no job. Without a chair, TV or bed nearby she just stands there. The hourly pass now gives her a job.

## Taking planks works, and the base reaches 40 tiles out (30 Nov, afternoon)

- **Take from Base storage works on big piles.** Taking planks threw a stack overflow. The game's own sort (`table.sort` in its `stdlib.lua`) is a recursive quicksort that runs out of stack on a long list where most items tie, such as thousands of planks of the same condition. Base storage and "Reorganize the whole base" now sort with their own loop-based sort, which cannot overflow.
- **Base storage and building reach 40 tiles past the base.** Within 40 tiles of the painted base (so out at an outer wall), building, crafting and repair use the base's boxes plus any crate within 16 tiles of you, and Numpad 2 opens Base storage. Inside the base nothing changes. Past 40 tiles a halo says "Come within 40 tiles of your base to open Base storage".
- **Only loaded boxes count from outside.** When you stand far out, parts of the base can unload. A box in an unloaded area is skipped rather than read, so nothing can be taken twice.

## Building works again (29 Nov, late night)

- **Builds no longer fail with everything in your inventory.** The quartermaster did bring the materials into your inventory, but the build also carries a list of boxes it may take from. Right before it paid, Neat Building refreshed its window, and our own hook on that refresh put the far base shelves back on the list. The game saw boxes too far away and cancelled the whole build ("consume failed"), every time, whatever was in your hands. While a build is being paid for, the base shelves now stay off that list, and the list is checked once more just before the game pays. The build window still counts base stock the rest of the time.
- **The haul fills the trailer too.** "Haul this building" only filled the truck itself. Your Oshkosh tractor holds about 40 on its own, so it said "truck full" with the trailer behind it empty. It now fills the truck's trunk, then the trailer, and the seats last, and says "and its trailer". Back home, the unload (getting out at the dock, or the Empire menu button) empties the trailer too. One limit is the game's own: any single vehicle box holds at most 1000, whatever the mod says.

## Cupboards close again, placed items stay put (29 Nov, night)

- **Cupboards, drawers and counters close when you stop using them.** The Workshop mod Open All Containers opens a box while the loot window shows it, but its "Auto close" option ships off (yours was off), so every box it opened stayed open. EmpireQoL now ticks that option at game start and saves it. It also closes a box you walked away from too fast for the mod to notice (the mod only looks at the 5x5 tiles around you, about once a second). Boxes already open in your save close the next time you walk past them. Two-tile wardrobes are closed by the mod itself as you pass.
- **No error spam placing two-tile furniture.** Tonight's console had 108 errors from the PlaceAnywhere mod while you placed the industrial fridges: when the second half hangs over a tile that does not exist it crashed every frame instead of saying "can't place here". It now just says no, like vanilla.
- **Items you placed with the Place cursor stay where you put them.** Numpad 3 no longer picks them up off the floor or tables. Items you drop (drag to the floor, right-click > Drop) are still picked up and filed, so "dump it and press 3" works as before. Items dropped out of a car door count as placed.

## Food store, melee locker, whole-base sort, crew beacon (29 Nov, late)

- **Make this room the food store (Numpad 0 > Base):** stand in the room with your fridges and press it. Every fridge and freezer on that floor of the building, and every box there tagged for food or drink, becomes a main (PRIMARY) home. The sort runs at once, and from then on every Numpad 3 pulls food out of the kitchen fridges and other food shelves into the store while it has room. Boxes there tagged for other things (survival, tools) are left alone.
- **Main boxes pull their category in.** Any box marked PRIMARY (right-click, the Storage overview, or the food store button) now gathers its category from the other boxes holding it, not only from untagged ones. Two main boxes never trade items, and a full main box leaves the rest where it is.
- **Gathering runs even when you come home loaded.** Pulling items into boxes you tagged or marked main now happens on every Numpad 3, loot on you or not (before, it waited for an empty-handed press). A deposit still never reshuffles the rest of the base.
- **Melee weapons go to the weapon locker:** every axe, crowbar, machete, large knife, sledgehammer, pickaxe, shovel, bat and bone club that hits harder than a hammer (fire axe 2.0, machete 3.0, crowbar 1.15). Swords, maces, spears and hunting knives already did. Hammers, wrenches, kitchen knives (0.7) and steel bars or pipes (building stock) keep their own homes.
- **The sort covers the whole base.** It stopped at 64 tiles across, and your base (two buildings) is 67, so part of the far building was never sorted. The limit is now 96, and if a base is ever wider the console says so.
- **Crew beacon build (fix 3):** the build now asks the game itself which nearby boxes it may take materials from, and leaves out the ones it refuses (the previous fix used a copy of the rule that missed one). The console names any box it left out.

## Builds, hauling, trip kit, junk, crew (29 Nov, night)

- **Builds work again (crew beacon, plank barricades, everything in the Build menu).** The build window kept a stale second copy of the materials you picked, and the game took the materials from that copy, so the hammering animation ran and nothing appeared. The build now takes the materials from what is actually within reach at the end of the animation (the quartermaster still brings anything missing from base storage onto you first).
- **Haul a building into the truck (away from base):** park within 12 tiles, stand in the house, right-click the ground > *Empire: Haul this building into the <truck>* (or Numpad 0 > Vehicle > Haul the building into it). Every worthwhile item from every room and floor goes straight into the trunk or bed, best first (guns, ammo, meds, food, tools); seats last; never the glove box. Clothing, junk, bags and rotten food stay. If the truck fills, the message says how many stayed behind. Back home the truck unload files it all.
- **Move one vehicle's load into another:** right-click a vehicle > *Empire: Move the load into the <other>* (or Numpad 0 > Vehicle > Move load to the other car).
- **Trip kit (OFF since 1 Dec):** it used to pack 1 bottle of water, 2 food, 2 bandages and painkillers from base storage when you left or got into a car. Off at your call ("i think we just dont have it"); it was also the half-second freeze on getting into a car at base (your console: 555 ms, all in the kit's pass over ~550 boxes and ~23,000 items). Auto-eat at base, if wanted, gets its own design.
- **Gun ammo top-up (OFF since 1 Dec, evening):** the automatic pass that packed spare mags and loose rounds for the guns in your hands and hotbar (at base, getting into a car, just after leaving) is off too, at your call ("ive always manually being doing it myself it fine... off"). The Empire menu's "Top off mags" button still fills your mags when you press it.
- **Junk clear-out (Base storage window):** *Delete N (worst first)* removes the picked row for good, rotten and most worn first; *Clear out all junk (N)* removes everything the game files as Junk (empty cans, scraps, toys). Both ask once: the first press says what will go, a second press within 4 seconds does it. Favourites, furniture and bags with something inside are never deleted.
- **Car-entry lag:** the console now watches the few seconds around getting into a car (the right-click or E press, the walk to the door, the climb in and the moment you sit down). If any frame in there takes over a tenth of a second, one or two `[EmpireCarLag]` lines say when it happened and how much of it was mod code and how much the game engine, so the next fix goes straight at it.
- **Stuck walking at the car door (1 Dec, late):** you said "my character just keeps doing the walking animation even when im right next to it". The game walks you to the exact door spot before the door opens, and that walk has no time limit: if anything keeps you off that spot (a crew member standing there, a crate, a bush, the car parked tight), you walk on the spot until you press a movement key. Now, if you stop getting closer for a second while within 2 tiles of the door, the walk ends and you open the door and climb in as normal. If you are stuck further away than that for 4 seconds, the walk stops and a red line says "Can't reach the car door: something is in the way". Each time, one `[EmpireCarDoor]` line in console.txt names the car, the seat, the distance and what stood at the door spot, so the real cause can be fixed too. Not seen in the game yet.
- **Lag hunt (1 Dec):** your 1 Dec console, measured: frame times do not get worse the longer you play (first and last minutes both ~60 FPS, 1% low ~31-37). The bad moments are tied to what you do: getting into a car at base (fixed above), floor building from base materials (1% low fell to 2-4 FPS for a few minutes), and nine 3-6 second freezes with nothing in the log near them. New console lines name the cause next time: `[EmpireEventTimer] EveryHours took N ms ... slowest: <file>` for any game-clock job over 50 ms, `[EmpireAutoChores] chore 'x' took N ms` for the base chores, and `[EmpireQoL] CraftFromBase: ... took N ms (N containers in its list)` for build-from-base calls over 100 ms.
- **The trailer travels with you:** hitch it, open Travel (Numpad 1) and leave *Take the <truck> and its trailer along* ticked. On arrival you are back in the driver's seat with the trailer hitched behind, everything still inside it. If the game was not ready to hitch it, it is parked right behind the truck and a message says so: press V beside the truck and attach it.
- **The sorter leaves your crew's work crates alone:** order crates, crafters' ingredient crates, the manure crate and anything set to "Never touch" are skipped by F9 and the base index. Intake, fish and yield crates and the category bins are sorted as before.
- **Label my boxes for the crew (Numpad 0 > Base):** stand inside your crew base area and press it. Every box you already tagged for the sorter gets the matching crew category, so the crew knows where things live. Pressing it again changes nothing.
- **Arm the crew with spare guns (Numpad 0 > Base):** every crew member near the base without a gun gets your weakest spare gun that has ammo at base (never a favourite, never your own gun type), up to 3 loaded mags and 60 rounds, and a Keep row so she tops that ammo up from your boxes herself.
- **Placing heavy furniture (industrial fridges and the like):** the game only places furniture from your own inventory, and it won't let a piece into your inventory once you'd go over 50 weight; a fridge alone is about 40-50. Now right-click the fridge wherever it sits in the loot window (a box, the truck, the floor) > *Place it (ignore weight)*: it goes straight into your hands and the normal place cursor opens. Select a whole stack to place them one after another (you walk slowly while holding them). Changed your mind: right-click it in your inventory > *Put it back*. Two-tile pieces bring their other half along. Picking up and placing furniture also needs no skill and no tools any more (no carpentry level, no hammer, wrench or screwdriver), and a lift never breaks the piece; scrapping and repairing are unchanged.

## Adding mods to a save you're already playing

The game keeps each save's own mod list in `Zomboid\Saves\<mode>\<save>\mods.txt`. Picking a preset only changes new games. With the game closed:

1. Subscribe on Steam and let Steam finish downloading. Use the Steam account the PC is signed in to: on 29 Nov the nine subscriptions first went to another account and nothing downloaded (the PC's `Steam\logs\workshop_log.txt` shows the subscription count Steam sees).
2. `.\tools\add-to-save.ps1 -DryRun` shows what the newest save is missing from `EmpirePlay`. Without `-DryRun` it adds those mods.
   - It only adds; nothing already in the save is removed.
   - New mods go in preset order, so the Empire mods still load last.
   - It backs up `mods.txt` first, to `mods.txt.bak-<date>`.
   - It skips any mod that isn't installed yet and names it.
   - Use `-Save <folder>` to pick another save.
3. Load the save. Mod sandbox options start at their defaults, and loot from new mods only shows up in areas you haven't loaded yet.

To undo, copy the backup over `mods.txt`. A mod that added items or built objects leaves them broken if it is removed later, so back the save up before removing anything.

## Not tested

Nothing here has been run in the real game: the preset has never been loaded, the auto-chores have only mock tests, and the mods marked TEST are plausible but unmeasured on 42.22.2. Expect to cut a few after the first sessions; the console log names the ones that throw.
