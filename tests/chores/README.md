# Lua mock tests (no game needed)

Pure-JS Lua VM (fengari) runs our Lua against mocked PZ globals. They check logic, not the real
engine, so they do not replace booting the game and pressing Numpad 9 (AutoTest).

```bash
npm i --no-save fengari   # once, anywhere on NODE_PATH, e.g. in this folder
bash tests/chores/run_all.sh   # every test below, from the repo root; non-zero exit on any failure
node runner.js ../../EmpireQoL/42/media/lua/client/13_AutoChores.lua chores_test.lua
# chore tests: argv[2] = 13_AutoChores.lua, argv[3] = the test, argv[4..] = SRC2, SRC3, ... (module under test, then extras)
node runner.js ../../EmpireQoL/42/media/lua/client/13_AutoChores.lua needs_test.lua ../../EmpireQoL/42/media/lua/client/14_AutoNeeds.lua
node runner.js ../../EmpireZones/42/media/lua/shared/EmpireZones_Core.lua zone_test.lua \
  "$(cat ../../EmpireQoL/42/media/lua/client/29_BaseRegistry.lua)"
```

- `chores_test.lua`: 13_AutoChores beat logic (chore registry and ordering, guards, cooldown,
  pack-full back-off, circuit breaker, Numpad 5 toggle and persistence, leave-base edge), and the bug hunt
  round 2 regressions: a stale park never unloads elsewhere; trips arm the arrival sort; held items
  (quartermaster fetches, grabs off base shelves via the transfer hook, held bags) are never re-sorted.
- `needs_test.lua` (14_AutoNeeds): thresholds, ranking, exclusions, portions, sealed cans, base stock, back-off.
- `farm_test.lua` (15_AutoFarm): farm-zone gating, harvest then water, water source choice, rain, reach, re-tend.
- `production_test.lua` (16_AutoProduction + the real `EmpireProd_Core.lua` and `EmpireSortAll_Config.lua`):
  node registry, feeding, collecting through the sorter's `sources`, node exclusion from the sorter.
- `restock_test.lua` (17_PreTripRestock): which guns, targets, nested bags, favourites, back-off, weight,
  base beat / vehicle boarding / just-left-base paths.
- `sorter_test.lua` (EmpireSortAll_Client): `carriedOnly`, `sources`, `noCarried`, `itemFilter`, `quiet`,
  the Materials split (building / leather & fabric / smithing; an old "Materials" box takes all three), a re-tagged box
  letting go of wrong items while you carry loot (with a mutation of the bug), items with no box staying put with a halo,
  capacity with the `freeOf` memo, category-count cache, no-opts behaviour against the unpatched sorter,
  `transferVehicle` returning the items that really left the truck (0 when no storage is in range), and
  "Reorganize the whole base" (`EmpireSortAll.reorganize`): two full shelves of mixed copies end one kind per box by
  setting a copy down on a free shelf (with a mutation without it), nothing lost when no room, tagged homes before the
  shelf holding most, cold boxes and the freezer fallback, favourites and rot kept, no-tag halo, splitting a kind too
  big for one box without going over cap, 200 moves a tick, a second press refused while it runs, 60 pairs of full
  shelves that must all swap through one free shelf (every kind ends together, the free shelf ends empty, with a mutation
  that never parks), and a bottle weighed with its water (with a mutation that weighs it empty). Section 16, narrow
  tags first: carried rounds go to the Ammo box before a main All weapons box, overflow goes to All weapons and not
  a shelf, rounds in the All weapons box move up and stay up, a main fridge still pulls food off a food shelf, and
  Reorganize fills the Ammo box first while a kind too big for it goes whole to All weapons (a mutation for each of
  narrowFirst, the pull, the consolidate anchor and the tier order). Section 17, pack ammo: 300 loose 5.56 keep 40 loose and make 13 boxes (one into a carton), 36 boxes of 7.62x51 become 3 cartons and 48 become a crate, stock split over many shelves (15 loose each, boxes 7+5+3) is summed base-wide, a whole base of loose + boxes + cartons ends as crates/cartons/boxes with the remainder loose, a full shelf hands the new packs to any box with room, rounds in placed ammo cans are packed, the per-calibre line is checked, no round lost or gained, a second press packs nothing, favourites and carried rounds untouched, no room anywhere puts every round back, an unknown type is skipped (mutations: no reserve, only the source box tried, placed cans skipped).
- `storagemenu_test.lua` (EmpireSortAll_Client): the world right-click "Empire Storage" menu, group tags (Medical its own row, Building & crafting with the three material kinds), tags that follow a moved box, one tag and PRIMARY for both halves of a two-tile shelf (and a shelf tagged on one half before). `Storage.homeFor` (1 Dec, for the crew's new things): the box tagged for the item's category first, an untagged box without one, never a fridge, never past a box's capacity, nil when nothing has room (46 checks).
- `overview_test.lua` (EmpireSortAll_Client + EmpireSortAll_Overview + Config): the Storage overview rows (order, kind, fill, PRIMARY,
  placed cans), retag buttons, highlight, and the no-home flow end to end (question names the nearest box that is not a fridge or
  PRIMARY, Yes tags it and re-sorts, No is remembered per set, no box gives a halo, auto sorts never ask, the window's own fix button).
- `empiremenu_test.lua` (21_EmpireMenu): every button, its enable rule and what it calls; the Base yard button (6 / 10 / 3 /
  off in place, the crew area re-synced, a failing re-sync caught); (1 Dec) Horde nights ON/OFF in place and Horde night:
  tonight (greyed while OFF, while a horde runs or on an MP client). (1 Dec, evening) The wide layout: wider than tall,
  the switch strip above four action columns, every button with a hover tip, red for Delete / Clear this room, switches
  lit green when on and dark when off, Base outline as one switch (also without EmpireZonesPaint.isShown), Easy aim and
  walls switches in place, Crew economy greyed until 75_CrewWork is in (mutations: no green, outline never hides,
  switches close the menu). Best jobs in place of "Give the crew jobs": lit with its tip and opening
  EmpireCrewPlanner.open when 80 is loaded, greyed with "isn't loaded" when not (3 more mutations).
- `waypoints_test.lua` (18_Waypoints): seed, save/update/cap, chase and re-entry guards, truck carry (world-delta transform with physics offsets, relative layout vs saved truck spot, seat re-entry, missing truck, trailer refusal; long trips through the vehicle database: out of the seat, row written with no square, out of the world, jump after STASH_TICKS, found by database id under a new runtime id, trailer rows, no-sqlId and failed-write fallbacks, level height in metres), which vehicle qualifies, Numpad 1 home/back, blocked-arrival search, right-click menu, world-map right-click, the landing outline (a wall, a straddled fence or a parked vehicle under the truck moves it to the nearest clear spot; none in reach leaves it and points at Unstick), the vanilla exit and seat steps (outside/Idle before the jump, inside/idle seat anim/OnEnterVehicle on arrival). Engine behaviour of the real teleport is NOT covered: read the `[EmpireWaypoints]` lines in console.txt after the first trip.
- `loothaul_test.lua` (53_LootHaul): haul a building into the truck value first (rotten food, clothes, junk, bags, held items, power boxes and worn bags left), floors, a refusing box, the 8-tile reach outside, which vehicle, moving a load, a hitched trailer, seats kept clear, the 600-a-click cap, and (1 Dec) a plank then 700 rounds through a copy of the game's quicksort with a depth guard (with a mutation showing the old sort overflows).
- `eventtimer_test.lua` (01_EventTimer): vehicle-event handlers added after it are timed and named, Remove still works,
  errors pass through, one line per slow firing, the enter->tick stall line, and (1 Dec) each firing kept for 03_CarLag.
  Lag hunt (1 Dec): the four game-clock events (EveryOneMinute/TenMinutes/Hours/Days) are timed too, with their own
  50 ms limit and at most one line per event per 10 s (the next line counts the ones held back); per-frame events are not.
  chores_test: a chore over 50 ms names itself, once per 10 s. mechanics_craft_test: a build-panel call over 100 ms
  names itself with its list size, once per 5 s. restock_test: the trip kit is off by default, and (1 Dec, evening) the whole gun restock too (module switch off; boarding does nothing).
- `carlag_test.lua` (03_CarLag + 01_EventTimer, 1 Dec): the car-entry lag probe. Wraps at OnGameStart around what mods
  left there (a perform override made after EmpireQoL loads is inside the wrapper); args, several return values with a nil
  hole and errors pass through unchanged; the car window opens on E (onEnter), a car right-click (not the joypad test pass),
  an enter action, or a slow key/menu handler, and never for a crew member; closes 4 s after perform or 8 s after the last
  opener (30 s cap); the worst frame lands in the right phase (walking up, enter animation, the perform tick, after); a big
  frame with little timed Lua is called engine-side, a slow perform is called Lua; prints only over 100 ms or one call
  over 30 ms (100 ms exactly and five 10 ms calls stay quiet), at most 2 lines, the second from 01_EventTimer; the at-once
  line for a slow right-click names the outermost call; no OnTick handler outside a window; a 12 s gap counts as a pause;
  the swap of the three registered ISVehicleMenu handlers is off by default (nothing swapped, fields untouched, a car
  right-click still opens the window); turned on, the Remove/Add swap, and no swap (field left alone) without Remove, when
  a mod repointed the field after load, or when the file is unknown; missing vanilla functions skipped. Ten mutations each
  break it (wrap at load, tick handler never removed, perform tick unmarked, every window reported, totals instead of one
  call, swap without the file check, errors swallowed, anyone's E press, swap on by default, nested calls counted twice). Not checked: the real
  game (whether Events.X.Remove/Add from Lua swaps a vanilla handler, what getFilenameOfClosure returns there).
- `cheats_test.lua` (50_Cheats): Numpad 4 / 6 and the right-click submenu open the vanilla item list and spawn-vehicle windows; one vehicle window at a time; a missing vanilla UI never throws.
- `houserules_test.lua` (77_HouseRules, 1 Dec): at game start a save that breaks King's no-respawn / no-new-zombies rules is fixed and saved once
  (ZombieMigrate off, RedistributeHours 0, population peak down to the start multiplier, Reactive Sound Events zombie and scream scenes off,
  Military Drop guards 0, respawn back to None, generator fuel 0.01 or 3.0 back to normal 1.0), values already fine (fuel already 1.0 included) are not rewritten (second start writes nothing, no toLua), a peak below the start
  is not raised, missing ReactiveSE / MilitaryDrop options are skipped, bare option names are found, an MP client does nothing, a throwing `set` is
  caught and counted, MetaEvent / gunfight scene untouched; the crew cap raised to 20 and never lowered; Ammo Maker's Primers option
  left as King set it, on or off (27 checks). Six mutations each break it: drop the "is it already fine" check (4 checks
  fail), drop the MP-client guard (MP check fails), drop the pcall around set (failure-count check fails), compare the peak with `>= 0` instead of
  `> start` (2 checks fail), drop the fuel rule (7 fail), compare fuel with `>= 0` so a fine 1.0 is rewritten (2 fail). The real option names (`ZombieConfig.` prefix or not) are only confirmed in game: read the `[EmpireHouseRules]` lines in console.txt.
- `zone_test.lua`: EmpireBases.getEmpireZoneBase cache and EmpireZones.version invalidation; the yard (30 Nov): the box
  grown by the yard with the painted box kept, inYard (6 out in, 7 out not, ground floor only), farm tiles cut out, worked
  out once per change, the 6 -> 10 -> 3 -> off cycle, a truck docking in the yard.
- `travelmenu_test.lua` (20_TravelMenu): the Travel window on top of 18_Waypoints (logic only; how it looks is judged in game).
- `basecache_test.lua` (31_BaseCache): what the base index counts (fridge freezers, basements within reach), the debounced
  rebuild, and that only transfers into or out of a base box mark it stale (not looting outside, bag to bag, or a parked truck).
  The 40-tile reach (30 Nov): `getNear` inside equals `get`; outside within reach it lists the live base boxes (basement
  included) and leaves out a box on an unloaded square; a build from outside is redone after 30 s, or at once when read from
  inside; past the reach it returns nil. Sliced rebuild (1 Dec): a stale read starts a background rebuild and returns the
  last complete index; it takes several ticks (work cap with a frozen clock, SLICE_MS with a moving one); readers see the
  old index until the swap; one OnTick handler while it runs and none when idle; one console line per rebuild; force,
  the first read and another base build in one go; a base change, a dead player (per tick and OnPlayerDeath) and a load
  mid-sweep throw it away; a box whose square unloads mid-sweep is left out with its items; `rebuildIfShort` (once per
  key per index, not right after a rebuild); `noteConsumed` with the box (also corrects a running rebuild that already
  read it); `containersHolding` (nil while stale); `warm` never builds in one go; a transfer during a rebuild leaves the
  new index stale. Review fixes (1 Dec, later): an excluded box (production node, crew job crate) is neither counted nor
  known, and `known` holds each box's item count when read; 200 of 400 boxes unloading at once cost no more per tick than
  a plain slice (it prints a `MEASURE` line in Lua VM instructions, counted with `debug.sethook`: about 19k against 22k;
  the old drop took 780k in one tick) and leave every count and box list exact; a box read, taken from, then unloaded
  comes off with what was left in it; a sweep the player walked out of mid-way is rebuilt on the next read from inside.
- `buildpanel_test.lua` (44_CraftFromBase + the real 31_BaseCache, 1 Dec): the build window gets only the base boxes
  holding an item a build recipe can use (item set read once from `getAllBuildableRecipes` / `getPossibleInputItems`).
  It prints a `MEASURE` line for a 550-box, 22,940-item stand-in of King's base: 550 boxes / 22,940 items before, 90 boxes
  / 6,740 items after. It also checks: every build item is still reachable; the craft window keeps every box; every box
  is kept while the index is stale; a box the index never saw is kept; a short build click rebuilds once in one go and
  fetches again; no second rebuild when the base really has none; Neat Building's listener refreshes never rebuild in one go.
  Mutations (21, all caught, copies kept outside the repo): swapping in after every slice, never removing the OnTick
  handler, rebuilding stale reads in one go, force in the background, no dead-player check, no OnPlayerDeath abort,
  no base-change check, no unloaded-box check, no reset on load, no per-key memo, transfers during a sweep not marking it
  stale, takes during a sweep not applied, containersHolding while stale, no build filter, dropping boxes the index never
  saw, filtering the craft window, no retry, retrying on listener refreshes, the fetch marking the index stale, first-pass
  takes counted twice after the rebuild, and no Base storage retry. Review fixes (1 Dec, later): a production node full of
  planks by you outside the base stays in the build window; a box filled without a transfer the index sees (Remove +
  AddItem) is in it from the next refresh with no rebuild, and stays. Nine more mutations, all caught: excluded boxes
  marked known, no size check in the filter, the filter's memo never rechecking, 13_Recovery or 60_CrewAmmo not marking
  the index stale, a drop counted as one unit, no prune phase, a take not lowering the box's count, and a sweep not
  noting that the player stepped outside.
- `recovery_test.lua` (EmpireNPC 13_Recovery, 1 Dec): a fallen survivor's kit goes into the nearest base box and the base
  index is marked stale (the move is not a transfer it sees); nothing moved, a death in the field, or the player's own
  death leave it alone; with no base index loaded the kit still goes back.
- `basestorage_test.lua` (52_BaseStorage + 19_FindItem): the Base storage window, and (30 Nov) taking 1 of 3000 planks
  against a copy of the game's quicksort with a depth guard (with a mutation showing the game's sort overflows on the same
  list, and a check that no `table.sort` is left), plus the 40-tile reach: opening near the base, listing and taking from
  live boxes only, the halo past the reach, and no live check inside the base. (1 Dec) A take that comes up short asks
  `rebuildIfShort` once and takes the rest from the rebuilt index's boxes, nearest first.
- `mechanics_craft_test.lua` (44_CraftFromBase + 46_M998PartCompat): build/craft container sources, the consume step, the
  M998 bridge, and (30 Nov) the reach: outside within 40 tiles the base boxes plus the crate beside you (with a mutation).
- `craftbatch_test.lua` (44_CraftFromBase with Neat Crafting's batch, 30 Nov): the Craft click fetches 20 earbuds and ONE
  screwdriver (none when one is in a bag; a kept pot something is poured from still counts per craft), the chosen copy and
  kind first (nothing extra when one is on you); from the click until Neat ends the batch every window sees only what is
  in reach (Neat's first step and later refreshes), then the base comes back with one line; clicks Neat refuses fetch
  nothing; Neat starting nothing or throwing leaves no hold; a batch stuck 5 min with nothing queued is let go, a moving
  one is not; the consume-time switch to automatic only when a chosen item is really off you and a quartermaster craft
  was recent (the 28 Nov ammo box). Mutations: no hold, keep counted per craft, the old rescue. Not checked: Neat's real
  walk and the game's re-pick after the list narrows.
- `finditem_test.lua` (19_FindItem): finds in a fridge's freezer and inside a bag in a crate; a find with no result stops
  re-tinting inventory windows; Numpad 2.
- `deleteitem_test.lua` (37_DeleteItem): deleting a spare never strips the worn item of the same kind; floor items leave the world.
- `vehiclecheck_test.lua` (42_VehicleCheck): the sheet, the weak-engine boost (trailer included), the drive log, seat moves
  (OnSwitchVehicleSeat, the waypoint re-seat), right-click and button.
- `crewarea_test.lua` (58_CrewBaseArea): the crew base area limit goes to the crew mod's maximum (75), saved with the game,
  never lowered, left alone on an MP client or without the crew mod.
- `zonepaint_test.lua` (EmpireZones_Paint + the real EmpireZones_Core): "Add to base here" on King's Riverside compound (closed yard, open yard with a smashed window, an open gate, the open world), and "Add rectangle to base" through the real right-click menu: corner 1 then FINISH, corners either way round, overlap counting only new tiles, 60 a side allowed and 61 refused, corners on two floors refused, cancel, the console line and the base registry sync.
- `crewautobase_test.lua` (59_CrewAutoBase + the real EmpireZones_Core): the crew base area drawn from the Empire base
  against a copy of NPC Crew's own area rules (limit, overlap, every piece joined to the beacon, 64 pieces): exact on
  King's layout, merged cells for a scattered base, a path from a beacon outside the base, islands left out, a refused
  piece, a hand-drawn area left alone, the menu button replacing it. 30 Nov: the 6-tile yard (ground floor, never over an
  Empire farm), King's split base (pieces joined by the yard or by short links, the console line saying how many tiles are
  joined), the area following the Empire base and the yard button, an area King changed or cleared left alone, a 30 Nov v1
  area adopted, the old area put back when NPC Crew takes none of the new one, a broken or missing crew mod.
- `crewfarm_test.lua` (65_CrewFarm + the real EmpireZones_Core and EmpireZones_Paint): Empire farm zones become NPC Crew
  fields against a copy of its field rules (75 tiles, 400 tiles, overlap, animal zones, 64 fields): one field for a small
  farm, a big one cut on a 20-tile grid that painting more never moves (kept fields keep their id), tiles past 75 counted,
  one line for a farm no beacon reaches, the nearest beacon (a farm moving to a new one), fields King drew, changed or
  deleted left alone, a refusal tried again, a ragged square, the farm painter (corners, finish, cancel, delete, too big),
  a broken or missing crew mod, MP off.
- `kingsbed_test.lua` (66_KingsBed): the bed King sleeps in becomes his (every tile, once per sleep), sleeping in another
  moves it, right-click My bed / Let the crew use this bed, NPC Crew's scan skips his beds (Base.Classify), a crew member
  given his bed by hand loses it and takes a free bed (Base.Resolve), chairs, the test pass, and a missing cell, ClearSpot
  or crew mod.
- `crewautofarm_test.lua` (67_CrewAutoFarm): crew fields pick their own crop and every crew base gets a produce crate,
  against a stand-in of NPC Crew 3.14.93.1's farm and storage calls: the in-season crop with the most seeds (packets x5,
  with and without NPC Crew's avail; Empire boxes counted, crew bins not twice, rotten, favourite and far seeds left out;
  seeds the farmer can reach first; ties by best month, then key), nothing in season (one line, an hour's wait), King's
  crop never changed (picked, changed or cleared), our field re-picked out of season or out of seeds but not while its
  plants grow, can't be read or the farmer still carries seeds, vegSeed passed on, a refusal reported, deleted fields
  forgotten; the produce crate on the food box nearest the field within 45 tiles with room (else the nearest box; nothing
  in reach: one line), moved when full or gone, King's crate (set, moved, cleared) never touched, a gone-removed crate
  replaced, an unloaded crate left, boxes with crew jobs skipped and NPC Crew's refusal respected; single player only,
  the start countdown and the 10-minute timer (nothing per frame), automatic mode and the toggle, no NPC Crew.
- `crewhandsoff_test.lua` (79_CrewHandsOff, with EmpireSortAll_Config): the crew's drop crates are role "drop" only
  while filing is on and only on a plain box (a crate King set on a fridge, tagged, PRIMARY or affinity box keeps its
  job: no drop or dung role, never filed from), a simulation of NPC Crew's hauler, our filing and the sorter over four
  rounds where no item revisits a box and nothing goes into a drop crate; filing by the sorter's rules (fridge, freezer,
  general box) with seeds, packets, a field's vegetable seed up to KEEP_VEG_SEED, intake feed of a base with animals,
  crew tools, buckets and carriers per kind up to their caps (knives only while butchering is live), care supplies across
  the collection and produce crate, standing-order outputs up to the target, favourites and rot kept; the manure crate
  never a source; one deposit-only run per pass for two crew bases, keepCache, the base index invalidated only when
  something moved, back-off on passes 1, 3, 7, 15, 27 and reset by a new item; one console line and status().filed;
  nothing outside the base, while busy, with auto off or an unloaded crate; the collection crate (empty plain box
  only: never a fridge, freezer, compost bin, tagged, PRIMARY, wardrobe, non-empty, labelled, kept-out, order, supply,
  parked or full box; full stays; gone moves on; no box: nothing set, one halo and console line; refusals; King's crate
  set, moved or cleared stays King's); the manure crate (empty plain box nearest the pen, never a compost bin, only with
  a zone of its own, King's kept, halo when none); keepers (this base's only, "all zones" exclusions and removals stay
  King's, none or away; a keeper who died, went to another base or stopped keeping is replaced, keepers King adds are
  remembered); pens shared with another crew base left alone (no keeper, trough or raking, status shared); trough roles
  (water, feed, barrel-nearest, at least one of each, never feed on water, King's changes kept, unloaded zones skipped),
  manure raking (on when unset, King's zone or base value kept, switched off by King stays off, slaughter never
  written, keeper feature off); the timer, MP guard, status shape, toggle, no NPC Crew, and neutral console words.
- `crewslaughter_test.lua` (86_CrewSlaughter, with 76_CrewEconomy; 2 Dec 2026): NPC Crew's slaughter switched on once a
  pen through its own setter (Lv.SetRule) in its window's order (killMax 10 for chickens, pigs and turkeys, killAge 0,
  then kill true), one console line a base, ModData of what was applied, nothing written on later passes; King's choice
  in NPC Crew's window kept for good (switched off, a count changed, rules set before this file, his own on, and none
  switched back on after the pen changes shape); a pen that changes shape (NPC Crew's "groupchanged" and its sweep)
  gets the switch again, a new pen is switched on; never a pen two bases reach, multiplayer, Hands off off, slaughter
  locked, animal keeping off, no NPC Crew; a switch refused half way finished next pass. A stand-in of NPC Crew's
  slaughter plan shows the protections hold with these rules (the last pair, chicks, calves, lambs and piglets, pregnant
  and nursing mothers, named animals, every milking cow and ewe, the breeding male; no big animal without a hook). The
  Hands off to-dos (no knife; no butcher hook, gone or unusable while a pig, cow or sheep is due; none for a far hook or
  nothing due) and the "Slaughter" line, also through 76's Hands off tab. 16 mutations, each caught.
- `crewfastfwd_test.lua` (68_CrewFastForward): NPC Crew's fast-forward danger box becomes the game's own (7 tiles, same
  floor) whether NPC Crew loads before or after us (at once, or at game start), NPC Crew's other settings untouched, a
  smaller box kept, one console line, and no error without NPC Crew. Not checked: NPC Crew's real scan with the new box.
- `crewammo_test.lua` (60_CrewAmmo): Guns of Marz boxes and cartons go into NPC Crew's own box tables in place (only when
  the items exist, no crates, vanilla rows untouched), and the at-base top-up from boxed ammo: the fewest boxes that cover
  the shortfall, her Keep row as the target, a carton opened into 12 boxes in its crate (which marks the base index stale, 1
  Dec: the boxes left in the crate are new to it), (1 Dec) a crate opened into 4 cartons and one of them into 12 boxes (a crate of another round left shut), the cooldown, and the skips
  (melee only, fighting, away, not yours, hand-over in flight, old body, stocked, multiplayer, favourites, a full bag).
- `crewgear_test.lua` (61_CrewGear): "Gear up the crew" gives every crew member near the base a spare gun (54's arm step), the
  best armour per slot when it clearly beats hers (1.2x and +10), the biggest empty bag and a solid melee weapon (foresters and
  farmers keep their work tool); favourites, broken, wet or bloody pieces are never used, nothing goes to two people, and what
  she takes off goes back into the box (mutations: favourite check, margin, empty-bag rule, wear-before-remove, used mark).
- `crewreloader_test.lua` (62_CrewReloader): Guns of Marz reloader lines only for rounds in the game, no duplicates on reload,
  no inputs (since 1 Dec: work lines paid by 75's work points; pistol and intermediate rifle tier 1, full-power rifle tier 3),
  PlanRowsMax / editor snapshot / plan lines see them, MP and no-Marz leave the list alone; standing-order stock counts boxes
  (x count), cartons (x12) and Guns of Marz crates (x4 cartons, only when the crate type exists), never double-counted
  (mutations).
- `crewjobs_test.lua` (63_CrewAutoJobs): "Give the crew jobs" and the hourly auto pass: the trade bench chain (her own trade
  first: a free bench, its crate, up to 3 plan lines, Auto, no cursor opened), then sorter, farmer, animal keeper, fisher,
  forester and water carrier by skill, one per job before any doubles, shift plans and busy crew skipped with the reason,
  the hourly pass only for crew relaxing at base, auto off, MP, NPC Crew refusals; a bench held only by someone's
  parked (old) trade is taken over through NPC Crew's ReleaseBench when no bench is free, never a bench in use
  (mutations). Since 1 Dec: assignOne (the Crew economy window's Assign) switches her profession through NPC Crew's
  SwitchTrade, then the same bench chain / base-job order, console lines and halo as the pass; every refusal is a reason
  (mid-craft, busy, outside a base, unknown job, unloaded, MP); with crew work days on, work lines come first (5.56 and
  7.62x51 first, with their keep targets; 7.62x51 only on a tier-3 bench), off gives the old lines. Since 2 Dec (King:
  jobs stay put): sections 1-16 run with food for 2 days (76's food days stand-in); section 17: with 41 days nobody
  relaxing is put on fishing or farming (click and hourly pass, one line "no job here needs more hands (food lasts 41
  days)"), days not known: the first fisher and farmer only, 2 days: a second fisher (3 mutations).
- `crewwork_test.lua` (75_CrewWork + 62_CrewReloader): crew work days. Work lines registered once (23 lines, 3 not in the
  game), daily work points = 10 x skill x wellbeing x bench with carry-over, the PickNext gate (rotation, hunger,
  material lines untouched, the plan put back even on a throw), tier 3 vs 1, Start capped by points, an old frozen job,
  OutputMult; on/off; skill growth from days worked, hourly wellbeing samples, nothing per frame; the one-time migration and
  the 20:00 report; crew deaths lower wellbeing for a week; MP / late load / fail-closed; every started batch handed to the
  crew economy books (76); openReport falls back to the console (mutations: no deduction, no rotation, no hunger gate,
  plan not restored, Produce not capped, running batch charged).
- `crewpipes_test.lua` (75_CrewWork + 62_CrewReloader; 1 Dec 2026): crew pipelines over base storage made of mock
  containers and items, with Ammo Maker's feeders, nitre beds and Electrolysis Setup played hour by hour. The lines and
  their inputs per batch (grains from Ammo Maker's data first), the Empire menu switch (OFF: the old from-nothing lines,
  nothing taken, a pipeline line refused by hand), makers taking inputs and booking them for 76, the fallback line and
  its status, "short of materials", the reloader's grains (loose, then can uses, credit kept), fired casings, primers;
  without Ammo Maker and on an MP client; the car salvage run and rare finds; junk broken down as a bonus with the
  never-list, keep counts, never-salvage boxes and salvage bins; paper and skill books; feeders and beds only with a
  sorter, farmer or animal keeper on duty, the seed reserve, insects by weight over the 10 kept; the nitre sources
  (fertilizer over the two bags kept, never from a never-salvage box; the manure crate read by its key outside the base,
  a composter giving only its dung; NPC Crew's raking switch and crate only read, the words when either is missing; the
  gunpowder trickle as the chemist's fallback); the smith's stations (furnace, forge, Forge, Advanced Forge, kiln by
  sprite, the scan cap); every short a maker hit kept for a day; screws, wire and car batteries; the window contract
  (chainStatus, wanted, lineInputs, recentFinds). The review of 1 Dec: the batch gate at TakeInputs (two chemists on 40
  nitre get one can, nitre King took within the hour, a job frozen while pipelines were off, a hand-started batch
  waits; nothing taken, made or charged); the powder chain hands-off (Scavenge Gunpowder offered with no line seeded,
  only with a reloader in the crew); the salvage allow-list (leather and protective clothing, radios, walkie-talkies,
  lights, melee weapons in the cooking / household / junk weapon categories, bags, mementos, modded and unlisted items
  and rare finds kept; pots, pop cans, headphones, T-shirts, jeans, wooden spoons broken down); filing (never a fridge
  listed first, never a full box, the sorter's home, nothing when there is no room, rare finds marked); one read a game
  hour whatever asks, a slow read on the console, never the sorter's King-following list; a 150 x 150 base on 4 floors
  finding its far furnace; shorts by group clearing once the part arrives or the setup has power; seeds, herbs and dung
  in a never-salvage box left alone and 10 nettles and comfrey kept; Primers read once a game. A 14-day run of a
  five-person crew (nothing built, 2 feeders, a well-run farm with a skilled and a new crew, Primers on) prints the
  balance numbers (docs/CREW-WORK.md) and the mechanic with 0 vs 30 junk a day (26 mutations, among them: switch
  ignored, inputs not taken, no fallback, the trickle gone, stations ignored, the base read every time, the fertilizer
  reserve and guard, the dung-only composter, insect reserve and weight, shorts forgotten or kept only 12 hours, the
  live gate never short, Scavenge Gunpowder not offered, metal junk by category, no kit check, protective clothing not
  kept, empty squares spending the station budget). 213 checks, about 45 s.
- `crewecon_test.lua` (76_CrewEconomy + 78_CrewEconomyUI, 84_CrewLedger): the Crew economy window's books and controls. Meals booked by
  item from the TellServerRemoved inside NPC Crew's eat calls (a refused meal, a removal outside a meal, an unseen item),
  drinks from bottle and tap; batches booked per trade and per worker; economy: food / water / materials in, goods out per
  trade, net per item, today and the 7-day average over days on the books, days of food left from base storage (food
  only); worker rows (job, bench tier, skill progress, points, wellbeing words, working / idle / unwell / away and why, 75's
  own status words for a scavenger, made today and in 7 days); totals and header; Assign calls 63's assignOne with her
  body; standing-order rows, add / move / keep / take out; a failing NPC Crew or 75 / 63 call gives a reason, never an
  error. The window: three tabs, a card per worker, a click selects her, the Assign / keep / Up / Add / Take out buttons,
  her rare finds, the chains-off Production view, the Stock table, the text-size button reopens on the same tab, data read
  only after a few game minutes and at least a second, or on a tab switch, and the selection kept; NPC Crew's squad read
  once a refresh or a click (fresh outside one); a failing 75 keep target still adds the line; no game named in 76 or
  78 (mutations: refused meal booked, unseen meal dropped, context left open, wrong average, brain instead of body, data
  read every frame, a tab switch showing stale data). Gathered goods (noteGathered) booked by base job and to the
  worker; no brain, a bad count or no item books nothing and throws nothing; a batch, meal or drink for an earlier day
  (81's settle) goes to that day, a day the books no longer keep or still to come books nothing.
- `crewcatchup_test.lua` (81_CrewCatchUp + 75_CrewWork, 62_CrewReloader, 76_CrewEconomy; 1 Dec 2026): a crew member's
  missed work days settled when the body is back at the base. The smith away days 2-4: 120 nails and 1.74 points carried,
  the same as working those days live, and the same skill; one console line, King's note, the window's words, the
  batches booked on their days. Pipelines: 5 sheet metal cut into 20 small sheets, then the fallback (15 scrap), "short
  of sheet metal". Needs at NPC Crew's rate (28.8 hunger, 48 thirst a day at NeedsRateMult 1, eats at 70): one meal and
  one drink over three days out of base storage and booked on day 4 (an away meal) and day 3 (the real 76 too); NPC
  Crew's own Rate.hunger and GetCritical read (2.4 an hour or eating at 40: two meals), not readable: nothing charged; no food: starving days
  earn nothing; no water spot: parched; a barrel drawn down 1.15 l then 0.85 l; NPC Crew's FoodRules (one not allowed,
  the soonest to spoil first). At most DAY_BATCHES a day; away 13 days: only days 7-13; the keep target. Never twice: a
  second stream-in, a reload after the settle, a reload and a lost body in the middle (the same totals), a day granted
  meanwhile left out, the window's peek grants nothing, 75's hourly pass first on the return day, a save from before
  the file; no body (away, or missing while King is in the base): nothing, and no brain asked for nil. A fisher and the
  hunter's fresh meat not settled, said so; the sorter's box; horde nights; no she / her in what King reads; a step a
  tick and a slow tick said (mutations: a granted day settled, no cap, batches not held to the points, not stamped
  first, settled days not marked paid, no meal, the needs rate hard-coded, 75's same-day stamp, the body not checked
  each tick, 75's peek granting). 67 checks.
- `crewawaywork_test.lua` (84_CrewAwayWork + 76_CrewEconomy; 2 Dec 2026): a forester's felling while King was away,
  settled when the forester is back at work. The rate (16 blows of 70 frames a 560-health tree, the walk, the log and
  bundle trips at NPC Crew's action times; 7 trees in a work hour with no rope), 6:00-22:00 and the 7-day cap, never
  twice (two looks, two stream-ins, a reload in the middle, King asleep at the base), rope from the bag then storage, a
  full / missing yard and no rope (logs where they fell), a partly loaded area, stumps, asleep, downed, rebuilt by
  presence, the job changed, two bases, the 24-hour wait, a multiplayer client, logs taken meanwhile, 76's books on the
  right days. Silent: trees fall by toppleTree() with no character, and no ChopBlow, WeaponHit, WeaponHitEffects or
  sounding setCondition is called (the source is checked too). The axe: the expected value of vanilla's per-blow
  damage-check dice (condition with the fraction carried between trees, head condition breaking the axe, sharpness making
  more blows), Axeman, NoGearWear, a break mid-tree (the tree keeps its lost health; a spare from the bag finishes it).
  102 checks, 21 mutations.
- `crewthirst_test.lua` (84_CrewThirst + 76_CrewEconomy; 2 Dec 2026): realistic water, 2 l a day, against a stand-in
  of NPC Crew's Needs, Routine (DrinkInInventory, DrinkFromInventory with DRINK_SIP and DRINK_FLOOR, DrinkAt with its
  vessel, well, tap and sink branches), Water and Base.SpotsCached. The numbers (166.7 a day, 0.012 l a point, 0.84 l
  at 70), the console line once, one wrapper a call, multiplayer installs nothing. The rise: 83.3 in 12 hours at
  NeedsRateMult 1 and 2.5 and NeedsFactor 0.6, off at 0, a follower who isn't recruited at NPC Crew's own 2.0, Rate put
  back (also when Update throws). The bag: 0.84 l over two bottles in NPC Crew's order with its floor left, one drink
  booked once in litres, a part when the bag runs dry (no loop), relaxing 0.48 l, a follower's own sip, points that
  expire after 1 s, DRINK_SIP put back when NPC Crew throws. A spot: a barrel, a barrel's last 0.3 l (25 points, then
  marked empty, no walk back), a running tap, a well, a sink plumbed to a barrel, a sink's leftover, a dry sink
  ("empty": nothing booked), BanditBrain.Get throwing or no body. The stock: barrels plus 75's bottle litres; pipe-flag
  fixtures, dirty and empty barrels left out; taps and wells endless; not read; needs off; a new base; counted at most
  every 5 s. The Hands off card (line, amber, red, nothing, taps, well, needs off, not read; after the food) and 76's
  economy water. 96 checks, 22 mutations (among them: NeedsRateMult or affinity not divided out, every follower at 2 l,
  NPC Crew's sip kept, one bottle a drink, the measured litres ignored, a running tap giving nothing, an empty source
  booked, 76 booking twice, taps counted as stored, pipe-flag fixtures or dirty water counted, the card at any days or
  never red, the console every game start).
- `crewui_test.lua` (78_CrewEconomyUI + 76_CrewEconomy, 63_CrewAutoJobs, npccrew_standin, 84_CrewLedger): the Crew
  economy window's layout. Every drawText / drawRect /
  drawRectBorder, button, box and the portrait recorded with its absolute rect, text measured as characters x a per-font
  width (Small 7, Medium 9, Large 12; heights 13 / 17 / 23). In 108 scenes (Small / Medium / Large x 800x600 / 1280x800 x
  six data sets: a believable base; 20 crew with 24-character names, 8 chains of 8 stages, numbers to 99999, 8 things to
  bring back and 10 rare finds with long names; no finds; chains off; chainStatus failing; no crew x the three tabs) plus
  89 more (scrolled to the end, the chains in view, the Raw filter, a long message, an away member, no skill, no
  wellbeing, the 3D portrait, the refusal's button, the Economy tab at 1920x1080 and its chains at 800x600): no text overlaps text or runs under a button, text stays inside its panel, everything
  stays inside the window, buttons don't overlap and their titles fit, no item id on screen, and each tab shows its parts:
  all five tiles with whole labels and the days of the good that runs out first; each crew card's name (12+ letters before
  "...") and status (26+ letters over two lines) and her whole trade word on the chip; the Keep and Have columns; only her
  order lines with the Add row right under them; on the Economy tab (2 Dec 2026, 84's rows from books seeded per data
  set) the Comes in free and Made at benches headings, the top line with how many were here, Food (all kinds) first,
  at most 8 goods before the fold line, each row's a day and stock right-aligned with today's count under them, each
  state in its colour and a surplus never red, each bar filled by its own good's flow, a stopped chain in view with its
  red reason and its button; a kind tag on every stock row; "steady" and "-" for still and
  empty cells; with no crew one grey message, no profile and no "click a card". One 3D model for every member and window,
  hidden on another tab and for an away member; each card's "Sleeps in" line (81's bed, long and amber) in the busy
  scenes; no chain read per frame; the hover tip stays inside its panel. Fonts
  10-15% wider (800x600, 1280x800) and a 2x font scale (1440x900, 1280x800, 800x600): the profile fits at every text
  size, a smaller one when needed and scrolling when not even Small fits, every box and button inside it and in view at
  some scroll position (the wheel and its bar scroll it, the wheel over a scrolling order list scrolls the list). The
  selected member leaving the crew (or a click on another) clears the picked line, the answer and the Keep box, so Set
  keep and Take out right after change nothing. The tab row's hint tip shows whole, on a few lines over the tab's
  content. A refresh opens one squad read and builds only the shown tab; a stock wheel notch words and measures no cell
  again. With
  CREWUI_DUMP as a 4th argument it prints the draw lists for `tools/dev/crewui_preview.py` (mutations, each caught by a
  probe of three scenes a tab and the crew cards at Small in 800x600: a hard-coded name width, no "..." cut, a bar
  scaled past its good's flow, a surplus shown red, a day's number or the stock left-aligned, today's count dropped,
  the list never folding and food as a whole not first (84), the top line wrapped mid-sentence, net colours swapped,
  days left when not running out, steps that never wrap, step names not cut, the tab row under the buttons, the name
  squeezed by the chip, the chip cut for the name, the card status on one line, the chip showing a chain stage, empty
  rows under her lines, the kind tag dropped). Section J, the Economy tab on demo data (8 crew, 7 here, day 40): the
  tab badge counts the stopped chains in red; the top line; the goods in order (food as a whole, each food, water, the
  rest), the fold line with Show and Show fewer; the labels and where each comes from; 76's meals as the food row's
  eaten (13 where the foods booked make 12); eggs drawing down with no days (one food never counts down), scrap 42
  days amber, bass building up green; a bench row keeping its own state with its material's line in red; what each
  bench takes; the stopped chains' red reasons and buttons, their answer on the tab, a drag tool closing the window;
  a good's detail (Back, who brings it in, You / other, where it goes, the keep lines, Set keep opening that member's
  order with the line picked, "Short of egg? Add an animal keeper." with Best jobs); King's case (20 crew, 9 here) and
  no crew; and at a 2x font scale the tab row clear of its buttons from 800 to 1920 wide (more mutations: the
  stopped reason not red, a detail without Back, Set keep on whoever was selected, Show doing nothing, the detail
  without who, the top line without how many were here, the food row eaten from the books (84), a bench row showing
  its material's state (84)).
- `crewledger_test.lua` (84_CrewLedger + 76_CrewEconomy; 2 Dec 2026): the Economy tab's books against a stand-in of
  NPC Crew's tables. Storage.MoveItem into the fish, yield, intake and dung crates (a hauler sorting, a crew bin,
  seeds, tools, vessels and a failed move book nothing; a crate's role asked once), Fishing.Deposit, Persistence.Consumed
  "holzplatz" (each kind in a bundle), Water.PourInto (drinks measured in the barrel; milk in litres),
  Livestock.NestCollect; all through 76's noteGathered (without it nothing is booked); a second wrap books nothing
  twice; multiplayer passes straight through; NPC Crew's own answers pass back unchanged. 76's noteJob decorated:
  scavenging lines booked as free, batches with materials by trade. The rows: each bar scaled to its own flow, the
  sinks, the states, the fold (food as a whole and the alarms kept, the biggest flows next, the order kept), a bench
  good's materials and its own state; under realistic hunger the Food row's meals by calories, its days from 76's
  foodDays, its bar in pieces, building up never red, and without 84_CrewHunger 76's meals. The daily count from 75's or 31's read (60 busiest goods), You / other (King
  hauling 50 logs, spoilage), a good's detail (who, where it goes, the keep that pauses a bench, what to add). The
  lifecycle: first day, no crew, no 76, King away 3 days, a reload, a good first seen today, logging stopped, water
  off, 400+ goods, multiplayer (mutations: a bar scaled to the largest good, a surplus shown red, days left on an
  unused good, a delivery booked twice, the food's days from the pieces and not foodDays, 76's meal count and not the
  calories).
- `crewplanner_test.lua` (80_CrewPlanner + 63_CrewAutoJobs, 76_CrewEconomy, 78_CrewEconomyUI; 75 stubbed): "Best jobs",
  340 checks. Bottom-up: with food under 3 days the free member and a levelled reloader both farm and the reloader rung
  waits for crew; with 30 days the reloader stays and the free member takes the forester rung. The ammo chain: one medic,
  smith and reloader; a gunpowder (grains) bottleneck gives a second medic, but not while the medics are short of nitre.
  Fit: each food job to the best at it, a Farmer by trade first (+2), a poor fisher who farms well farms; rows carry the
  skill ("Farming 7"). A forester levelled (strength 5) stays, at 2 moves, and moves for farming 9. Given by hand (the
  Crew economy window, NPC Crew's own window): seen and recorded, but Assign all still moves them and clears it; a row
  click keeps a member ("kept here", never applied) and a second click lets go; relaxing clears both. No doubling
  (scene 14, King 2 Dec 2026: "two on foresting... no need"): two foresters with food for 4 days, the second goes to
  food ("second one: food lasts 4 days") and Assign all moves only that one; logs short (75's build chain) keeps two
  foresters ("second one: logs run short"); logs fine with 30 days of food, the second keeps her job and nobody is sent
  fishing ("keeps their job: food lasts 30 days"); the top line's counts by area. Jobs stay put (scenes 15-16, King
  2 Dec 2026: "fisher had so many people go into it... even with 50 days of food left"): with 41 days no fisher or
  farmer is added, neither the second forester (a good fisher) nor a relaxing member nor over a poor fisher, nobody put
  on food when nobody holds it, Assign all prints "Ana: keeps their job: food lasts 41 days"; 2 days: food gets the
  relaxing member and the second forester; days not known: at most one more. A planned move (pending) made later only
  if a plan made then still wants it (Lucy, Forester -> Fisher planned at 4 days: dropped at 41 days with "stays
  Forester, the planned move to Fisher is not needed now (food lasts 41 days)", made while food is still short), and
  dropped by an Assign all whose plan keeps her (5 mutations). To-dos in chain order with
  who starts then: farm field (with the NPC Crew tool button from OPEN's third value), fishing zone, collection crate,
  forest area (no tile range made up), smithing bench, the furnace 75 says is missing (once), a thing to bring; two
  bases ordered by rung, not base. Assign all through assignOne: one halo, one console line each, the plan clean
  afterwards and the planner's own moves not "by hand"; a profession change (SwitchTrade) and a swap where the trade
  leaver goes first and the bench is handed over (ReleaseBench keeps the new reloader). The morning re-plan: nothing
  before 6:00, one move (the lowest rung) at the first hour from 6:00, none again that day, the next day one more but
  never the member given a job by hand, never a kept member, the kept one moved once let go, none when switched off.
  Away / outside the base and unwell members planned, marked "starts when back / well", pending, applied the next game
  hour once back. Following the player, on guard, told to stay and shift-plan members never planned or applied. Asleep
  in bed (81's bedtime stubbed): planned, "asleep until 6:00", pending, applied the first hour from 6:00. The preview
  (42 scenes: Small / Medium / Large x 1920x1080, 1280x800, 600x440, plus the game's 2x font at 1920x1080 and 1280x800,
  x a busy base with 12 long names, the to-do base, two members; the busy base also scrolled to the end): nothing
  overlaps, clips or leaves its panel, no heading alone at the bottom, every move one line; the head's counts by area
  (one line when a smaller font fits them) and its line under; lit move rows and quiet "No change" rows ("kept here",
  "Staying put", "On guard"); to-dos one line each and the Open button; "More below: 6 to-dos (click to show)" and a
  click on it or the head shows them; a row click keeps and lets go; Large text in the rows; no plan per frame (one
  after 3 s); the switch, Assign all (moved / start later) and Cancel. No she/her in 80's strings, MP off. With
  PLANNER_DUMP as a 5th argument it prints the draw lists for `tools/dev/crewui_preview.py --planner` (a font with
  "*2" is the 2x scale; a button's own colour is drawn). 39 mutations, each caught, and every scenario a mutation runs
  passes on the real source first (food after ammo, food never urgent, no bottleneck worker, skill ignored, no food
  re-pick, no profession bonus, levelled moved, the old hand lock back, a pin ignored, NPC Crew windows unseen, a second
  one before the need, logs short unseen, a second one's why gone, no to-dos, no station to-dos, to-dos unsorted, apply
  faked, no bench hand-over, morning moves all, morning moves the one given by hand, away unmarked, pending never
  retried, kept planned, Stay as free, a sleeper moved at once, a sleeper's row unmarked, plan every frame, a heading
  alone at the bottom, a row click that keeps nobody, no counts by area, chips that never wrap, chips on two lines
  before the smaller font, unchanged rows lit, no "more below" line, to-dos not fitted to one line). Scene T: a
  forest-area to-do carries 63's tool (OPEN's third value) and its Open button starts NPC Crew's forest cursor for that
  site with the player (2 mutations: a bare-function-only Open, a to-do that drops its tool). Scene 13 (1 Dec 2026): a
  member asleep on 81's night plan (schedule on, in NPC Crew's routine) keeps their day job in the plan and is neither
  "kept on a shift plan" nor "given by hand" (2 mutations: 80's keptWhy hook gone, jobName's sleeper line gone).
- `crewsleep_test.lua` (81_CrewSleep + 63_CrewAutoJobs, 66_KingsBed; NPC Crew stand-in with 3.14.93's Schedule /
  Squad / Base / Zones / Interact / Production signatures): sleep at night on NPC Crew's own shift plan and a crew bed
  each. Night: from 22:00 a member on Auto gets the plan on (SetType to Sleep only where the hour is not Sleep, then
  SetEnabled), goes to bed on their claimed bed, at 6:00 the shift wake fires and 81 switches the plan off, the order
  and Auto come back, one console line each; no second switch-on that night; a member King switched off stays off. The
  bench worker 63 marked "done for today" gets "going to bed" from busyWhy at 22:00 (63's hourly pass runs first) and
  keeps the bench, and its move record survives the night. King's own plan (enabled by him, or his blocks) is never
  touched; companions and guards off a plan are left out. Beds: one each, never two in one bed, never King's (66's
  mark), crew quarters first, a hand-set bed kept and shown "(given by hand)", a bed someone is lying in not given out.
  Changes: a bed picked up (the old scan skipped), King sleeping in a crew bed, a member dying or joining, a claim in
  another base, an away member (no plan, not counted, bed kept). The Beds line per base ("Base 1: Beds: 1 of 3 crew
  have a bed. Build or bring 2 more beds.") with its Crew quarters button; the card line ("average bed, crew
  quarters"). The Work areas kind: draw (NPC Crew's zone tool, 81's kind and name), list, who sleeps there, delete.
  Load checks: installs once (8 area kinds), no she/her, MP off. 8 mutations, each caught (63's bedtime line, 63's
  sleeper line in tradePass, two in one bed, King's bed given, a picked-up bed given, the morning switch-off skipped,
  King's plan taken over, Auto not restored).
- `homebags_test.lua` (64_HomeBags + 13_AutoChores): what you take out of a kept bag goes back after two idle looks (not during
  a timed action, not from your hands, belt, worn or favourites), an ejected mag goes to the pouch holding that kind, a kept bag
  inside a plain backpack, a bag you moved it to on purpose makes it forget, full or refusing bags, the bag off you, the 2 s
  throttle, a failed add loses nothing, MP off, and the auto sort skipping what is waiting (mutations: grace, busy, forget, mag type).
  Since 30 Nov night also: a transfer you make yourself into your inventory (no other kind of action queued after it) keeps the
  item out, a mag too and several at once; a transfer queued for a craft still returns; dragging into a kept bag marks nothing;
  put back by hand it is remembered again; an unreadable queue counts as the game's move; the transfer hook goes in once.
- `crewrestock_test.lua` (69_CrewRestock + 63_CrewAutoJobs): a trade worker below her stock target gets up to 3 batches of
  inputs carried from base storage into her crate (never from other crates, compost, stoves, vehicles, bags, the player or
  favourites; stops when the crate is full or at 40 items); idle workers ("done"/"nomats") go to a base job and come back
  when there is work; crew the player moved are never pulled back. Since 1 Dec: a work line (no inputs) is never restocked,
  "too hungry" keeps her at her bench. Since 2 Dec (King: jobs stay put; sections run with food for 2 days): "points
  spent" (75's workdone) and work days off keep her at her bench (never a base job, one console line why); "done",
  "nomats" and "short of materials" lend her to a base job only while the base is short (food under 7 days), with 41
  days she stays ("no job here needs more hands (food lasts 41 days)"); a borrowed worker keeps fishing at 10 days (no
  bouncing) and goes back at 41 ("back to science (food lasts 41 days, nobody more is needed on food)"), also from a
  fishing spot past the base area's edge (BeaconRegistry.Sites by her record's key) and from an old workdone record
  (section 11, 6 mutations).
- `crewtools_test.lua` (69_CrewRestock's tools() + 63_CrewAutoJobs): a forester with no axe gets the nearest usable one
  from an Empire box on the hourly pass (and a spade with a planting area, never with a clearing only), one of each, one
  console line each, no halo; never from the NEVER list (ingredient crates, dung, order and bench crates, compost, stoves,
  troughs, the player, bags, another crew member's bag, outside the base, favourites), never a broken or worn-out tool;
  nothing when an axe is in a crew bin, the collection crate, the bag, the hand or the melee slot; the fisher's rod by
  NPC Crew's rod test (never the broken stub, rod condition 0) and not when the fish crate has one; the farmer only for
  "no bucket" / "no cutting tool" (no drinking water, no milk bucket); right after assignOne gives a job; MP, the bag
  gate, a full bag, crew away / not yours / in a car do nothing; move refused or throwing loses nothing. Since 1 Dec:
  rope for the wood yard as many as 82 asks for (nearest box first, one `[EmpireWoodYard]` line naming the boxes, never past
  3/4 of the carry limit, none while NPC Crew's own store can tie a bundle, 82 told when there is none). 34 mutations.
- `woodyard_test.lua` (82_CrewWoodYard, 76_CrewEconomy as SRC2): an NPC Crew forester stand-in walks forestMainInner one
  action per pass. King's case: a Clear trees area of 20 wild trees by the lake, a wood yard at the base: every wild tree
  felled, a carry spell at 16 loose logs (no felling during it), the finished area remembered, 10 bundles in the yard, no
  log in the collection crate, twigs and branches by NPC Crew's pick-up rules, nothing planted (sapling and spade in the
  bag), a planted tree left standing. Also: no wood yard (logs stay, the note, a yard drawn later), no rope (nothing
  carried, nothing to the collection crate, said once, the notes and the Hands off card), a full yard, two foresters, an
  unloaded part, a reload mid-haul, an area King deletes, a forester with a planting area, no axe, rope running out
  mid-spell, MP, scan cost. 13 mutations. Not checked: NPC Crew's real job against the wraps (walking, claims, timing).
- `kat1_test.lua` (70_Kat1Suspension): KI5 General Fixes' MAN KAT1 anti-sinking patch runs at world load though its
  sandbox option is off in the save, whichever file hears the event first, patched once and never stacked, one console
  line with the suspension before and after; nothing without KI5 General Fixes or without the KAT1, a failing patch
  reported. The KI5GF mock follows its ki5gf_kat1_suspension.lua. Not checked: the truck's real physics.
- `solarconnect_test.lua` (71_SolarMapBuildings): Plysken Solar Revolution's "Allow connecting map buildings" is on
  after world load and again at game start (a rebuilt SandboxVars), the mod's other settings untouched, one console line,
  left alone on a multiplayer client, quiet without the mod. Not checked: the mod's real Connect this area action.
- `crewaway_test.lua` (72_CrewAwayWatch): NPC Crew's roster "away" test replayed read-only (CacheLightB merged with HiddenB, Cache
  identity check, someone else's crew ignored); one `[EmpireCrewAway]` line per change (went away with post, distance, loaded,
  in base; came back with time away), one "still missing" line after 3 checks at a loaded post in base; quiet without NPC
  Crew, on a client, or with a throwing cache. Not checked: that entry.post is filled on the real save.
- `crewpresence_test.lua` (82_CrewPresence, SRC2 = 76 for its hook line): with King in the base, a member missing 30 s at a
  loaded post inside the base and over 25 tiles away is rebuilt through NPC Crew's BeginRestore (old id parked first, one
  line with name, post, distance), two a pass, five tries then one give-up line; left alone near (NPC Crew's own sweep),
  outside the base, unloaded, follower, loot run, downed, taken at save, dismissed, not mine, riding, pending, warmup,
  King outside, multiplayer; the 30 s start again after King leaves. Bring here: a worker set to follow goes back to the
  job through SetAuto / ApplyOrder / SetOrder (Stay, no cursor) / SendHome once in a crew base and 20 s on, a Follow by
  hand or another order keeps them as ordered, a rebuild by Bring here notes nothing, the note survives a reload. New
  recruits (after this file came in) sent to relax after half an hour in a crew base, once; Follow by hand, any order,
  out of the base or asleep handled. The window row: words and Give a job / Back to work buttons, 76's own bench step,
  downed, workers and out-of-range rows untouched; no she or her. 13 mutations. Not checked: the real engine's rebuild.
- `solarbase_test.lua` (73_SolarBase): a running battery bank on a painted base tile puts a generator position on every
  painted base tile (both floors, far pieces, not farm or outside tiles, never a square holding a generator); one ON line,
  no duplicates on later passes; bank stopped -> exactly our positions removed (engine and fuel-generator positions kept),
  one OFF line; unloaded tiles wait and fill in, unloaded bank -> nothing changes, removal survives a reload (ModData),
  un-painted tiles go back; quiet on a client, without Empire Zones, or on a throwing world. Not checked: real lights.
- `hordenight_test.lua` (74_HordeNight, 1 Dec): horde nights made only of zombies already on the map, pulled by a moving
  world sound: the first horde 4-6 days out at 16:00 (never tonight), set off at 16:00 with the red halo, the player's line
  and the console line, 220 tiles out and 12 tiles outside the base edge at 23:00 (north and a diagonal), even steps, one
  "close" warning an hour out, the arrival and hour-later counts (dead, NPC Crew and far zombies left out), held at the wall
  until 02:00 then the next horde 4-6 days later; never the same direction twice; radius 80 + 15 a horde, capped at 200; a
  reload mid-horde with skipped ticks still arrives on time; no base skipped and rescheduled (the registered Main base as
  fallback); a missing, dead or far player; OFF stops at once and ON schedules 4-6 days out; "tonight" before 16:00, at
  18:00 and after 21:00; nothing on an MP client; a throwing or missing addSound, cell and clock caught; the source greps
  clean of every zombie-spawning call and the sandbox. Mutations: a lure that does not move, a pick that ignores the last
  direction, a fixed step. Not checked: how far unloaded zombies really walk, how they group, whether they break walls.
- `keyclash_test.lua` (22_KeyClash): Proximity Inventory and engine keys moved off the Empire numpad, and (30 Nov) NPC Crew's
  "Open the crew window" moved off F6 when it shares a key with a game binding (Fast Forward x3 on King's mouse side button).
- `unstick_test.lua` (41_VehicleUnstick): picks the nearest body (a long trailer's bed counts), frees the whole rig (unhitch,
  level and lift both, hitch again once settled), raises a vehicle sunk below the floor, refusals, the right-click row.
- `trailerplace_test.lua` (33_TrailerPlace, with 18 and 41 loaded; 1 Dec 2026): the outline (41's body box plus half a tile,
  x across, z along) at all four headings; red for a wall, furniture, a tree, a wall or fence through the outline, another
  vehicle, no floor, your own tile, another floor; the trailer's own tiles free; 20 tiles fine, 21 too far; hitched, zombies,
  multiplayer and seated refused (greyed row, no mode); the build-ghost flow (green / red / white hitch tile, the tip, the
  opening click ignored, a click on red refused with the mode kept, R turns it, a good click moves it to the snapped tile centre
  at the heading read back from the engine, then 41's settle at that heading, then one settle log after 60 ticks); a reversed
  yaw corrected; Esc, right-click (its menu hidden), a ghost dropped without deactivate and a hitch while placing all leave no
  tip, drawing or OnTick; tiles re-checked only on a new square or turn; nothing per tick outside the mode. Mutations: no
  margin, the trailer counted as an obstacle, no range limit, no per-square cache, heading not read back, hitched not refused.
- `furniture_test.lua` (43_FurnitureClear): pick up / remove furniture, clear a room. (1 Dec) Remove these stairs: offered on a step outdoors, all three steps of a north flight go by the game's layout, a west flight clicked on its bottom step goes while the next flight stays, buildUtil.getStairObjects is used when present (top floor tile too), a failing buildUtil falls back (mutations: reversed layout, no menu entry, buildUtil ignored).
- `roofplumbing_test.lua` (40_RoofPlumbing): 42.22 collectors (IsWaterCollector tile) are found, no modData is created on
  objects, tanks drain by what lands and keep their water type, the tank list is cached for a game hour, removed sinks drop out.
- `enginestart_test.lua` (EmpireLoot): the auto engine start only starts what vanilla would (key, ignition, hotwire, easy use,
  working engine, charged battery).
- `stockpiles_test.lua`: EmpireStockpiles against the real vanilla ProceduralDistributions and Distributions (rolls, home weights, port room aliases, idempotence). Needs the vanilla files: `VANILLA_ITEMS=<42.22.2>/media/lua/server/Items bash tests/chores/run_all.sh`.
