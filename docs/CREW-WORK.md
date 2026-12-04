# Crew work days, crew pipelines and the Crew economy window (built 1 Dec 2026)

King, 1 Dec 2026: "i still feel like the crew things are kinda shit... like they use matierla to craft things instead
of finding things... like make them basically stable source of income for certain things like maybe each has 'energy'
based on how good they are and how well they are treated so like if they have good food and emotion and also depends on
their skill levels which each energy can be spent on getting things like beef for hunters or ammo for reloaders per day
type shit... like they work and just gather and get those things instead of just being a crafting transform type
things... basically they get the base space and food and whatever else they need and they work"

Then: "we want them to keep crafting 5.56 and 7.62 51s", "yes build out the whole new crew things", and for the window:
"make sure we have good UI too almost like a economy game like show me what input im putting like what food consuming
and shit and what output im getting and make sure the central UI allows me to control each and the economy well liek
just directly who is doing what job and see their stats and conditions and also assign them and see how much they
produce and what they produce".

Later the same day King asked for real supply chains (the crew pipelines below), and: "we have so much steel sheet but
a lot of crafting need small version of it... how do we do it?"

That evening, on the pace: "i think we dont need ammo crafting to be super fast... like we want realistic... in
apocalypse ammo is prbably hard to craft anyways... but also we can't have just seeds funneling th whole thing... maybe
i think priority then is bird hosue for slow ammo to get it started but mainly a animal farm so droppings happen", "yes
this is good.. .realistic and fun challenging", and on power: "for fuel thats why we have solar panels which is also a
big project since we need a lot of pannels and batteries... which is a lot of scrap...". See "How fast, and why".

Files: `EmpireQoL/.../client/75_CrewWork.lua` (work days and pipelines), `76_CrewEconomy.lua` (the window and its
books), `62_CrewReloader.lua` (the reloader's lines), `63_CrewAutoJobs.lua` (work lines first, one-worker assign),
`69_CrewRestock.lua` (no restock for a work line), `21_EmpireMenu.lua` (the "Crew pipelines" switch),
`77_HouseRules.lua` (crew cap 20). Tests: `tests/chores/crewpipes_test.lua`, `crewwork_test.lua`,
`crewecon_test.lua`, `crewreloader_test.lua`, `crewjobs_test.lua`, `crewrestock_test.lua`, `houserules_test.lua`,
`empiremenu_test.lua`.

## Contract

What the Crew economy window reads from 75_CrewWork. All of it is in `EmpireCrewWork`.

```
EmpireCrewWork.pipelinesOn() -> boolean
EmpireCrewWork.chainStatus(player) -> array of chains, or nil when pipelines are off
  chain = { key = "ammo", label = "Ammunition", stages = { stage, ... }, bottleneck = <stage key or nil>,
            advice = "one plain sentence or nil" }
  stage = { key = "nitre", label = "Nitre", kind = "good" | "work" | "station" | "loot",
            stock = number or nil, madePerDay = number, usedPerDay = number,   -- 7-day averages from 75's own ledger
            workers = { "Lucy", ... }, stations = { label = "Bird feeder", count = 2 } or nil,
            short = "plain reason" or nil }
EmpireCrewWork.lineInputs(lineName) -> array of { item = "Base.X", n = number, label = "planks" }
                                       ({} for a from-nothing line, and {} while pipelines are off)
EmpireCrewWork.wanted(player) -> up to 8, most urgent first:
  { label = "Cookware", examples = "pots, pans, kettles", feeds = "Scrap metal -> bullet heads", urgency = 0..1 }
EmpireCrewWork.recentFinds(player) -> the last 10 rare finds, newest first, {} when none:
  { worker = "Lucy", label = "Car battery", day = <game day>, trade = "mechanic" }
```

The 9 chains, in this order: Nitre, Gunpowder, Ammunition, Primers (only while Ammo Maker's Primers option is on),
Salvage, Paper, Building materials, Metal, Medicine. A chain has at most 12 stages: the Crew economy window shows 12
(`LIMITS.STAGES` in 76), so the nitre sources are a chain of their own.

Also there: `setPipelines(bool)` and `togglePipelines(player)` (the Empire menu switch). Every older field that 76 and
63 use works as before.

Details the coordinator's version did not fix:
- **Which base.** `chainStatus` and `wanted` read the base with the most storage containers in this hour's scan. The
  `player` argument is accepted and not used.
- **stock.** `nil` on a station stage. On "Spare seeds" it counts seeds above each crop's sowing reserve. On a loot stage
  it counts the junk of that kind in base storage.
- **short.** Every short a maker hit counts for a day (24 game hours: a maker checks a line again only when she can
  afford it, often once a day), until base storage covers it, or until the station is built. A line checked again
  replaces what it said before. Station stages say "needs a furnace in the base", "needs an Advanced Forge in the base",
  "needs a charcoal pit or kiln in the base", "build an Electrolysis Setup (needs power)" or "the Electrolysis Setup has
  no power". The Animal dung stage, while the base is low on dung, says what NPC Crew's Animals tab still lacks: "place a
  manure crate (a composter works) and set it in the beacon's Animals tab" or "turn on manure raking in NPC Crew's
  Animals tab".
- **Stage keys.** Nitre: dung, beds, seeds, feeders, droppings, fertilizer, filterpaper, nitre. Gunpowder: nitre, kiln,
  charcoal, charpowder, stones, sulfur, grains. Ammunition: grains, scrap, furnace, heads, brass, forge, casings, primers (Primers
  on), rounds. Primers: woodash, potash, salt, electro, kclo3, stibnite, tincan, compound, pforge, cups, primers.
- **bottleneck.** A missing station first (nothing moves without it). Else the first stage, upstream first, that either
  a maker is short of, or is raw (good, loot) with under 3 days of stock at the 7-day use. A short further down the
  chain is a symptom, so the upstream cause wins. The nitre sources (dung, beds, seeds, feeders, droppings, fertilizer)
  are never the bottleneck alone: nitre is, and its advice names the source to add next (no nitre bed: build one and
  keep animals; beds but no dung: the manure crate or raking NPC Crew still lacks, else keep animals).
- **wanted urgency.** 1.0 when the entry's first good is a chain's bottleneck. 0.9 when another of its goods is. 0.8 when
  a maker is short of one of its goods. Else up to 0.6 as base stock falls under its keep level (cookware 200 scrap,
  brass 50, paper 20, clothing 50, seeds 40, logs 20, stones 12, electronics 50, sheet metal 10; salt 6 and tin cans 4
  only with Primers on). Under 0.05 is left out. Animal dung (keep 60) and fertilizer (keep 32 uses) count too.
  Then a station a chain lacks ("Furnace", "Forge", "Advanced Forge", "Charcoal kiln", "Electrolysis Setup";
  examples "build a furnace (a primitive one will do) in the base"): 1.0 when it is the bottleneck, else 0.85. Then, while
  the base is low on dung, "Manure crate" or "Manure raking" (examples: the words above): 0.95 while nitre is the
  bottleneck, else 0.75.
- **More on EmpireCrewWork** (for tests and the window): `STATION` (kind -> word, label, what, feeds), `STATION_SPRITE`,
  `stationsOf(bc)`, `manureOf(bc)` (`{ crate, rake }` or nil without NPC Crew's animal keeper), `manureShort(mn)`,
  `FALLBACK` (a trade's fallback line, or a list: the first one this game has), `fallbackOf(st)`, and each maker's
  `shortAll` (`{ [stage key] = { why, line, hour } }`) next to `short` / `shortKey`.

## Cans and food days: how "Common sense first" works in code

King's rule is the section "Common sense first (King, 2 Dec 2026)" further down. A crew member does what a person in that base would do, with the base's own things, and the windows never say there
is something the crew can't use.

- **Sealed cans open with a tool (King, 2 Dec 2026: "they should be able to open cans with tools").** NPC Crew 3.14.93.1
  locks every sealed can and jar by default (FoodRules: `IsSealed` -> `DefaultOff`, `MayEat` answers "sealed"). 84
  wraps `FoodRules.MayEat`: a "sealed" no turns into a yes when the can can be opened the vanilla 42.22 way. Jars
  (OpenJarOfFood) and pull-tab cans (OpenCannedFood2) open by hand. Every other sealed can needs a can opener (tag
  `base:canopener`, OpenCannedFood) or a sharp knife that isn't dull (tag `base:sharpknife`,
  OpenCannedFoodWithKnifeOrSharpStoneFlake), not broken, in the member's bag or in a crew base box (75's base reads,
  looked at most every 5 s). Opening leaves the empty can or jar (NPC Crew's own leftover). A kind King locked in NPC
  Crew's food list stays locked. A sealed can is eaten whole, never cut in place. No setting.
- **Count only what the crew can eat.** Food days and the Economy tab count a sealed can only while an opener is
  reachable. With none, the tab's food line says "N cans: needs a can opener" and Hands off shows the to-do
  "N cans: needs a can opener." (the cans are not counted as food).
- **One food-days figure.** Every food-days number (the Economy tab's Food lasts tile and header, the Hands off food
  line or card, Best jobs' "Food lasts N days") is 76's `foodDays()`: the calories the crew can reach and eat in base
  storage divided by what the whole crew eat a day, one snapshot kept 5 s. `economy().food.daysLeft` is that figure,
  and 80's planner reads it. Test: the one-figure section of `crewplanner_test.lua`.

## Crew pipelines in short

The Empire menu has a "Crew pipelines: ON/OFF" switch in its Base section. It is saved, and ON by default.

ON:
- **Makers** (chemist, smith, reloader, and the carpenter's Cut Planks) take their inputs from base storage for each
  batch. Work points still cap how many batches a day.
- **Finders** (mechanic, electronics, tailoring, carpenter salvage, medicine scavenging) still bring goods from nothing
  at the full rate. Each scavenge day they roll for a rare find. On top they break junk down as a bonus.
- **Keepers**: a sorter, farmer or animal keeper on duty feeds spare seeds and insects to Ammo Maker's bird feeders and
  animal dung to its nitre beds, and brings the droppings and nitre back.
- **Stations**: heads need a furnace, casings a Forge (rifle casings the Advanced Forge), primer cups any forge, charcoal
  a charcoal pit or kiln, all in the base area. See "Workstations".

OFF: every line works exactly as before the pipelines. Nothing is taken from storage. A pipeline line started by hand is
refused with "Crew pipelines are off -- turn them on in the Empire menu first."

Without Ammo Maker: its lines are left out (one console line says how many). 5.56 and the other rounds, and Scavenge
Gunpowder, make their goods from nothing as before. Paper pulps into vanilla sheets of paper.

Multiplayer client: nothing is installed, like the rest of our crew files.

## Who makes what (pipelines ON)

Points per batch = batch size x 10 / rate. A skill-1 worker with wellbeing 1 has 6.6 points a day.

**Chemist (medicine and science)**

| Line | Takes from base storage | Makes | Points |
|---|---|---|---|
| Make Nitre | 100 bird droppings (or chicken or turkey dung), 2 filter paper, 2 ripped sheets | 20 nitre | 5 |
| Nitre from Fertilizer | 8 fertilizer uses (a bag) over the 16 kept for the farm, 1 filter paper | 2 nitre | 1 |
| Grind Charcoal | 1 charcoal | 80 charcoal powder | 1 |
| Gather Stones | nothing | 6 stones | 2 |
| Extract Sulfur | 6 stones | 10 sulfur | 2.5 |
| Scavenge Gunpowder | 38 nitre, 8 charcoal powder, 5 sulfur | 1 full can (7000 grains, 140 rounds of 5.56) | 5 |
| Make Potash (Primers on) | 5 wood ash, 2 filter paper, 2 ripped sheets | 5 potash | 2.5 |
| Make Potassium Chlorate (Primers on) | 3 salt, 5 potash, a powered Electrolysis Setup | 2 potassium chlorate | 2.5 |
| Find Stibnite (Primers on) | nothing | 1 stibnite | 5 |
| Make Primer Compound (Primers on) | 2 potassium chlorate, 1 stibnite, 1 empty tin can | 1 compound (1000 uses) | 2.5 |
| Fallback: Scrounge Gunpowder (Ammo Maker); Scavenge Painkillers without it | nothing | 300 grains (6 rounds of 5.56); 1 painkillers | 6; 5 |

**Smith**

| Line | Takes | Station in the base | Makes | Points |
|---|---|---|---|---|
| Burn Charcoal | 2 logs | charcoal pit or kiln | 12 charcoal, plus 2 wood ash | 2 |
| Cast Rifle Heads (S) | 1 scrap metal, 1 charcoal | furnace | 100 heads | 5 |
| Other heads (rifle M, pistol S / M / L, buckshot, slugs) | 1 scrap metal, 1 charcoal | furnace | 50 / 100 / 50 / 25 / 3 / 35 | 5 |
| Form Casings (Bottleneck S / M / MRim: rifle) | 2 brass, 2 charcoal | Advanced Forge | 25 / 15 / 12 casings (25 for 5.56) | 2.5 |
| Form Casings (Straight: pistol) | 2 brass, 2 charcoal | Forge or Advanced Forge | 10 to 50 casings | 2.5 |
| Form Hulls (Shotgun) | 2 brass, 2 charcoal, 1 plastic | Forge or Advanced Forge | 20 hulls | 2.5 |
| Punch Primer Cups S / M / L (Primers on) | 1 brass | any forge | 1 cup piece (1000 uses) | 2.5 |
| Cut Small Sheets | 1 sheet metal | none | 4 small sheet metal | 1 |
| Smith Nails | 3 scrap metal | none | 10 nails | 2 |
| Smith Metal Bars | 3 scrap metal | none | 1 metal bar | 3.3 |
| Smith Metal Pipes | 2 scrap metal | none | 1 metal pipe | 5 |
| Fallback: Smith Scrap Salvage | nothing | none | 5 scrap metal | 5 |

**Reloader**

| Line | Takes | Makes | Points |
|---|---|---|---|
| Each Marz calibre | 10 x its grains, 10 heads, 10 casings (and 10 primers with Primers on) | 10 rounds | 1.7 to 4 (as before pipelines) |
| 5.56x45mm | 500 grains, 10 rifle heads (S), 10 casings (BottleneckS) | 10 rounds | 2.5 |
| Make Primers S / M / L (Primers on) | 100 cup uses, 100 / 200 / 400 compound uses | 100 primers | 2 |
| Fallback: Pick Up Spent Brass | nothing | 2 brass | 3.3 |

- Grains per round come from Ammo Maker's own data (`ammoMakerAmmoData`) when it is there, else a table read from its
  data file (names and numbers only).
- Grains in storage = loose grains uses + gunpowder can uses x 700. She takes loose grains first, then one can use at a
  time. What a use gives beyond the batch is kept as credit for her next batch.
- Fired casings ("Old") count as casings.
- **Bench tier.** A calibre counts toward the smith's heads and casings only when the reloader's bench can make it.
  7.62x51 on a tier-1 bench asks for no parts.

**Carpenter:** Cut Planks takes 2 logs and makes 6 planks (1.5 points). Fallback: Salvage Planks from nothing.

**Chain lines.** The smith and chemist get the lines the reloader needs without King adding them. Each is offered at its
keep level (for example Make Nitre 60, Burn Charcoal 40, Make Primers 300). While a reloader is in the crew the chemist
is also offered Scavenge Gunpowder (keep 20), so every link from nitre to rounds runs hands-off: nitre, charcoal powder
and sulfur into cans, cans into the reloader's grains. Cut Small Sheets (keep 20) and Cut Planks
(keep 100) are offered only while the base has their input, so a smith with no sheet metal is not "short".

**Short of an input.** She runs her trade's fallback line. Her status says what is short, for example "Short of nitre
(needs 38, base has 4) -- gunpowder instead" (the chemist's fallback is the gunpowder trickle; painkillers without Ammo
Maker). A missing station reads the same way: "Needs a furnace in the base -- scrap metal instead". When the fallback is also at its keep level she stops with "Short of
materials -- short of sheet metal (needs 1, base has 0)." Starting a batch by hand in the window gives as many batches as
storage has parts for, or says why it can't ("... Base storage is counted on the hour.").

## Base storage: one read an hour, the batch gate, filing

- **One read a game hour, a slice per tick.** The crew reads each base once a game hour, from the base area itself:
  every square of the zone on each of its floors (the beacon's floor first, then NPC Crew's other levels), in x, y
  order, so the result is the same wherever King stands. Only a square with something on it counts toward the
  20000-square limit; empty squares and floors cost a look each (at most 250000). It reads neither the sorter's
  container list nor 31_BaseCache: both follow King. Picks, batch starts, hand starts and what the crew makes or moves
  adjust the hour's count; what King brings in counts from the next hour's read.
  King's 1 Dec log: the read took 220-360 ms in one frame, twice most game hours (the hourly pass read the base again
  right after a pick had). Now the first ask of a new hour (a pick, a batch start, the hourly pass) starts the hour's one
  read, and it runs a slice per tick: about 4 ms by the clock and never more than 3000 work (a square looked at 1, an
  object 1, a box 5, an item 20). Until it is in, every reader keeps the last complete read (picks, batch checks, the
  window); the new read replaces it in one step, with what the crew filed or took meanwhile applied to it, so nothing
  is lost or counted twice. The hourly pass (bird feeders, nitre beds, junk, rare finds) waits for the hour's read and
  runs on it; the day's report waits for the pass. A base's first read after a load runs a slice per tick too (2 Dec
  2026); until it is in, a reader that needs it waits for it. The result is the same as a read in one go: the same
  boxes and items in the same order. A read that holds a frame over 20 ms says so: `[EmpireCrewWork] base read took
  N ms in one go (...)` or `... over T ticks, worst tick W ms (...)` (in the game every read is sliced; "in one go" is
  the tests' read). A read that stops on an error leaves the last complete read for the rest of the hour (said once).
  Switching the pipelines off drops a read in progress.
- **Every item counted (2 Dec 2026).** King's base holds 6000-23000 items; the read used to stop at 6000, so the
  counts were short on a big base. Now every item of every box is counted, and no box is dropped. To keep memory
  bounded, an item's reference (what a batch, a restock or a catch-up takes) is kept for the first 500 items of each
  type and 50000 in all; the rest count in the type's total without one, and stay counted until the next read.
- **One read for everyone (2 Dec 2026).** King's 2 Dec log had base storage read three times a game hour, each in one
  frame: 69's restock inside 63's hourly pass (the sorter's list, then up to 6000 items), 54's auto label (the sorter's
  list again) and this read. Now 63_CrewAutoJobs, 69_CrewRestock and 54_CrewQoL use this read
  (`EmpireCrewWork.storeOf`, `afterReads`), and 76's food calories (`foodKcal`, for 84_CrewHunger's food card and
  Best jobs) are summed by this read as it goes (76's rule for what the crew eats), so 76 walks no box either.
  See "The hourly cost" below.
- **A count that is not a number.** King's 1 Dec log had "__mul not defined for operands in haveOf" about 40 times,
  from the hourly pass (junk breakdown) and from the window's chain and wanted lists, and each one stopped that pass or
  list. The reason is not in the log. Every count is now checked where it is written and where it is read: a count
  that is not a finite number is counted again from its items, a good's per that is not a number counts as 1, and the
  console says once which type held what (`the base index held a count that is not a number for Base.X (...)`), so the
  next log names the source.
- **The batch gate.** Just before NPC Crew takes a pipeline batch's inputs, base storage is checked as it is now (every
  counted item still there). Two makers who picked on the same 40 nitre, nitre King took within the hour, a job picked
  while pipelines were off: if anything is short, nothing is taken, nothing is made, no points are charged, and her
  line is marked short. An auto job is dropped and she picks again; a batch King started by hand waits. The console
  says it once a day: "Cleo: Scavenge Gunpowder did not start, short of nitre (needs 38, base has 2) (taken since the
  hour's count)". If the check itself fails, the batch does not start either.
- **Filing.** By-products, car parts, rare finds and what comes back from the feeders and beds go to their home by the
  sorter's tags (EmpireSortAll `Storage.homeFor`: a box tagged for the item's category, PRIMARY first, else an untagged
  box), and only where there is room. Never a fridge or freezer, a "never salvage" box, a salvage bin or the manure
  crate. Without the sorter: the first such box with room. No room anywhere: the crew leaves it, and the console says
  so once. What junk breaks into stays in the box the junk was in.

## The hourly cost: one read, slices, sleep (2 Dec 2026)

King's 2 Dec log (the game's EventTimer): EveryHours took 867 ms in one game hour and 450-580 ms in most, so every
game hour stuttered, most of all while he slept or ran the game fast. The slowest lines were `63_CrewAutoJobs.lua:1569`
(424 ms), `75_CrewWork.lua:3590` (about 250 ms) and `54_CrewQoL.lua:302` (labelAll). EveryTenMinutes took 100-195 ms,
`73_SolarBase.lua:107` about 50 ms of it. What changed:

- **One storage read.** See "One read for everyone" above. Base storage is read once a game hour per crew base, a
  slice a tick (about 4 ms), every item counted.
- **63's hourly pass is a job.** The EveryHours handler only gathers the crew and starts it. The job waits for 75's
  read of the members' bases, then runs its steps in the same order as before (each member's trade restock, the
  gather, each site's jobs, each member's tools, the report) for about 4 ms a tick, on OnTick; the handler comes off
  when it is done. "Auto jobs now" runs the same steps at once. The report still goes through `EmpireCrewJobs.run`,
  so Best jobs (80) sees it. A pass still running after 3 game hours is dropped and that hour starts a new one.
- **69's restock** takes 75's read (no read of its own). What differs from its old read is in its header: no GUARD
  type taken from a box marked keep, nothing from an Ammo Maker feeder, at most 500 pieces of a type offered (the count
  stays whole), a tool type tried on its first 4 pieces.
- **54's auto label** takes 75's read: the boxes of each crew base inside the box the sorter sweeps, the sorter's
  `rowOf` for each, about 4 ms of boxes a tick. Ammo Maker's feeders, nitre beds and electrolysis setups are not
  storage in 75's read, so the auto label no longer labels them; a placed ammo can is never labelled (as before). The
  Label button still reads the sorter's list.
- **76's food calories** come from the reads (summed by food type as 75 reads), so they are as of the last read, at
  most a game hour old. A favourite food item is not counted (75's read leaves favourites out).
- **73's solar base** builds the painted tiles once per paint (EmpireZones.version) and looks at each square once a
  pass, not twice.
- **Asleep or running fast** (King asleep, or the game's true speed above 1, as NPC Crew's FastForward reads it): 63's
  hourly jobs, 75's pipelines pass and 54's auto label run every 3 game hours, not every hour. 75's first hour of a day
  and the report hour (while the day's report is not out) always run, and its feeders, beds, breakdowns and finds are
  budgeted per day, so the day's work is the same. A relaxing member may wait up to 2 more game hours for a job, and a
  box placed meanwhile is labelled up to 2 game hours later. Nothing is lost: each pass looks at the crew and boxes as
  they are then. The read itself still runs when the crew pick or start a batch.
- **Filing while asleep.** 79 files the crew's crates while King sleeps (13's `busy(p, true)`: sleep is not busy; a
  vehicle, a timed action or zombies around still are). 13's own chores still wait while he sleeps.

**The frame budget.** Each sliced job looks at the clock after each piece of work (75: every 64 work; 63: a member's
trade, a site, a member's tools; 54: a box) and stops for the tick at 4 ms, so one piece that takes long by itself
runs over. 63's job and 54's labels can tick in the same frame after the same read, so about 8 ms in the worst frame
(12 if a crew pick starts a read of another base just then), by the mocks' count; the real numbers need the game.

**What the next log should show** (EventTimer lines to compare with the 2 Dec log):

- EveryHours `63_CrewAutoJobs.lua:2309` (was :1569, 424 ms), `75_CrewWork.lua:4131` (was :3590, about 250 ms) and
  `54_CrewQoL.lua:439` autoLabel (was :302 labelAll): far lower, since each handler only gathers and starts the work
  (75's still runs its crew loop and starts the read). The whole EveryHours should no longer reach 450 ms.
- EveryTenMinutes `73_SolarBase.lua:126` (was :107, about 50 ms): lower; the tile list is not rebuilt and each square
  is looked at once.
- New OnTick lines, only for a few ticks after a game hour: `75_CrewWork.lua:1597` (the read), `63_CrewAutoJobs.lua:2233`
  (the hourly job) and `54_CrewQoL.lua:346` (the labels), each about 4 ms a tick.
- `[EmpireCrewWork] base read took N ms over T ticks, worst tick W ms` when a tick of the read passes 20 ms.
- While asleep or fast, on two game hours of three: 63's and 54's EveryHours lines at almost nothing, 75's at its crew
  loop only.

## Finders: scavenging, car salvage and rare finds

- Finders bring goods from nothing at the full rate, as before. New scavenge lines for the solar build (lots of panels
  and batteries, which is a lot of scrap): **Salvage Screws** (mechanic, 15 screws per 10 points, keep 100) and
  **Salvage Electric Wire** (electronics, 4 per 10 points, keep 40). They roll for rare finds like the other runs.
- **The mechanic's run is a car salvage run.** She brings 1-2 real car parts per 10 points, on top of her goods.
  Common parts come most (tyres, car batteries, brakes, suspension, mufflers). A car battery is the second most common
  part (every wreck has one): they are the solar banks. Doors, hoods and windshields are rare. The
  number at the end of a part's name is the car type: 1 normal (most), 2 heavy-duty, 3 sports. There are no spark plugs
  in B42.22. Parts that are not in the game are skipped. Her status: "Out on a car salvage run (back with tyres, a
  battery, scrap metal)".
- Why a run and not "mark a car and the crew scraps it": King keeps taking cars apart himself for the Mechanics
  experience. The crew's run never touches a real vehicle.
- **Rare finds.** Once a scavenge day, at 20:00: 5% + 1% a level, at most 15%. One console line, one halo ("Max found:
  Heavy-duty tyre set") and an entry in `recentFinds`. Tables: mechanic (tyre sets, a heavy-duty battery, brake and
  suspension sets, blowtorch, propane tank, Mechanics and Metalworking books, Mechanics magazines); electronics (ham radio,
  radio, battery charger, Electrical book); medicine (antibiotics, First Aid book, stibnite); tailoring (good backpack,
  leather jacket); carpenter (toolbox, Carpentry book).

## Junk, paper and books

- **Breaking down is a bonus.** A finder breaks junk of her trade down at better yields: metal and brass junk (mechanic),
  electronics, clothing (tailoring), wooden junk (carpenter), paper (chemist). It costs up to half her day's points, but
  those points are extra: her runs still get all of hers.
- **Never touched:** the player's inventory, anything equipped, guns, ammo, gun parts, explosives, food, drink,
  medicine, seeds, keys, maps, favourites, the crew's own materials (empty tin cans are primer compound), and any
  container marked "Crew: never salvage from here" (right-click a container).
- **Outside a salvage bin only plain junk is broken down**, by a list of vanilla 42.22.2 items: cookware (pots,
  kettles, baking and muffin trays, roasting pans, ladles, whisks, strainers, graters, grill brushes, corkscrews, pizza
  cutters), empty pop and water ration cans, bells, razors, staplers, wooden kitchen things (cutting boards, wooden
  spoons and forks, chopsticks, skewers), plain cotton and denim clothing (bite defence up to 10, scratch up to 20),
  small gadgets (vanilla's misc electronic, camera and TV remote tags), paper and books, brass scrap (doorknobs with
  Ammo Maker's option) and car parts at condition 0. Anything not on the list stays.
- **Always kept outside a salvage bin:** every weapon (in B42 a kitchen knife, a frying pan or a spoon is a melee
  weapon: the CookingWeapon, HouseholdWeapon and JunkWeapon categories), radios and walkie-talkies, lights, bags,
  leather, mementos (medals, trophies and badges are brass only from a salvage bin), furniture, protective gear,
  accessories, camping gear, and rare finds (marked when found, and every rare-find item).
- **Keep counts:** 2 of each cookware, 2 of each piece of clothing, 1 of each tool or gadget, 4 empty cans stay. A car
  part is junk only at condition 0.
  Breaking stops while the base holds enough of what it makes (for example 200 scrap, 100 brass, 40 filter paper).
- **Salvage bin:** right-click a container, "Crew: use as salvage bin". Everything in it is broken down, ignoring keep
  counts and categories. The never-list still holds.
- **Paper:** notebooks 10, journals 20, notepads 2 filter paper. A notebook someone wrote in is kept. A recipe magazine
  is pulped only when King knows every recipe in it (kept when the check fails).
- **Skill books:** one library copy of each stays. A spare is read before it is pulped: +1 level for that trade's
  worker, at most +5. Pipelines off: no study bonus.

## Nitre: where it comes from

Nitre is what sets the pace of gunpowder, and so of ammo. No single source is enough alone, in this order:

1. **Animal dung in the nitre beds: the main source.** Hourly, while the base is loaded and someone is on sorter
   (NPCHaul), farmer (NPCFarm) or animal keeper (NPCLivestock) duty there, the nitre beds get animal dung, nettles and
   comfrey from base storage (20 at once) and the nitre comes back. Nettles and comfrey are medicine: 10 of each stay
   for King. Nothing is taken from a "never salvage" container. Ammo Maker's bed turns a cow dung into 0.8 nitre
   after 7 days (pig 0.7, sheep and deer 0.5, rabbit 0.3). Dung comes from NPC Crew's animal keeper raking it into the
   manure crate. 75 only reads NPC Crew's livestock settings; 79_CrewHandsOff.lua sets them (raking on, the crate,
   trough roles, the keeper's zone). Until then the dung stage and wanted() say what is missing in plain words.
2. **Bird feeders: the starter.** Spare seeds (each crop keeps 20 for sowing; a seed packet counts as 5, as vanilla
   42.22.2's OpenPacketOfSeeds in recipes_farming.txt opens one into 5, and is never opened), then insects over 10 kept
   back for bait and food (crickets, grasshoppers, worms... vanilla's insect food).
   Ammo Maker gives a dropping per 20 g, so a seed is one dropping and a 0.1 kg cricket five. At most 6 in a feeder at
   once and 10 droppings' worth a feeder a day. Droppings and feathers come back to base storage.
3. **Fertilizer, a little.** The chemist's Nitre from Fertilizer takes a bag (8 uses) and makes 2 nitre. Why 2: NPC
   Crew's farmer makes a bag from 2 cow dung (or 3 pig, 4 sheep), which a nitre bed would turn into 1.6-2.1 nitre, so a bag
   gives about what its dung would have and never beats the beds. Two bags (16 uses) stay for the farm, and none is
   taken from a "never salvage" container.
4. **The trickle, from nothing.** When the chemist is short of everything she runs Scrounge Gunpowder: 300 grains (6
   rounds of 5.56) for 6 points, powder pulled from old shells, fireworks and flares. Ammo never stops, but it crawls.

Seeds and insects in a "never salvage" container are never fed to the birds.

**The manure crate.** It does not have to be inside the Empire base area. The scan reads it by NPC Crew's own key (the
crate set in the beacon's Animals tab), wherever it stands; NPC Crew itself only lets it be set within 45 tiles of the
beacon. A composter works: only its animal dung is read (a composter is otherwise never storage). The nitre beds and the
bird feeders do have to be inside the base area.

## Workstations

The smith needs real vanilla stations in the base area, found by their sprites in the hourly read (at most 20000 squares
with something on them per base; empty squares and floors do not count toward it):

| Station | Counts as | Lets the smith |
|---|---|---|
| Primitive furnace, smelting furnace, blast furnace | furnace | cast bullet heads |
| Primitive forge | forge | punch primer cups |
| Forge | forge, Forge | also form straight casings and shotgun hulls |
| Advanced Forge | forge, Forge, Advanced Forge | also form rifle (bottleneck) casings |
| Charcoal pit, dome kiln, charcoal burners | kiln | burn charcoal |

Why the Advanced Forge for rifle casings: drawing a bottleneck case is the hardest brass work in the chain, and the
Advanced Forge (a Forge with large bellows) is vanilla's top forge, a real project. Pistol casings and hulls take the
plain Forge. Without the station the line is skipped (her fallback runs), the chain card names the station, and wanted()
lists it ("build an Advanced Forge (a Forge with large bellows) in the base").

## How fast, and why

King wanted ammo slow and realistic, with animals as the engine and bird feeders only to get started. The numbers:

- The reloader loads at the pace she had before pipelines: 5.56 at 40 rounds per 10 points (10 rounds cost 2.5).
  Before this change pipelines doubled it (80 per 10 points).
- A can of gunpowder (Scavenge Gunpowder: 38 nitre, 8 charcoal powder, 5 sulfur, 140 rounds of 5.56) costs the chemist
  5 points: under a skill-1 day (6.6), so a new chemist can still afford one. It was 10.
- Nitre sets the pace. A can needs 38 nitre, so 140 rounds of 5.56 need 38 nitre: 1 nitre is about 3.7 rounds.
  - 2 bird feeders on spare seeds: about 4 nitre a day, about 15 rounds a day.
  - A well-run farm (4 nitre beds fed 12 cow dung a day, 2 feeders, a bag of fertilizer a day): about 15 nitre a day,
    about 56 rounds of 5.56 a day. That is King's "realistic and fun challenging" target: one good farm, one belt of
    rifle ammo a day.
  - The trickle adds 3-9 rounds a day.
- A new crew on a good farm is held by the reloader's points (about 30 rounds a day), so skill, beds, food and bench
  tiers matter too.

## The 14-day balance run (crewpipes_test.lua)

Crew: a sorter, a farmer, a chemist, a smith and a reloader. A new crew: skill 1, wellbeing 1, tier-1 benches, 6.6 points
a day each. A skilled crew: own beds, affinity 50, tier-2 benches and 5 studied levels (13.8 points a day). The base has
a furnace, an Advanced Forge and a charcoal pit. The farm brings a few more seeds a day than the feeders take. Start: 100
brass, 30 scrap, 40 logs, 30 filter paper, 30 ripped sheets, 60 seeds, no nitre.

After the 1 Dec evening change (rounds of 5.56 a day):

| Setup | 14 days | Days 8-14 | Nitre a day (days 8-14) | Rounds that nitre supports | Trickle rounds a day | Bottleneck |
|---|---|---|---|---|---|---|
| Nothing built (the trickle only) | 5.0 | 5.7 | 0 | 0 | 6.9 | nitre |
| 2 bird feeders | 12.9 | 22.9 | 4.0 | 14.7 | 4.3 | nitre |
| Well run: 4 nitre beds fed 12 cow dung a day, 2 feeders, a bag of fertilizer a day, skilled crew | 34.3 | 60.0 | 15.1 | 55.8 | 8.6 | nitre |
| The same farm, a new crew | 16.4 | 31.4 | 15.1 | 55.8 | 2.6 | none (the reloader's points) |
| Well run, Primers on | 30.7 | 55.7 | 15.1 | 55.8 | 7.7 | nitre |

Before it (pipelines doubled the reloader, feeders took 20 seeds a day, no beds fed in the run):

| Setup | 14 days | Days 8-14 |
|---|---|---|
| 2 feeders | 20.0 | 21.4 |
| 3 feeders | 30.0 | 40.0 |
| 2 feeders + nitre bed (5 cow dung a day) | 20.0 | 21.4 |
| 2 feeders, Primers on | 20.0 | 40.0 |

- Rounds come in bursts: a can is 140 rounds of 5.56. 2 feeders, by day: 0 0 0 10 0 0 10 10 0 10 60 30 20 30. Well run:
  0 0 10 20 10 0 20 90 60 20 90 50 60 50 (the beds' first dung turns on day 8).
- Advice at 2 feeders: "Nitre is the limit: build a nitre bed and keep animals -- their dung (the manure crate counts)
  is the main source. A bird feeder with spare seeds gets you started." Wanted: animal dung first.
- Mechanic alone, 14 days: 12.9 scrap and 0.9 car parts a day. With 30 junk a day (pots and pop cans): 17.1 scrap a day
  (4.9 junk broken down a day), the same 0.9 car parts. Rare finds at skill 1: 0.42 a week (20 runs; 7 x 6% expected).

## The crew cap (77_HouseRules) and Ammo Maker's primers

- 77 raises NPC Crew's crew cap to 20 when it is lower, for a full chain crew. A higher cap is never lowered.
- Ammo Maker's Primers option is King's own sandbox choice (it also changes his hand-loading) and nothing of ours sets
  it: 75 reads it once when the game loads, as Ammo Maker does, so they always agree, and the crew needs primers and
  primer cups only while it is on.

## Cut Small Sheets: the real game needs snips or a saw

The smith cuts 1 sheet metal into 4 small sheets at no station. In vanilla B42 a player needs one of: CutSmallMetalSheet
(sheet metal snips), SawSheet (a metal saw), MakeSmallMetalSheet (blowtorch and welding mask, Metalworking 4, learned),
Split_Steel_Sheet_Into_Small_Sheets (a forge, Blacksmithing 3) or Cut_Steel_Sheet_Into_Small_Sheets (a metal bandsaw).

## Work points, worked out once a day

    points = 10 x skill x wellbeing x bench   (+ up to 10 points left over from yesterday)

- **Skill:** her trade level 1-10, our own (NPC Crew has no trade skill). It starts at 3 when her old job fits the trade
  (hunter for hunting, mechanic for mechanics, nurse or doctor for medicine...), else 1. Level N becomes N+1 after N x 2
  days she worked. Factor 0.6 + 0.06 x level: 0.66 at 1, 0.9 at 5, 1.2 at 10. Studied skill books add up to 5 levels.
- **Wellbeing,** 0.2 to 1.2: NPC Crew's own needs averaged over the day before (fed, watered, rested, not bored, clean),
  plus a bed of her own in the base and her affinity, minus hurt (0.2) and a crew death in the last 7 days (0.15).
  Starving, parched or exhausted at grant time: no work that day, and she says why.
- **Bench tier:** x1.0, x1.25, x1.5.
- Leftover points carry to the next day (at most 10), so a line that costs more than one day's points still gets made.

## What each trade brings in from nothing (per 10 work points; `RATES` in 75_CrewWork)

| Trade | Goods per 10 points |
|---|---|
| Reloader | Pipelines off or no Ammo Maker: 60 of 9mm or .38; 40 of .45 / .44 / .357 / .50 AE; 30 shells or slugs; 40 of 5.56 / .223 / 7.62x39 / 5.45x39 / .30-30; 25 of 7.62x51 / .308 / .30-06 / 7.62x54R (tier 3 only). Pipelines on: twice that, from parts |
| Hunter | 3 venison, or 2 beef, or 4 rabbit, or 1 deer hide (fur), or 3 bones |
| Mechanic | 20 scrap metal, or 3 small sheet metal, or 2 engine parts, plus the car parts of her run |
| Carpenter | 20 planks, or 50 nails |
| Medicine and science | 10 bandages, or 2 painkillers, or 1 antibiotics (and 3 gunpowder with pipelines off) |
| Electronics | 3 batteries, or 10 electronics scrap |
| Tailoring | 15 thread, or 10 leather strips, or 10 ripped sheets |
| Smithing | Pipelines off: 50 nails, or 3 metal bars, or 2 metal pipes. On: the same from scrap metal |

Unchanged (they already do real things in the world): cook, farmer, fisher, forester, water carrier, hauler, guard.
The forester can work a planting area near the base (NPC Crew's own tree work), which is where the smith's logs for
charcoal can come from.
The old material lines stay in each trade's list for anyone who wants them, and they still use materials.

## How a day runs

- Her standing order (NPC Crew's Job tab) still says what to make and "keep N in stock" still stops her when the
  shelves are full. Work lines take turns, so 7.62x51 is not starved by 5.56.
- When her points are spent she stops with "Done for today" and stays at her bench until they come back the next day;
  work days off the same (King, 2 Dec 2026: jobs stay put). Too hungry or too tired: she stays at her bench; NPC Crew's
  own routine feeds or beds her.
- Crew jobs lends a trade worker to a base job only when her bench has nothing to make (standing order met, no
  materials, short of materials) and the base is short of what that job makes: food under 7 days (76's food days), the
  forest while logs run short. Otherwise she stays at her bench and the console says why ("no job here needs more hands
  (food lasts 41 days)"). She goes back when her bench has work again, or once the base is no longer short (food for 14
  days or more, logs fine), also from a fishing spot past the base area's edge. The hourly pass puts crew relaxing at a
  base on food only under 7 days (one per food job while the days are not known yet); from there Best jobs sizes food.
  The forest the same way: a first forester always, a second only while logs run short (75's chain status through 80's
  logsShort; not known: one), else "no job here needs more hands (logs are not short)" (63 jobCap, crewjobs_test
  section 19).
- At 20:00 one console line and one halo: "Crew day 52: Mia 40 x 5.56x45mm (skill 3, fed, rested); Charles 3 venison;
  Noah 0 (starving)".
- One-time switch on the first load: the reloader gets 5.56 (keep 2000) and 7.62x51 (keep 1000) at the top of her
  standing order; every other trade worker gets her trade's first two work lines in front. One console line each.
- The "Work days: ON/OFF" switch in the Crew economy window (default ON; `EmpireCrewWork.toggle`). OFF hides every work
  line: no free goods.

## While you're away (81_CrewCatchUp, 1 Dec 2026)

King: "also teh crew away thing is kinda fucked beacuse they stop logging when im away... like do they still do the
jbo? didnt we say we can fake it by sure we dont render it but it all calculates after them rendering in?"

A crew member's body exists only while the base is loaded. Without a body NPC Crew runs nothing for that member: no
bench, no needs (its needs stop without a body, shared/BanditsNPCNeeds.lua), and 75 grants no work points. Now the
missed days are settled in one go when the body is back at the base.

- **Which days:** game days strictly between the last day the member was loaded (81 stamps every loaded member every
  ten minutes) and today, that 75 never granted (75 keeps the granted days, `m.gd`). The day they left and the day they
  are back are live days. Away means no body (Squad.Collect gives no zombie), also while King stands in the base and
  the post is too far for NPC Crew to rebuild the body (25 tiles).
- **At most 7 days** (`CAP_DAYS`): 75's ledger and the window's averages are 7-day ones, and one settle stays small.
- **Each day as live:** 75's own daily grant (`dayPoints`: skill, wellbeing, bench; starving, parched or exhausted: no
  points), spent the way a live pick spends: the standing order and the trade's chain lines, a line only under its keep
  target, a batch costs goods x 10 / rate, a pipeline line's inputs off base storage (75's canMake, liveCheck,
  pipeCharge: the same takes as live), the trade's fallback line when short, at most 72 batches a day (24 h at 20
  minutes a batch). What is left joins the balance (at most the carry cap). Skill grows as live. Tested: the smith away
  days 2-4 makes the same 120 nails and keeps the same 1.74 points as working those days live.
- **Food and water:** the rates come from one function, `needRates` in 81. Hunger rises 140 a day, 84_CrewHunger's
  (`EmpireCrewHunger.dayRise()`, below; at NeedsRateMult 0 nothing). Without 84: NPC Crew's own 1.2 a game hour x
  NeedsRateMult (28.8 a day at 1) and the old bill (one piece a meal, below). Thirst rises 166.7 a day, 84_CrewThirst's
  (`EmpireCrewThirst.dayRise()`, see Realistic water; at NeedsRateMult 0 nothing). Without 84_CrewThirst: NPC Crew's
  rate, read from its own tables (Needs.Rate.thirst 2.0 a game hour in 3.14.93.1, x NeedsRateMult: 48 a day at 1; NPC
  Crew's needs not readable: nothing charged). Every time hunger reaches NPC Crew's eat point for a worker (NeedsCritical 70) the member
  eats one meal out of base storage: piece after piece in NPC Crew's order (FoodRules: what the member may eat, the one
  that spoils first) until the calories cover the hunger (70 points is 1,100 kcal), at most 40 pieces; the last piece
  only in part when it holds more than is still needed (84's `eatPart`: the rest stays in the box, a pot of stew feeds
  several meals); a piece with no calories is a full meal. That is 2 meals a day. Every time thirst reaches 70 the member
  drinks at a base water spot (NPC Crew's own list, `SpotsCached(site).bathroom`, clean water only by its CleanWaterAt:
  a running tap, a well or a lake costs nothing, a barrel or a sink gives NPC Crew's 1.2 l x thirst / 100, 0.84 l at
  70). With 84_CrewThirst a drink takes off only the points its litres are worth (a barrel's last 0.3 l: 25 points)
  and the member drinks again at the next spot: 2 l a day, about 2.4 drinks. (Until 2 Dec 2026 81 read a "water" list
  NPC Crew doesn't have, so a member away never drank.) No food or no water: the need keeps rising, and 75's rule takes the work (hungry or thirsty:
  lower wellbeing; 90: no work that day). The brain's needs are not written back: the body comes back with the needs
  it had when it left.
- **Goods** go into the box the sorter picks (75's homeFor over base storage, never a fridge). No box with room: that
  line stops for the day ("room in base storage").
- **The books (76):** each batch, meal and drink is booked on the day it was for (noteJob, noteAte and noteDrank take
  the day), so the 7-day averages count those days. Each piece of an away meal is booked as an away meal with its
  calories (`noteAte(brain, ft, true, day, kcal)`: also in `r.ateAway` and `r.kcalAway`; a piece eaten in part books
  only its calories, `noItem`), so the window's "near you" figure leaves it out. Members who are not settled (below)
  have nothing on those days.
  `noteGathered(brain, jobKey, fullType, n, day)` books goods gathered for free by base job (water as "water", in
  drinks); 84_CrewAwayWork books a forester's away logs with it (below), and 84_CrewLedger calls it as NPC Crew's live
  deliveries happen.
- **Never twice:** the member is stamped to today before anything is paid. The days to settle and the progress (the day
  reached, the points left, what was made) are saved with the member's record and moved on a batch at a time, so a save
  and a reload in the middle carry on. Settled days join the granted days, so no grant pays them again. 75 never grants
  a member with no body (the crew window's row only peeks). A body gone again mid-settle stops it; the rest waits.
- **Spread over ticks:** it waits for a base read started after the return (sliced), then does about 4 ms of work a
  tick (at most 40 steps). Its OnTick handler is on only while a settle runs; a tick over 20 ms says so.
- **What King sees:** one console line per member (`[EmpireCrewCatchUp] Sam Smith: 96 h away, days 2-4 settled, made
  120 nails, ate 0, drank 0; short of: nothing`), one note over his head, "While you were away: Sam made 120 nails
  (short of ...)" (3 names at most, then "N more worked (crew window)"), "While you were away: 2 horde nights came to
  the base" when 74 ran any, and the settle in the crew window's Made today tip for a day.
- **Not settled, and why:** fishing (NPC Crew settles a fisher's missed casts itself, Fishing.lua CatchUp); cook and
  other NPC Crew material lines (their inputs come from the crate through NPC Crew's own take, with food ages and
  tools); the hunter's fresh meat (it would be minted days late into a box that is not cold: "not made" on the
  console); the forester (84 does, below), the farmer and animal keeper (vanilla crops and animals, below; the game
  moves crops and animals on with the clock while unloaded); junk breakdown, bird feeders and nitre beds (hourly chores
  of a loaded base); 63's base jobs. Nothing spawns: no zombie, no NPC, no raid. Singleplayer: a multiplayer client
  does nothing.
- **Back at night:** a member asleep on 81_CrewSleep's night plan (NPCRoutine in bed until 6:00) is read by the job
  they hold by day (`EmpireCrewSleep.dayProg`, as 63 and 80 read it), so the days missed are still settled.
- Test: `tests/chores/crewcatchup_test.lua` (79 checks, 14 mutations).

### The forester while you're away (84_CrewAwayWork, 2 Dec 2026)

Same request as above. A forester's work is felling, and with no body no tree falls. Now, when the forester is loaded
again at work and the trees of the Clear trees area are loaded too, the trees the live job would have felled meanwhile
are felled, silently, and the logs go where the live job puts them.

- **The rate, measured in NPC Crew's source (3.14.93.1), not guessed:**
  - NPC Crew times actions in frames, about 60 a real second (ForestJob.lua "THE UNIT IS FRAMES"). A game hour is
    2.5 x the day length in minutes real seconds (NPC Crew's own conversion, LivestockCoop.lua `Lv.CallStillGameH`):
    150 s at a 60-minute day.
  - A blow is `TimeItem ChopTree 70` (clearFell, ForestJob.lua:4422). Live it goes through `BanditsNPC.ChopBlow`, the
    vanilla `tree:WeaponHit`: the axe's tree damage off the tree's health, the tree falls at 0 (Base.Axe 35, a size-8
    tree 560: 16 blows). Strength does not change it; a dull axe does (`getTreeDamage` is TreeDamage x (sharpness + 1)
    / 2, at least 1), and so does Axeman (x 1.5). The settle counts the blows the same way. A stump is `ChopTree 170`
    (ForestJob.lua:4681).
  - Logs that reach the yard cost what 82's live carry costs: each log lifted and dropped on the heap (LootLow 130 +
    130), 4 tied with 2 ropes (Loot 160), the bundle picked up and stacked (LootLow 130 + 130), logs a trip = 75 % of
    the carry weight / a log's weight, bundles a trip = 75 % / 12.
  - Walking 2.0 tiles a second (NPC Crew's measured walk, WalkDrive.lua: 2.0-2.5), straight lines: to the next tree,
    log trips to the middle of the area, bundle trips from there to the yard tile.
  - Example at a 60-minute day, Base.Axe, 560-health trees with 4 logs 5 tiles apart, the yard 30 tiles off: a tree
    21.2 s, its logs to the heap 24 s, the bundle 37 s: about 1.8 trees a game hour. With no rope the logs stay and cost
    nothing: about 7 trees a game hour. Each real tree is charged with its own blows and distances.
  - Work hours 6:00-22:00 (NPC Crew's night block, 81_CrewSleep puts the crew in bed then). Not counted: NPC Crew's
    breaks to eat and drink by day, and paths longer than a straight line.
- **Which trees:** the forester's Clear trees area (`Forestry.ClearZone`), its standing wild trees on loaded squares
  (`Forestry.WildTrees`: planted trees are skipped, as live), nearest first, the order clearFell picks. A tree another
  forester (or this one) is felling live (`brain.clearAt`) is left. Once no tree stands in the loaded part, stumps are
  cleared with `Forestry.RemoveStump` (only Jumbo trees leave one; one UnusableWood each). Nothing is replanted:
  clear-fell never plants.
- **Silent, nothing that draws zombies (2 Dec 2026).** Live felling is loud: each blow (`WeaponHit`) plays the chop
  sound and adds a world sound of radius 20 (`IsoTree.WeaponHitEffects` -> `WorldSoundManager.addSound`, the kind
  that draws zombies), and the fall plays FallingTree through the forester. A long absence settles hundreds of trees,
  0.3 s apart: minutes of that right as King arrives. So the settle swings nothing: it counts the blows a tree would take, charges
  their time, wears the axe by them, and then fells the tree with vanilla's own `IsoTree.toppleTree()`, the felling
  half of `WeaponHit` with no one swinging. Read in the B42.22.2 game jar: in single player `toppleTree()` plays
  nothing (FallingTree goes only through a character, or from a server) and adds no world sound. It removes the tree
  (`transmitRemoveItemFromSquare`), drops exactly what a felled tree of that kind and size drops (`IsoTree.dropWood`:
  `getLogYield() - 1` logs, plus branches, twigs, splinters, saplings and the kind's acorns, pine cones or holly
  berries by vanilla's own dice, all on the tree's own tile), leaves a Jumbo tree's stump, and recalculates the square,
  light and sight lines, the same as a felling blow. Nothing in 84 calls `WeaponHit`, `ChopBlow`, a sound or a world
  sound; `Forestry.RemoveStump` (single player: `transmitRemoveItemFromSquare`, `RecalcAllWithNeighbours`, one
  UnusableWood) and the wood yard (tile objects) make none either. A tree that would not fall (more than 300 blows)
  is left to the live job untouched.
- **The axe:** worn as the blows would have worn it. Each live blow runs `axe:damageCheck(level, 2.0, true, true,
  forester)` (game jar, `InventoryItem.damageCheck`), with level = the forester's weapon level + the axe's maintenance
  mod. Three dice: sharpness 1 in 2 x int(ConditionLowerChance + level / 2) loses its sharpness increment (at 0 that
  roll takes head condition, or condition); head condition 1 in int(HeadConditionLowerChance x 2 + level) loses 1 (at 0
  the condition goes to 0); condition 1 in int(ConditionLowerChance x 2 + level) loses 1 (`Rand.NextBool(n)` is 1 in n,
  always for n of 1 or less). The settle takes the expected value of each die, blow by blow; the part of a point not
  lost yet is carried on the member's record to the next tree, so the axe loses what the blows take on average. It is
  written on the axe in hand without the item's damage sound (`setConditionNoSound`) between NPC Crew's own
  `WearHeldWeapon` "sync" and "store", as live around a blow. It breaks at the blow where it would: NPC Crew's break
  path puts it away and takes a spare from the bag, the tree keeps the health the blows left (`setHealth`), and the
  spare finishes it; with no spare the rest waits for an axe. NPC Crew's NoGearWear sandbox: no wear, as live.
- **The logs:** tied 4 to a bundle with 2 ropes and stacked in the wood yard, as live with 82: the first tile
  `Forestry.FreeYardTile` gives, NPC Crew's slot offsets and rotation, `SetRopeItems` so the bundle gives its ropes back.
  Rope from the forester's bag first (`Persistence.Consumed`, as NPC Crew's own tie), then from base storage (75's
  sliced base read and `takeItem`). No rope, no yard, or a full yard: the logs stay where they fell, as live (82 only
  starts carrying with rope and a free yard tile); under 4 left over stay too. 82's live carry picks them up later.
- **When:** every ten game minutes each loaded member is stamped (ModData `EmpireCrewAwayWork`: the hour and the day
  job). A member unseen for 30 game minutes or more is planned once, at the look that sees the return: the work hours
  between the stamp and now, at most the last 7 days. The plan is saved before anything is felled and moved on after
  every tree, bundle or stump. It is worked off while the forester is on the job (NPCForest, not downed, an axe in
  hand), one tree, bundle or stump every 0.3 s of real time. What can't be done yet waits (part of the area not
  loaded, no axe, in bed, the area finished and the next one not yet picked); 24 game hours after the return the rest
  is dropped. A job changed while away settles nothing.
- **Never twice:** King sleeping or fast-forwarding at the base keeps the crew loaded and stamped (no gap). A second
  return only covers its own gap. A save and reload in the middle carries on from the saved plan. Logs King or the live
  job took meanwhile are recounted on their tiles before a bundle is tied.
- **The books:** each tree's logs go into 76 (`noteGathered`, "forest", Base.Log) on the game day the plan's clock had
  reached. 76 keeps 8 days (today and the 7 before), so the whole 7-day window fits.
- **What King sees:** one console line at the return (`[EmpireCrewCatchUp] Ana Lopez (forester): 1 h away, 1.0 work
  hours to settle (6:00-22:00)`) and one a pass (`... 1 h away; felled 7 trees (16.0 blows a tree), 28 logs, 0 bundles
  stacked in the wood yard (0 rope: ...), 28 logs where they fell (no rope), 0 stumps cleared; 0.9 of 1.0 work hours
  used, day 1, 7.86 trees a work hour; done: the time away is used up`); a wait is said once per settle. One note
  over his head: "While you were away: Ana felled 12 trees (48 logs; 12 bundles tied and stacked in the wood yard)",
  with "8 logs where they fell: no rope" when it applies (3 names at most).
- **Not settled, and why (engine facts):**
  - **Planting areas:** NPC Crew's tree registry ages planted trees by the clock while unloaded
    (`Forestry.StageAt`), so ripe trees wait and the live pass fells and replants them on return. Only the replanting
    starts later.
  - **The farmer:** vanilla grows, dries and rots crops while unloaded. `SFarmingSystem:EveryTenMinutes` walks every
    plant (`checkPlant`, SFarmingSystem.lua:236, loaded or not), and a ripe crop rots after its `rotTime`
    (farming_vegetableconf.lua:287). The farmer's watering and harvest would have had to run inside that clock while
    away; doing them on return would mean undoing rot and growth the engine already did. Nothing is settled.
  - **The animal keeper:** what B42 does with animals in an unloaded cell is engine code with no Lua view (only the
    debug world map reads `getAnimalChunk`'s virtual animals, ISWorldMap.lua:945). Every keeper task needs the loaded
    nest, udder or trough, and NPC Crew's own egg clock does not count unloaded gaps (LivestockClock.lua:55). What the
    engine made meanwhile is collected live on return; anything added on top could double it. Nothing is settled.
  - **Standing-order bench recipes:** 81 covers the work lines; material lines take inputs from the crate through NPC
    Crew's own take, with food ages and tools, so running them N times is not safe.
  - Strength experience for the away blows: NPC Crew throttles `Skills.Add` by time, so a burst would be thrown away.
  - The luck in the axe's wear: a settle always wears the expected amount, never a lucky or unlucky run.
- **Lifecycle walk (all in the mock test):** away 1 hour (1 work hour, 7 trees), a day and a half (20 work hours, logs
  booked on days 1-3), 10 days (7 days, 112 work hours); away only at night (nothing); a reload mid-settle (the same
  trees as without); the area partly loaded (the loaded trees, then the rest once loaded); no trees left (stumps, then a
  wait); yard full, no yard, no rope (logs where they fell); in bed on the night plan (waits, said once, settles from
  6:00); downed (waits); rebuilt by 82_CrewPresence (the old job stops, the new body carries on, no extra trees); job
  changed while away (nothing); two bases (each in its own area); King sleeping at the base (nothing); the axe breaking
  mid-tree (the tree keeps its lost health and waits; with a spare in the bag the spare finishes it); a dulling axe
  (more blows); NoGearWear (no wear); no axe for a day (dropped after 24 h); a multiplayer client (nothing).
  Winter: clear-fell has no season rule in NPC Crew, so the rate is the same.
- **Not checked in the real game:** the frames-to-seconds rate at real frame rates; `toppleTree()` and the damage-check
  getters called from Lua (read in the game jar, not run); the Lua names `CharacterTrait.AXEMAN` and
  `WeaponCategory.AXE` (without them Axeman is not counted; NPC Crew never gives a crew member that trait); LogStacks4
  placed by this file next to NPC Crew's own; `getMinutesPerDay` and `Haul.MaxCarry` read in a real save.
- Test: `tests/chores/crewawaywork_test.lua` (102 checks, 21 mutations), with the real 76 for the books.

## The Crew economy window (76_CrewEconomy)

Empire menu > Crew economy. One wide window (1180 x 720), a header and two tabs.

- **Header:** crew count, how many are working, idle, unwell and away; meals eaten a day (7-day average, by calories
  with 84: "Food: 3 meals a day (7-day), food for about 1.4 days (6,120 kcal in storage)"), and how many days the food
  the crew may eat in base storage lasts the whole crew at 2 meals a day each (red under 3 days); the top three goods
  per day; the water drunk, in litres ("Water: 1.3 l today, 4.8 l a day"). A "Work days: ON/OFF" switch at the right.
- **Workers tab:** one row per crew member: name, job (trade and bench tier, or base job), status (working on what, or
  idle / unwell / away and why: "points spent", "shelves full", "no materials", "short of materials", "starving", "no
  bench"...), trade skill and days to the next level, work points today and left, wellbeing with its reasons, and what
  she made today and in the last 7 days.
  Pick a row and the right side shows her job box (every trade and base job; hers says "(now)") with **Assign**, and her
  standing order: each line with its keep target, what is in stock, work line (points per batch) or materials, and a
  warning when her bench tier is too low. **Set keep**, **Up**, **Down**, **Take out**, and **Add line** (work lines first).
  Assign uses the same doors as "Give the crew jobs": NPC Crew's own profession change for a new trade, then a free
  bench (or one taken over from an old, parked trade), her crate, a standing order and Auto; or the base job's order.
  When it can't, the window says why in her words (mid-craft, busy, outside a base, no free bench...).
- **Economy tab** (redesigned 2 Dec 2026; the rows come from `84_CrewLedger.lua`, see "The Economy tab's ledger"
  below): what the crew bring in for free, where each good goes, and what the benches make from what.
  - **Top line:** "A day, 7-day average (today small under it). 12 crew, 4 here most of the week." "Here" is near you
    (76's hourly samples): NPC Crew only runs crew within about 70 tiles of you and stops their hunger while away, so a
    big crew with few here eats little. When that is why the food number is low, the line adds "Food: crew near you
    33% of the time." and its hover has the full reason (76's foodWhy and foodWords).
  - **Comes in free:** one row per good the crew gather or scavenge: fishing, logging (the forester and the wood
    yard), farming, animals (eggs, milk), and each salvage trade's finds ("Scavenged (salvage)"). Each
    row: the good and where it comes from, how many a day (today small under it), a bar split by where it goes (eaten,
    each bench in its own shade, banked), stock, and its state. Each bar is scaled to that good's own flow,
    never to the biggest good. An amber mark on the bar: more goes out than comes in, the rest comes out of stock.
    Order: "Food (all kinds)" first (eaten = 76's meal count, the number the header shows, and "13 meals a day" under
    its name), then each food, fuel, then the rest by flow. Past 8 lines the rest fold into "and N more, all
    building up" with **Show**; rows that are short or drawing down always stay, and a sweet found once folds before
    the logs do.
  - **States:** building up (green), steady (grey), drawing down with the days the stock lasts (amber), short at 3
    days or less (red). A surplus is never red. Days are counted only for food as a whole and for a good a bench or
    a job works: one food on its own never counts down, since the crew eat whatever food there is (a lollipop they
    snack on shows "drawing down", never "used up in 2 days"; the Food row counts the days for all of it). A bench row's state is its own good's; the material that runs
    down first is the coloured line under it, and that row moves to the top with a stripe in the material's colour.
    One wording per list: when one row's "drawing down, 12 days" does not fit the column, every row says "12 days
    left".
  - **Water** (2 Dec 2026): its own section after Comes in free (water is drunk, not gathered for the benches), one
    row "Water (litres)" (84_CrewLedger.waterRow) on the same columns: where it comes from ("from the taps", "from a
    well", "from storage", and "Carrying water" when a member carries it), the litres the crew drink a day with today
    small under it, a bar of what is drunk ("drunk 16 l"), the stored litres, and the state: "taps: endless" / "a well:
    endless" (green), "3.3 days left" (amber under 5 days, red under 2: the Hands off card's FOOD_CARD_DAYS and
    FOOD_RED_DAYS), "not read yet". Its hover: "The crew of 8 drink 16 l a day; 8 l so far today." plus the taps, the
    stored litres and their days, and what the carriers bring in.
  - **Food under realistic hunger (84_CrewHunger):** the Food row's second line is the meals by calories, "16 meals a
    day (17,600 kcal)" or as much of it as fits (76's `kcalAvg` over `EmpireCrewHunger.meals`, 1,100 kcal a meal), and
    its days left are 76's `foodDays()` (the calories in storage over the whole crew's need, read once by 76's
    `economy()`, never again by the tab). Which way it goes is pieces in against pieces eaten (76's item count), so
    the row is named "All food (pieces)" (its a day, stock and bar count pieces; the hover says a meal is 1,100 kcal,
    so several pieces can make one): a crate filling up is building up and never red; otherwise 3 days or less is
    short (red), more is drawing down with the days. The hover has the calories in storage and the crew's need a day.
  - **Made at benches:** a stopped chain first, as a card: where it stopped, the reason in red, and its button when
    there is something to open (the Animals tab, Best jobs). Then one row per good a bench makes: "Log 4, Nails 2 ->
    8" a day (on a narrow window the materials are cut, "-> 8" never), stock, and the material that runs down first
    ("Log: short, under a day left"). With the production chains off the tab says so and still lists what each trade
    made.
  - **A good's detail** (click a row; **< Back** returns): stock and state; COMES IN by job with who did it ("Fishing
    Charles"); **You / other**: the change in stock since the day's first count minus everything booked in and out, a
    day (what you haul in or take out, what spoils, what nobody books; "not counted yet" for the first half day, "not
    stored" for water and milk; more than was booked sits under COMES IN, less is listed in amber under GOES OUT, and
    each section's total counts it, so the lines add up); GOES OUT: eaten, drunk, each trade and what it made
    ("Carpentry -> plank", with who); STANDING ORDERS: the keep lines that pause a bench, each with whose order it is
    and, for a line that only uses this good, what it uses ("Plank keep: 200, have 140 (Sam's order)", "Wooden Crate
    keep: 4, have 1; it uses plank (Sam's order)"; **Set keep** opens that member's standing order on the Crew tab
    with the line picked); and when it runs down, "Short of egg? Add an animal keeper." with **Best jobs**.
- **Hands off tab:** the switch (the same one as "Crew hands off" in the Empire menu) and one sentence on what it does.
  Amber cards are what only you can do, each with the button that helps: food for under 5 days ("Food for 3.4 days:
  ..."; red under 2 days, and the tab's badge turns red: Best jobs), no collection or manure crate, goods with no
  storage that has room, a pen two crew bases share (Open the Animals tab), a pen with no keeper (Best jobs). With 5
  days or more, the food is one line at the top ("Food: for 9 days (... in storage, the crew of 4 eat 8,800 kcal a
  day)"). Then the
  crates (which box, set for you or by you), the pens (keeper, raking, troughs) and what was filed lately. Filing runs
  only while you are in your Empire base.

How the books are kept: meals are **counted, not estimated**. NPC Crew's eat calls (Routine.EatFromInventory /
EatFromContainer) take the food out of a container and call Storage.TellServerRemoved for it; the window books the item
seen inside the meal, with its calories (`r.kcal`; a piece eaten in part books only the calories it gave). A meal whose
item was not seen is booked as "food (kind not seen)". With 84 the food line counts meals by calories (1,100 kcal a
meal); a day booked before 84 (pieces, no calories) is left out of the calorie average. Drinks are counted from
Routine.DrinkFromInventory and DrinkAt. Goods and materials are booked when each batch starts (75's TakeInputs hook).
The books keep today and the 7 days before (ModData "EmpireCrewEconomy"). The average is over the whole days on the
books, so the first day shows today's numbers only.

## The Economy tab's ledger (84_CrewLedger, 2 Dec 2026)

**THE RULE, said three times (King, 1 Dec 2026: "the economy UI still arent good"; 1 Dec: "like it just doesnt look
sright beacuse right now wit like over a dozen crew its showing consuming0.8 food a day"; 2 Dec 2026: "and also the
economy still dont make sense... like a day shows zero... and i literally say someone fish up fish yet i checked in
economy but shows no plus food... its so fucked... a lot is still so confusing like do you see it yourself?").** Every
number on the tab matches what King just saw happen in the game: a fish caught shows as food coming in that day, and
no day reads zero while the crew worked. The tab is not done until someone has looked at it in the real game, on a
copy of King's save, next to what the crew actually did. Mock frames alone don't count.

King: "i want to see what is consuming what is naturally generated for free from scavenging type crews". Every
number on the tab is booked as NPC Crew hands a good over, never guessed afterwards. The wraps are on NPC Crew's
public table fields, looked up at call time, each installed once; a second wrap books nothing twice. The console says
once which are on: "5 of 5 NPC Crew deliveries booked (catch, harvest, eggs, logs, water)".

| What | NPC Crew call (file:line) | Booked as |
| --- | --- | --- |
| A fisher, farmer, animal keeper or forester putting a good into the fish, yield, intake or dung crate | `BanditsNPC.Storage.MoveItem` (Storage.lua:557); the crate's role from `Production.CrateRole` (Production.lua:6068) | that job's good, 1 per item moved. Tools, bags, vessels and seeds are not counted |
| Fish the catch-up puts straight into the crate | `BanditsNPC.Fishing.Deposit` (Fishing.lua:2181) | fishing |
| A bundle of logs stacked in the wood yard ("holzplatz") | `BanditsNPC.Persistence.Consumed` (ForestJob.lua:4574, :4613) | logging, each kind in the bundle. Covers the forester's own trip and the wood yard's carry spells (82) alike |
| The water carrier filling a barrel; the animal keeper's milk barrel | `BanditsNPC.Water.PourInto` (Programs.lua:7609, Water.lua:3141) | water measured in the barrel, kept in drinks of NPC Crew's 1.2 l (Routine.lua:1847) and shown in litres; milk in litres |
| Eggs put straight into the crate or left at its door | `BanditsNPC.Livestock.NestCollect` (LivestockEggs.lua:918) | animal keeping. Eggs carried in the bag are counted when they go into the crate |
| A batch with no materials on a scavenging line (75's SCAV) | `EmpireCrewEconomy.noteJob`, wrapped (its body untouched) | scavenged, by trade |
| A batch with materials | the same wrap | which trade used which material for what |

Gathered goods go into 76's day records (`got[job][item]`) through 76's own `EmpireCrewEconomy.noteGathered`; 84
never writes 76's records (an older 76 without it: nothing gathered is booked, and the console line says so). The
rest is kept in ModData "EmpireCrewLedger" per day and pruned with 76's 8 days.

**The daily count:** on the first game hour of a day the ledger notes what the base holds of the 60 busiest goods
and the food the crew eat. It uses the reads already made (75's crew-base read, else 31's base index), never a
storage read of its own. "You / other" compares against it.

**Not booked** (they show in "You / other"): milk in buckets, eggs picked off the ground
(`Livestock.GroundCollect`), foraging (NPC Crew has no forage job), anything you haul by hand.

Tests: `tests/chores/crewledger_test.lua` (the hooks against a stand-in of NPC Crew's tables, the rows, the fold,
the snapshot and You / other, a good's detail, the lifecycle cases, and mutation probes: a bar scaled to the biggest
good, a surplus shown red, days left on an unused good, a delivery booked twice), `crewui_test.lua` (the tab laid out
at every text size and window size, by clicks), `crewecon_test.lua` (the top line's food reason).

## Realistic hunger: 2 meals a day (84_CrewHunger, 2 Dec 2026)

King (asked how much the crew should eat): "Realistic, 2 a day". NPC Crew 3.14.93.1 raises hunger 1.2 a game hour
(x NeedsRateMult, x an affinity factor from 1.0 down to 0.6) and takes 100 off for any piece of food, a crisp the same
as a pot of stew: a member ate one item every 2.4 days. 84 changes that for King's recruited crew only, by wrapping NPC
Crew's functions (nothing of NPC Crew is edited). All the numbers are in 84 (`DAY_KCAL`); 76, 80 and 81 read them.

- **One number:** `DAY_KCAL = 2200` a game day, in 2 meals of 1,100 kcal. Hunger rises 140 points a day (5.83 a game
  hour): twice from NPC Crew's eat point (70) to 0. A hunger point is 15.7 kcal.
- **The rise:** Needs.Update is wrapped; while it runs, `Rate.hunger` is set so the rise is 5.83 an hour whatever
  NeedsRateMult and the affinity factor are (both divided out), then put back. NeedsRateMult 0 stays NPC Crew's "needs
  off": nobody gets hungry, the food card says so, and no food is counted as eaten.
- **A meal:** Routine.EatFromInventory (the bag) and EatFromContainer (a food crate) are wrapped; one call is one meal.
  The member eats piece after piece in NPC Crew's own order through NPC Crew's own call until the calories cover the
  hunger (hunger x 15.7 kcal), at most 40 pieces. Needs.Reduce is wrapped: NPC Crew's -100 right after the meal (within
  1 s) becomes the meal's calories in points (kcal x 140 / 2200). A relaxing member (eat point 40) eats smaller meals
  more often: the same 2,200 kcal a day.
- **Part of a piece:** a food holding more than the member still needs is eaten in part, the vanilla way:
  `Food:multiplyFoodValues(1 - part)`, the call vanilla's ISAddBaitAction makes, which scales hunger, calories and the
  nutrients. The rest stays where it was (a 5,000 kcal stew feeds four and a half meals). Vanilla's crumb rule: a rest
  worth less than 0.01 hunger is eaten too. A part from the bag is written to the member's saved bag the way NPC Crew
  writes a bait portion (Persistence.ConsumedUse field "h"). When the piece does not shrink, it is eaten whole.
- **Food with no calories:** NPC Crew's own full meal (-100), and the meal ends with it.
- **Nothing left:** the hunger stays up, and NPC Crew ends the routine itself. A crate with no food at all used to give
  40 points a pass for nothing; it now answers "refused" (NPC Crew's own no-credit end) and the spot counts as an empty
  food spot (Routine.IsDeadFood) until food is in it again (looked into at most every 5 s, 64 spots remembered).
- **Hunger 100:** NPC Crew does nothing at 100 ("needs in this mod have NO mechanical consequence", Routine.lua). The
  profile says Hungry from 45 and Starving from 75; 75_CrewWork lowers wellbeing and gives no work points from 90.
- **Thirst:** realistic too since 2 Dec 2026, 2 l a day (84_CrewThirst, next section).
- **Books (76):** each piece is booked with its calories (`noteAte(..., kcal)`), a part with its calories only. The
  food line reads "Food: N meals a day", with the calories in the hover. `M.economy().food` carries `kcalToday`,
  `kcalAvg`, `stockKcal`, `needKcal` and `crew`; `M.foodKcal()` is the calories of the food the crew may eat in base
  storage (cached as the stock is), `M.foodDays()` the days it lasts the whole crew.
- **Hands off food card (76):** "Food for N days: ... in storage, the crew of N eat ... a day." Under 5 days it is a
  card with a Best jobs button; under 2 days the card and the tab's badge are red.
- **Away (81):** the same meals, by calories, from base storage (see While you're away).
- **Multiplayer:** nothing is installed (the server eats).
- **Console:** once a session, `[EmpireCrewHunger] realistic: 2 meals a day (2200 kcal), 5.83 a game hour,
  NeedsRateMult 1` (or "NeedsRateMult 0: NPC Crew's needs are off, the crew never get hungry"); a function it could not
  find is named on the same line ("-- not found: ..."). Then at most one line a member and kind a game hour:
  `meal: Luca ate Tinned Beans + 2 more (1200 kcal) from the crate at 5,5,0` (or "from own bag"); `no meal: Luca at
  5,5,0: only food it may not eat there (...)` (or "no food there any more", "nothing left in the bag it may eat"); and
  once a member is 10 past the eat point with no meal, `hungry: Luca hunger 84 (eats at 70), last meal 6 h ago: ...`
  saying what the routine is doing: eating, on the way to food at x,y,z, busy with another need, "no eat routine:
  mid-job (NPCWork); NPC Crew eats between batches", or no food spot it may use.
- **Sealed food:** see Common sense first. Cans open with a can opener or a sharp knife in the bag or a crew base box;
  jars and pull-tab cans by hand.
- **"hungry" on the crew's day line is not starving:** 75's day line says hungry from 50, under NPC Crew's eat point
  (70), so a member who eats normally reads hungry about 3 hours in 10. NPC Crew lets a bench worker eat only between
  batches (Routine.MidJob while a batch runs); the "hungry:" console line says when that is the reason.
- **The day of a member (lifecycle):** awake and working, hunger rises 5.83 an hour and the member eats at 70 (about
  every 12 hours); asleep in bed (81_CrewSleep) hunger keeps rising as NPC Crew's Update runs while the body is loaded;
  away or unloaded, Update skips the time (no body) and 81 charges the days by calories when the body is back, never
  twice (settled days join the granted days); after a reload the hooks are put on again at load (idempotent) and a
  part-eaten bag piece comes back from the saved "h"; out of food the member stays hungry, and at 90 earns no work
  points until food is in storage again. The food card counts NPC Crew's own crew list (Squad.Collect).
- Test: `tests/chores/crewhunger_test.lua` (118 checks, with mutations; section 5: sealed food and the console), plus
  the H section of `crewcatchup_test.lua`, the food line and one food-days figure of `crewplanner_test.lua` and the food
  card and cans to-do of `crewui_test.lua`.

## Realistic water: 2 l a day (84_CrewThirst, 2 Dec 2026)

King: "yes make water realistic", done the way hunger was. NPC Crew 3.14.93.1 raises thirst 2.0 a game hour
(shared/BanditsNPCNeeds.lua:34, x NeedsRateMult, x the affinity factor, :481-482), a member drinks at 70 (40 while
relaxing, BanditsNPCRoutine.lua:685-695), and each drink takes 100 off whatever it held (BanditsNPCPrograms.lua:5155
from the bag, :5261 at a water spot): about 0.6 l a day. 84_CrewThirst changes that for King's recruited crew only, by
wrapping NPC Crew's functions (nothing of NPC Crew is edited). All the numbers are in 84_CrewThirst; 75, 76, 78 and 81
read them.

- **One number:** `DAY_LITRES = 2.0` a game day. NPC Crew's own litres for a thirst point: its drink at a source is
  1.2 l at thirst 100 (Routine.lua:1847), 0.012 l a point (`L_PT`). Thirst rises 166.7 points a day (6.94 a game
  hour); a drink at 70 is 0.84 l: about 2.4 drinks a day, one about every 10 hours. Relaxing (drink point 40): drinks of
  0.48 l, more often, the same 2 l.
- **The rise:** Needs.Update is wrapped; while it runs, `Rate.thirst` is set so the rise is 6.94 an hour whatever
  NeedsRateMult and the affinity factor are (both divided out), then put back. NeedsRateMult 0 stays NPC Crew's "needs
  off": nobody gets thirsty and the water card says so.
- **A drink at a water spot:** Routine.DrinkAt already draws 1.2 l x thirst / 100 (Routine.lua:1847-1849) out of a
  barrel (moveFluidToTemporaryContainer) or a sink (useFluid, :1785). The source is measured before and after; NPC
  Crew's -100 right after it (Needs.Reduce, within 1 s) becomes the litres in points. A barrel with 0.3 l left gives
  25 points and the member stays thirsty (45); NPC Crew's next pass finds the barrel empty (CleanWaterAt false,
  MarkDeadWater for 2 minutes) and ends the routine, so nobody walks back to it. A tap on running water, a well and a
  lake don't go down: there the litres NPC Crew asked for count.
- **A drink from the bag:** Routine.DrinkFromInventory runs with `DRINK_SIP` set to the litres still needed (NPC Crew
  reads it at call time, Routine.lua:1517, :1733), bottle after bottle in NPC Crew's own order (DrinkInInventory: the
  least full first, :1702), at most 8 bottles, until the thirst is paid or the bag is dry. NPC Crew still leaves its
  0.05 l in each bottle (`DRINK_FLOOR`, :1522). NPC Crew's -100 becomes the litres drunk in points.
- **The water really leaves:** the barrel, the sink, the barrel a sink is plumbed to, the bottle. NPC Crew's own calls
  take it out; nothing in 84_CrewThirst moves water.
- **No water:** NPC Crew's own rules, unchanged, no penalty added. An empty source answers "empty" and is marked dead
  for 2 minutes (Routine.lua:25-46); CleanWaterAt calls it "none" (:1605-1690), so it is not picked again. No clean
  spot and a dry bag: NPC Crew's bark "I'm thirsty, but there's no clean water here and nothing to drink in my bag."
  and no walk (:1117-1134). At thirst 100 NPC Crew does nothing ("needs in this mod have NO mechanical consequence",
  :255-262). 75_CrewWork gives no work points from 90, now with its own words ("Too thirsty to work -- needs water
  first.", 76: "resting: too thirsty to work, needs water"), about 13 hours after the last drink (45 hours before).
- **Books (76):** every drink (any member) is booked in litres: `noteDrank(brain, day, litres)` adds `r.water` (litres)
  and `r.wn` (drinks with litres). 76 holds its own drink count back while 84_CrewThirst's call runs (`_busy`), so a
  drink is booked once. A drink booked before this, or one whose litres could not be read, counts as 1.2 l (`litresOf`,
  the unit 84_CrewLedger has always used).
- **One water figure** (2 Dec 2026, "what the windows say must match what the crew do"): `EmpireCrewEconomy.waterOf`
  (76) makes the window's water once, in `economy().water`: `perDay` is 84_CrewThirst's model, the crew x 2 l (0 when
  NeedsRateMult is 0), or without 84_CrewThirst the books' 7-day average (today's before a whole day); `today` is the
  litres drunk so far today, from the books. Every place reads it: the "Water" tile ("16 l a day"; "taps: endless" or
  "a well: endless" when they run, never a number that looks like stock; "needs off"; "not counted yet"; its hover:
  "The crew of 8 drink 16 l a day; 8 l so far today." and the taps, or the stored litres and their days), the Hands off
  card or line (the window hands it `econ.water`), the Economy tab's Water row, and 76's header text (not drawn; "Water: 8 l today,
  16 l a day"). The water the carriers bring in is only in the row's "Carrying water" and its hover, never the a-day
  figure. crewui_test section W draws both tabs from one state and checks the figure is the same in every place.
- **How long the water lasts** (`EmpireCrewThirst.days()`): a tap on running water (getFluidAmount 10000, NPC Crew's
  W.ENDLESS_CAP, Water.lua:2136, :2242) or a well among the base's water spots: free and endless. Else the clean water
  in the base's water spots (NPC Crew's `SpotsCached(site).bathroom`, as last scanned, never a scan: barrels) plus
  clean water in bottles in base storage (75_CrewWork's one storage read sums each type's litres, `e.water`, through
  `EmpireCrewThirst.itemLitres`: Water or CarbonatedWater, clean by NPC Crew's FluidClean), over 2 l x the crew (NPC
  Crew's Squad.Collect, the away members too). Counted again at most every 5 s. Not counted: a sink, toilet or bath
  (the pipe flag): after the shutoff it reports its leftover (20 / 20 / 100 l in NPC Crew's notes, Routine.lua:1775),
  and when plumbed the level of its barrel, and the two can't be told apart, so the card errs on fewer days; dirty
  water; a lake (tainted).
- **Hands off water card (76):** right after the food. "Water for 3.3 days: 53 l stored, the crew of 8 drink 16 l a
  day." Under 5 days it is a card that needs you (no button: only King can fill barrels or bring water); under 2 days
  it is red. Nothing at all: "No water for the crew: none stored, no running tap or well; the crew of 8 drink 16 l a
  day." (red). 5 days or more: a Water line, "for 26.6 days (426 l stored, the crew of 8 drink 16 l a day)". Taps:
  "the taps run: free and endless"; a well: "a well: free and endless"; needs off: "NPC Crew's needs are off: the crew
  don't drink"; before 75's first read: "storage not read yet". The card's tip: "Each crew member drinks 2 l a day.
  Counted: clean water in the base's barrels and in water bottles in storage. Fill rain barrels or bring water. Taps on
  running water, or a well, are free and endless."
- **Away (81):** the same: 166.7 a day, each drink at a base water spot paid by its litres (a barrel's last part pays
  its points only, then the next spot), clean water only (NPC Crew's CleanWaterAt), booked in litres on its day.
- **Multiplayer:** nothing is installed (the server moves the water).
- **Console:** once a session, `[EmpireCrewThirst] realistic: 2 l a day, 6.94 a game hour, NeedsRateMult 1` (or
  "NeedsRateMult 0: NPC Crew's needs are off, the crew never get thirsty"); a function it could not find is named on
  the same line ("-- not found: ...").
- **The day of a member (lifecycle):**
  - King at the base, awake: thirst rises 6.94 an hour; a drink about every 10 hours at the nearest clean spot, or
    from the bag.
  - King asleep: the crew sleep 22:00-6:00 (81_CrewSleep). NPC Crew's Update runs while the bodies are loaded and
    thirst keeps rising in bed (only fatigue stops): 8 hours add 55.6, so a member who lies down above 44 is at 100 by
    morning (NPC Crew does nothing at 100; 75 gives no work points from 90 until the member drinks). Hunger works the
    same way.
  - King away (bodies unloaded): Update skips the time without a body; 81 charges the days when the body is back, by
    litres from the base's water spots, never twice.
  - A member with no body (away, a far post): the need is frozen; the card still counts the member, who drinks on
    return.
  - Reload: the hooks go on again at load (idempotent); a drink's points wait 1 s and are not saved; thirst is NPC
    Crew's own saved need; the books are in ModData.
  - Taps on vs off (King's save shuts water and power on day 120): before, a tap on running water is free and endless
    and the card says so. After, the taps give their leftover and go dry; the card counts the barrels and bottles and
    says how many days. Rain barrels are the long-term water.
  - Barrels frozen in winter: NPC Crew has no frozen-water handling in its water code (Routine, Water); 84 counts a
    barrel by its fluid amount. Not seen in the game whether B42 freezes a barrel or stops drinking from it.
  - A new base with no water: no spots and no bottles: a red card "No water for the crew"; the crew drink from their
    bags, then bark and stay thirsty, and do no work from 90.
  - Fast-forward: the rise is per game hour (dtH), so it follows game time at any speed; drinks happen on NPC Crew's
    routine passes.
- Test: `tests/chores/crewthirst_test.lua` (96 checks, 22 mutations), plus the W section of `crewcatchup_test.lua`, the
  water read in `crewpipes_test.lua`, the litres in `crewecon_test.lua` and `crewledger_test.lua`, the thirst gate in
  `crewwork_test.lua` and the water card in `crewui_test.lua`.

## Work areas (63_CrewAutoJobs + 78, 1 Dec 2026)

The Crew economy window's **Work areas** tab is where every place the crew work is drawn, seen, given a worker and
deleted. It drives NPC Crew's own tools and doors; nothing of ours goes into NPC Crew's windows.

- **Left:** the bases (when there is more than one), then the kinds: Clear trees, Plant trees, Wood yard, Fishing spot,
  Farm field, Animal pen, Water run. Each card says how many areas it has and how many nobody works; the tab's badge
  counts those.
- **Right:** one line on what the kind does, its Draw button, then its areas (name, size, how far from the base, who
  works it), each with **Who works it** and **Delete** (which asks once more).
- **Draw** opens NPC Crew's own drag tool (the forest tool for clear, plant and yard; the area tool for fish and farm)
  and the window steps aside. Finish opens it again on the new area with its worker pick open (NPC Crew's own "start
  now?" question is closed: the worker is picked here). Esc opens it again with "Nothing drawn.". A farm field never
  opens the crop window: the crop and produce crate are picked for you.
- **Who works it** lists the crew of that base, best fit first (foresters first for tree areas, the member a refusal
  came from at the top). A pick gives the area and starts the work through NPC Crew's own calls in its windows' order:
  ForestAssign, then RequestOrder and ApplyOrder for trees; OrderFish; RequestFarm; RequestLivestock; WaterAssign, then
  OrderWater. When the member is mid-job or on a shift plan, NPC Crew asks first.
- **Only in NPC Crew's windows:** pens are drawn with the game's own animal zone tool, so their button opens NPC Crew's
  Animals tab; a water run's places are picked in NPC Crew's water window. Fish crate (its Fishing tab) and Boil spot
  (its boil window) are buttons on their kinds. Pens and water runs still list here and get their worker here; water
  runs delete here, pens have no Delete.
- **Wood yard:** no worker; every forester ties logs in fours (2 ropes) and stacks them there, the logs of Clear trees
  areas too (82_CrewWoodYard, below), and the logs stay on the ground (nothing brings them into storage). With no yard, a
  planting forester's logs go to the drop crate and into Empire storage; logs cut in a Clear trees area stay where they
  fell. The Wood yard kind always says how full it is ("Wood yard: 12 of 40 spots used.") and why a tile takes no
  bundle; the Clear trees and Wood yard kinds also say when logs wait or rope is short.
- **Forest areas near the base only (85_CrewNearBase, 2 Dec 2026).** A planting or clearing area with a corner more than
  60 tiles past the base area and more than 75 tiles from the beacon shows "too far out, the foresters skip it" after
  its distance, and Who works it refuses it ("That area is too far from the base: foresters work only near it. Draw one
  nearer."). Assign all, Give a job, Best jobs and the hourly pass give only near ones (63 OPEN.forest); a base whose
  forest areas all lie far out refuses with "no clearing near the base: draw one in Work areas".
- A base job refused for want of an area (a forester with no clearing, a fisher with no spot...) gets a button that opens
  this tab on that kind, with that member first. A forester with no area gets "Draw where to clear trees".
- Sorting is no longer offered in the job box (79 files the crew's goods).

Tests: crewsetup_test (63 on the NPC Crew stand-in, tests/chores/npccrew_standin.lua), crewui_test section L (the tab
clicked through on the real 63, 76 and 78), crewjobs_test section 15.

**Not checked in the game yet (Work areas).** The window opening again after the drag tool's Finish and Esc (its Cancel,
then one game tick); NPC Crew's "start now?" question closing after our draw; RequestOrder's own question when a member
is busy; the beacon window opening on its Fishing and Animals tabs; who works a forest area as NPC Crew's UsedBy reports
it; pen names.

## Wood yard (82_CrewWoodYard, 1 Dec 2026)

King: "i defined a log zone but the workers arent bringing the logs there and packing it nicely". NPC Crew's clear-fell
never picks anything up (ForestJob.lua:4078, "they lie where they fall") and deletes the area when the last tree is
down. Its forester gathers, ties and stacks in the wood yard only inside a planting area, and a planting area plants.

**How.** NPC Crew's own forester does the carrying. While a forester of the base works, the forester's planting area is, for that
pass, the rectangle of a clear area whose logs need carrying. 82 wraps six public NPC Crew calls, looked up at call time:
`ZombiePrograms.NPCForest.Main` (whose pass it is), `Forestry.Zone` (the carry area), `Forestry.ClearZone` (none in that
pass: felling waits), `Forestry.Spots` (no planting spot in the carry area), `Forestry.IsFullGrown` (no ripe tree in that
pass) and `ForestZones.FinishClear` (the finished area's rectangle and name, kept in ModData "EmpireWoodYard" before NPC
Crew deletes it). Everything else is NPC Crew's own job: bundles to the first yard tile with room, rope from the forester's bag or
its crew bins and collection crate, twigs and other litter by its per-item pick-up rules, the rest handed in.

**Nothing is planted.** F.Plant has one caller in the job (ForestJob.lua:5047), inside step 4's `if spot then` (:4856);
`spot` comes only from freeSpot (:2208), whose only list is F.Spots(zone) (:2218). For the carry area that list is empty,
so step 4 is skipped whole. A carry area with the exact rectangle of a planting area is never used (freeSpot's memo is
keyed by the rectangle). Planted trees standing in a carry area are not felled (IsFullGrown says no in that pass).

**When.**
- A clear area still being felled: a carry spell starts at 16 loose logs (4 bundles) when there is rope for a bundle and
  a free yard tile. It ends when under 4 logs are left, rope or yard room runs out, after 2 game hours, or after 30
  game minutes with nothing moved; felling goes on. A bundle in the bag or lying in the area is always carried first.
- A finished clear area (up to 16 per base): carried until no log, bundle or litter NPC Crew would pick up is left and
  every tile is loaded, then forgotten. 30 minutes of nothing moving rests it 30 minutes; 6 such rests in a row with all
  of it loaded: forgotten, the logs stay.
- No wood yard: nothing is carried; a yard drawn later starts it. A clear area King deletes is forgotten (deleting means
  stop).

**Rope.** 2 ropes tie 4 logs (NPC Crew's ROPES_PER_BUNDLE and LOGS_PER_BUNDLE). Carrying starts only with rope for a
bundle: without it NPC Crew would send every log but one heap of 4 to the collection crate (FJ.holdLogs, FJ.logKeep).
69's hourly tools pass tops the forester's bag up from Empire storage to what the logs need (2 per 4 logs waiting, at most 16, NPC
Crew's MAX_ROPE_TRIP), nearest box first, while the bag stays under 3/4 of the carry limit and while NPC Crew's own
store can't tie a bundle. Under 4 logs left in a finished area need no rope: NPC Crew hands them in to the collection
crate. No rope in Empire storage: one console line, a note under Wood yard in Work areas, a Needs you card in Hands off.
The rope run rides on 63's hourly pass, so it needs the Empire menu's "Crew auto jobs" switch (on by default); with it
off and logs waiting for rope, the note and the card say so.

**How full (2 Dec 2026).** King: "it says wood yard is full even when i had a decent sized area drawn". The cause, from
the code: NPC Crew's F.FreeYardTile (Forestry.lua:1688) offers a tile only when its square is loaded, so with King more
than about 70 tiles from the yard every tile reads as no room, and 82 took "no free tile" for "full" (Lucy Price,
f:38472, 120 logs left as King walked off; Charles Davis, f:42500, about 175 tiles from the yard). Now one look at every
tile (M.census) counts the yard's spots (NPC Crew's 2 bundles a tile, F.YARD_PER_TILE, on every tile a bundle can stand
on) and the bundles on them, and sorts out the tiles that take none: not loaded (too far from King to count), drawn
upstairs with no floor there (the forest tool takes the floor King stands on, ForestCursor.lua:375), a tree, a wall or no
floor, covered (NPC Crew's weight rule: logs or other things lie there, F.YARD_WEIGHT). A yard is full only when every
tile is loaded and none has room. Out of sight is not full: one "out of sight" line per forester, the carrying waits, no
full note and no card, and a full mark from before is dropped. The Wood yard line in Work areas always counts: "Wood
yard: 12 of 40 spots used." plus a sentence for each kind of tile that takes no bundle, and "It is full: ..." only when it
is. Ruled out: the 2-a-tile capacity (it is NPC Crew's own, and the yard held 1 bundle all night: rope was short), a
different yard (FZ.Yards gives the base's yards and any one with room is used), bundles against loose logs (only
bundles fill a spot; loose logs lying in the yard make a tile covered), the collection crate (it is in the base).

**Situations.** Yard full: the bundle in hand goes to the collection crate (NPC Crew's rule), no more carrying
starts, a note and a Needs you card ask for a bigger or second yard (no tile can take one: "draw it again on open
ground"; tiles covered: "clear what lies there"). Yard out of sight: nothing is carried until King is near enough for
it to load. Yard too far: NPC Crew refuses it when drawn. A finished clearing far out from the base (85's rule) is
forgotten with one line and its logs stay where they lie; no rope is asked for it. Two
foresters: both carry the base's areas; NPC Crew's claims split the tiles; rope notes are kept per forester. No axe:
carrying needs none. Unloaded part: the area is kept until it has loaded and is empty. Save and reload mid-haul: the
finished areas are in ModData; spells and notes are worked out afresh; a bundle in the bag is still carried to the yard.

**Console.** `[EmpireWoodYard]`: on at load; an area remembered ("Lakeside is clear: 22 logs to carry to the wood
yard."); a spell started or ended with the reason; per batch, at most every 30 game minutes per area: "Lakeside -> wood
yard: 3 bundles (12 logs) stacked in the wood yard, 10 logs left there (Hal). Short: nothing."; an area done or given
up; rope short. 69 adds "[EmpireWoodYard] Hal: 6 ropes from Crate at 6120,5230 for the wood yard (2 ropes tie 4 logs)".

Single player only. Tests: woodyard_test (16 scenarios on an NPC Crew forester stand-in, 22 mutations; sight is
Lucy's case, census the tile kinds, farpatch Charles's far clearing), crewtools_test SC.rope (69's rope run, 5
mutations).

**Not checked in the game yet (Wood yard).** All of it against NPC Crew 3.14.93.1 in a real save: Bandits looking
`ZombiePrograms.NPCForest.Main` up on every call; NPC Crew's job in a carry area with wild trees still standing (the
stand-in walks its control flow, not its walking, claims or timing); a forester on a shift plan with a forest block
(Schedule.Apply reads the areas itself); walking times with bundles to a far yard; old clear areas made before this
version (spells only, no memory until they finish under 82); the census against the real engine's squares (an upstairs
yard: a square with no floor, or no square at all; the weight rule on a real yard).

## Sleep and beds (81_CrewSleep, 1 Dec 2026)

King (1 Dec): "NPCs arent going to bed and sleeping at night... coudl we have each NPC literally claims a bed and bed
influences their happiness?" Why they stayed up: NPC Crew sends a member to bed only while they stay or relax with
fatigue 30+ (shared/BanditsNPCRoutine.lua:239-249, Routine.SleepCheck). Anyone on a job worked on until fatigue 90.

- **Night = Sleep on NPC Crew's own shift plan.** From 22:00 (no new start from 5:00) a member at a crew base on a job
  (bench, sorting, fields, animals, fishing, trees, water) or relaxing gets Morning and Evening = that job, Night = Sleep
  (Schedule.SetType only where a block differs, then Schedule.SetEnabled(true); Schedule.lua:267, 184). NPC Crew's sleep
  block walks them to their bed (Schedule.lua:1890-2005) and its shift wake gets them up at 6:00 (Programs.lua:5304).
  At 6:00 81 switches the plan off instead of starting the morning block (a wrap of Schedule.Apply, Schedule.lua:2243):
  SetEnabled(false) gives back the job they had, and a member who was on Auto gets Production.SetAuto back (the sleep
  block clears it, Schedule.lua:557). A plan of ours still on by day (a reload) is switched off on the ten-minute look.
- **Never touched:** a plan King switched on or whose blocks he changed (his from then on), followers, guards, crew
  told to stay, the downed, anyone in a vehicle, crew not his to command (MayCommand), crew with no body loaded. A plan
  switched off at night (Orders tab, or a new order) stays off that night.
- **63 and 80 at night.** 63's busyWhy says "going to bed (up at 6:00)" from 22:00 to 5:00 before the plan is on (at
  22:00 EveryHours runs before EveryTenMinutes), so a "done for today" bench worker is not moved to a base job;
  tradePass leaves a sleeper as they are and keeps their move record; jobName reads a sleeper as their day job. 80's
  keptWhy does not count our night plan as a shift plan King set.
- **A bed each** (brain.spots.bed, set the way the Orders tab sets it, Interact.lua:6178-6182; given up through
  Interact.ClearSpot, Interact.lua:6859). From Base.Spots (BanditsNPCBase.lua:1253) minus King's beds (66), minus a
  scanned bed whose loaded square holds no bed now, minus one someone else is lying in; one member per bed; crew
  quarters first. A bed King gave by hand in the home base is kept and shown "(given by hand)". Looked at every hour,
  at game start, when the window opens (at most every 15 s) and when the quarters change. By day a member in a bed
  outside the quarters moves into a free quarters bed. Followers and guards off a shift plan get none.
- **Crew quarters:** a Work areas kind (63's area kinds) drawn with NPC Crew's zone tool on the kind "empire_quarters"
  (Zones.Set and Zones.KindName wrapped for that kind only), kept in our ModData, not in NPC Crew's zones.
- **Beds line** on the Hands off tab (76): "Beds: 4 of 6 crew have a bed. Build or bring 2 more beds." per base (the
  base's name first when there are two), button Crew quarters. **Card line** (76 workerRows, 78 profile): "Sleeps in:
  good bed, crew quarters", or "no bed of their own yet" in amber.
- **Bed quality changes nothing.** NPC Crew has no mood; its needs have no effect inside NPC Crew
  (BanditsNPCRoutine.lua:258-270) and it reads a bed's BedType only for the player (client/BanditsNPCSleep.lua:264-267).
  In a bed fatigue falls 15 an hour, on the floor 10.5 (Programs.lua:5367, 5313); a shift night ends at 6:00 either
  way. What counts is ours (75): fatigue is 0.3 of the needs score, and a bed of their own in the base (Base.HandState
  "home") adds BED_BONUS 0.1 to wellbeing, which the claims switch on. "A good bed lowers fatigue faster, so more points"
  is not true today; making quality count would be a new rule in 75.
- Console: `[EmpireCrewSleep]`, one line per plan on or off, bed taken or given up, quarters drawn.

Tests: crewsleep_test (81 + 63 + 66 on an NPC Crew stand-in), crewplanner_test scene 13, crewui_test (the card line).

**Not checked in the game yet (sleep and beds).** That every job program calls Schedule.Apply often enough at night
to start the sleep block; the 6:00 switch-off being clean for every job; a bed set this way used like one set in the
Orders tab; the ten-minute and hourly events keeping up while King sleeps through the night; multiplayer (off).

## Changed from the design

- Hunter hides are Base.DeerLeather_Fur.
- Each work line has its own keep target for the one-time switch and Crew jobs' default lines (for example 50 bandages,
  20 venison); the reloader's 5.56 and 7.62x51 lines come first.
- 7.62x51 and the other full-power rifle rounds need a tier-3 bench (the powered press). Mia's tier-1 bench can't make
  them; her row says "needs tier 3".
- A crew death is detected approximately: NPC Crew writes the same roster entry for a death and a dismissal, so a death
  counts when she was hurt or downed at the hour before, or the entry says died.
- Pipelines: the reloader's fallback is "Pick Up Spent Brass" only. Taking apart calibres nobody uses was left out.
- Pipelines: ammo lines run at their old pace while they take parts (5.56: 40 per 10 points; they ran twice as fast
  until King's 1 Dec evening call). Scavenge Gunpowder makes a whole can from its inputs for 5 points, not 3 cans from
  nothing.

## Rules it keeps

- Pipelines off: materials in base storage are never used by work lines.
- Pipelines on: only makers take materials, only from base storage, and only what a batch needs. Finders never do.
- Single player only, like the rest of our crew files.
- No new walking or spawning of people: goods appear through NPC Crew's own batch finishing, like any craft. Rare finds,
  car parts and by-products are filed into base storage by their home, with room (see "Base storage").
- Nothing runs every frame. Pipelines run hourly while the base is loaded. The window rebuilds at most once a second,
  and only while it is open.
- Tools come from Empire storage (King: "the entire empire storage is open for crew for appropriate things"). A
  forester, fisher or farmer whose own search finds no tool for the job (hand, bag, NPC Crew's crew bins and collection
  crate) gets one usable tool of each kind carried from base storage into their bag, nearest box first: an axe (and a
  spade with a planting area), a rod, or what the farmer's status says is missing (bucket, cutting tool, axe, digging
  tool). Same base storage and NEVER list as the restock; never favourites, broken tools or anything in a bag. On the
  hourly pass and right after a job is given (assign, Crew economy window, Best jobs). One console line per tool:
  `[EmpireCrewTools] Charles Davis: Axe from Crate at 6120,5230`. `69_CrewRestock.lua` (tools), `crewtools_test.lua`.
- Every Empire box in a crew base area is the crew's storage. NPC Crew's base jobs look for tools and supplies only in
  their bag, the crew's labelled boxes and the collection crate. So every Empire box inside a crew base area is
  labelled for that base by itself: on the first ten-minute tick after load, then every game hour, wherever King
  stands. Untagged boxes become "misc", fridges and freezers "fresh"; composters never. That covers what the tool fetch
  above does not: saplings, rope, bait, nets, chum, seeds, feed, buckets, fuel. It also covers what hands off files
  into an untagged box. Left alone: boxes NPC Crew already labelled or set to "never touch", and its collection,
  order, fish, yield, manure and ingredient crates. Empire Sort still sorts every labelled box. One console line when it
  labels something: `[EmpireQoL] Crew QoL: auto: labelled 3 boxes for the crew (...)`. `54_CrewQoL.lua`
- **Crew crates never go on an appliance.** Crew hands off (79) puts the collection and manure crates, and 67 the
  produce crate, only on an empty plain Empire box, never on a barbecue, stove, oven, microwave, toaster, coffee maker,
  fireplace, campfire, grill, furnace, forge, kiln, generator or fuel tank. King's 1 Dec log: the collection crate had
  been set to a Barbecue. The words are 54's `EmpireCrewQoL.NOT_STORAGE` (matched in the container type) when 54 is
  loaded, and 79's own copy of the same words always. A crate 79 or 67 set on an appliance in an older save moves to
  the box their pick would choose now, with one console line (`collection crate was on a barbecue, moved to Crate at
  109,100 (empty plain box, 9 tiles from the beacon)`). With no such box it stays, said once (console and halo), and
  moves once a box is placed. A crate King set by hand is his and is never moved. `79_CrewHandsOff.lua`
  (`applianceOf`), `67_CrewAutoFarm.lua`; `crewhandsoff_test.lua`, `crewautofarm_test.lua`.
  (labelAll), `crewqol_test.lua` section D.

## Best jobs (80_CrewPlanner)

King (1 Dec 2026): "auto sort each NPC with job that best efficient the supply chain... from giving NPC bottom work
first like the farmer... and if the job requires me to do things like define areas or build things it will show and let
me know". King (2 Dec 2026): "i can't just one click assign all to best positions right? most needed things... like
right now we have two on foresting... no need". `EmpireCrewPlanner.open(player)` shows the plan; `plan(player)`,
`apply(player, plan)` and `status()` do the same without the window. Single player only. The Empire menu's Best jobs
and the Crew economy window's Best jobs button open the same window.

**One click sorts everyone.** Assign all plans every member again from the most needed job down. A member keeps their
job only when it is still the best place for them.

**The order, per crew base (bottom up).**

1. **Water.** A water carrier, only when the base has a water list.
2. **Food.** Farmer, animal keeper (only with an animal zone), the hunter's work line, fisher, one cook. One food worker
   per 5 crew. One more under 7 days of food, a third of the crew under 3 days, one fewer from 14 days (76's `foodDays`:
   the calories of the food the crew may eat in base storage against the whole crew at 2,200 kcal a day each; without
   84, meals eaten a day against food items in storage). The line reads "Food lasts 6 days (8 meals a day, 52,800 kcal
   in storage)".
3. **Upkeep.** No sorter (King, 1 Dec 2026): Empire Sort keeps the base storage and hands off files the crew's
   crates into it, so nobody is put on NPC Crew's Sorter job (Best jobs or the hourly pass). A member sorting today gets a real job.
4. **Raw materials.** A forester, then the scavenging trades (75's work lines) that have a free bench. A trade the ammo
   chain waits on goes first.
5. **Processing.** The ammo chain's makers: medic (nitre, gunpowder), smith (heads, casings), reloader. One more worker
   for the trade that makes the good the chain is waiting on (75's bottleneck, a good under 3 days), but not while that
   trade is already short of inputs. A missing station or loot is a to-do, not a worker. With pipelines off: the
   reloader only.

**No second one on a job without a need.** One worker per job. Crew left over go, in this order:

1. food when it runs short: up to what the food jobs hold under 3 days of food, 2 under 7 days;
2. the forest when 75 says logs are short (a maker short of logs, or logs the build chain's bottleneck);
3. a needed job that can't start yet: they keep what they do until it can, and King gets a to-do;
4. food by the days: 1 under 14 days or while the days are not known yet, none from 14 days;
5. the raw-material trades with a free bench;
6. crew with no job only: a ready job nobody has.

Jobs stay put (King, 2 Dec 2026): nobody is put on a job as a second one because nothing else is ready, and from 14
days of food nobody is put on food at all (no new food slot, and a food slot is only for the member on it now). A
second one's row says why: "second one: food lasts 4 days", "second one: logs run short". A member left over keeps the
job they do now, and the row says so in one line, "keeps their job: food lasts 41 days" (Assign all prints the same
line on the console); one with no job relaxes ("nothing needs more hands: food lasts 41 days").

**Who gets which job.**

- **Fit.** NPC Crew's own skill for base jobs (farming, fishing, strength for the forester...), 75's trade level for
  trades, +2 when the NPC Crew profession matches (a Farmer on the fields).
- **Staying put.** Staying is worth a level. A member at level 4 or more in their job moves only for 3 levels of gain,
  or when food runs under 3 days. A lower rung pulls a worker from a higher one (food before ammo). Two members swap
  when together they gain 3 levels.
- **Never moved.** Anyone following the player, on guard, told to stay (NPC Crew's Stay), on a shift plan, or not the
  player's to command. They show under "No change" with what they do ("Following you", "On guard", "Staying put").
- **Kept here.** A click on a name keeps that member where they are, until the next click or until they go back to
  relaxing (ModData `EmpireCrewPlanner.pin`). Only this stops Assign all.
- **Given by hand** is the planner's own record (63 can't tell): a job given in the Crew economy window, and a job
  change seen between two looks (each game hour, each plan) that neither 63 nor the planner made, which means NPC
  Crew's own windows. It keeps the morning re-plan off them and no more: Assign all moves them (the row shows it
  first). It clears when the member goes back to relaxing or the planner moves them.
- **Away, unwell or asleep** (outside the base area or not loaded; starving, parched, exhausted, knocked down; in bed
  on 81's night plan, 22:00 to 6:00): planned, and the row says "starts when back", "starts when well" or "asleep
  until 6:00". Busy right now (eating, resting or hurt, in the middle of something, in a vehicle, a bench hand-over):
  planned, starts after. All of them are tried again every game hour for 3 days, and made only if a plan made then
  still wants the move; otherwise it is dropped with one line ("Lucy: stays Forester, the planned move to Fisher is not
  needed now (food lasts 41 days)"). An Assign all whose plan leaves a member where they are drops their waiting move.

**For you to do.** A planned job that can't start yet gets one line saying what to do, where, and who starts then:

- what 63's checks find missing: a farm field, a fishing zone, a forest area, a collection crate (with crew hands off,
  "place an empty box within 45 tiles"), a water list, an animal zone;
- a bench to build or free up;
- the stations 75 says the ammo chain lacks (furnace, forge, kiln, power for the Electrolysis Setup);
- up to two things from 75's wanted list to bring back.

The lines come in chain order, at most 10, one line each. A line gets an Open button when 63's check hands back the NPC
Crew tool.

**Assign all.**

- Every move goes through 63's assignOne: the profession change, the bench, the crate, the standing order and Auto, or
  the base job's own order.
- Members leaving a trade go first. Their bench is handed to whoever takes that trade up (NPC Crew's ReleaseBench).
- One halo, and one console line per member.

**Re-plan every morning** (on by default). At the first game hour from 6:00, at most one member moves, the most needed
rung first, only for a clear gain: an idle member, food short, 3 levels, or leaving a job that has more workers than
the plan wants. Never a member kept here or given a job by hand. One halo, one console line.

**The window.** Built to read in seconds:

- the top line counts the crew by area, one chip each: "Water 1 | Food 3 | Logs 1 | Benches 4 | Waiting 2 |
  Following 1". One row in the heading font, else one row in the body font, else two rows, else as many as it takes;
- one line under it: "6 of 12 crew move, 3 wait for you. 6 to-dos below. Food lasts 2 days." (shorter when narrow);
- one lit line per member who moves: name, now -> planned, a short reason (a wait in amber, a later start in blue);
- "For you to do": one line each, with its Open button;
- "No change (N)": everyone else, quiet, one line each with their skill or the order they are on;
- at the bottom: Re-plan every morning ON/OFF, **Assign all** (the coloured button), Cancel.

When the to-dos are further down, the head says how many and the bottom line says "More below: 6 to-dos (click to
show)"; a click on either shows them. 78's kit and colours, the Crew economy window's text size. It opens sized from
the text height (44 text heights wide, 30 tall, so the game's 2x font gets a bigger window), within 90% of the screen,
and 600 x 440 at the least. It plans again at most every 3 s while open, never per frame.

**Not checked in the game yet (Best jobs).**

- That NPC Crew's own job windows change the program the planner looks at (how a job given by hand is seen).
- That EveryHours fires on the client in single player (63's hourly pass relies on it too).
- The bench hand-over (ReleaseBench) inside one apply, and a waiting taker later finding the bench taken.
- A sleeper's move landing after 6:00: the tests stub 81's bedtime; the real hand-off from 81's night plan back to the
  job, then the pending move, is not seen.
- The window in the game's own fonts: the tests measure a fixed width per character (Small 7, Medium 9, Large 12 px,
  twice that at 2x), so real proportional text is narrower or wider in places.
- Old saves: a job remembered as set by hand no longer locks anyone, and a click made before this version (stored as
  set by hand) is not a "kept here": click the name again.
- Forest areas: NPC Crew keeps no tile range for them, so the to-do names none.

## Crew presence (82_CrewPresence)

King (1 Dec 2026): "i want to be as hands off as possible". Three gaps closed, single player only, all through NPC
Crew's own doors. Console lines are tagged `[EmpireCrewPresence]`.

**THE RULE, said twice (King, 1 Dec 2026, and again 2 Dec 2026: "and many npc are missing didn't we say we fix
this").** Every crew member is in the world and where their job is whenever King is in the base. No member is left
missing, and no member wanders far from the base without being sent (85_CrewNearBase, below: foresters work only near
the base, a far member is reported and brought back). King, 2 Dec 2026, about a forester found about 190
tiles west of the base: "i never sent hm out? he is the forester wtf?". A fix here is not done until King's console
after a real session shows it: no "not rebuilt at their post" giving up after 5 tries, and no member whose post sits
far outside the base unless King sent them. On 2 Dec the 1 Dec fix failed in the real game: NPC Crew refused every
rebuild of members whose post was an upstairs bed (6116,5248,1, 6116,5250,1, 6083,5260,1), "no reason given", 5 tries
each, then gave up. The 2 Dec fix moves such a post to the nearest free floor beside it.
A member who can't be brought back says so on their card, in plain words, with what King can do and a button that does
it. Never a silent give-up.

- **Missing at a loaded post.** NPC Crew rebuilds a missing member only when you stand within 25 tiles of their post
  (BanditsNPCPersistence.lua:9347 RESTORE_NEAR, a local in its sweep). While you are inside an Empire base, a member
  whose post is in that base, loaded, and more than 25 tiles from you is rebuilt after 30 real seconds missing: the
  sweep's own old-id parking, then P.BeginRestore (:5372), the same two steps as the roster card's "Bring here" for a
  member with no body. BeginRestore keeps its checks (warmup, already here, a neutral copy, a safe tile, the copy
  net). Followers, downed, riding and pending members are NPC Crew's. Within 25 tiles, or taken at save (the sweep
  builds those at any distance), the sweep goes first and ours tries only after 90 s missing. Two a pass, a pass at
  most every 5 s on EveryOneMinute.
- **Posts nobody can stand on (2 Dec).** King's 2 Dec console: six members posted on upstairs beds (6116,5248,1 three
  of them, 6116,5250,1 two, 6083,5260,1 one) were refused five times each, "no reason given", while posts on open floor
  came back. Root cause: NPC Crew writes the body's tile as the post (postFor, Persistence:776-805); a sleeper's
  program is NPCStay with no stay spot, so the post becomes the bed tile when the cell unloads while they sleep.
  BeginRestore builds only on Nav.IsSafeSquare (isFree(false) and a floor, BanditsNPCNav.lua:68), which a bed fails,
  and its one fallback (vanilla AdjacentFreeTileFinder, closest to you) found nothing safe either, so it returned a
  bare false (Persistence:5668-5677). Its own sweep fails the same way and stops after 30 tries (:9680, :9742). Now,
  every pass (in the base or not, never in NPC Crew's warmup), a missing member whose loaded post is not free floor,
  has someone standing on it, or is another missing member's post gets the nearest free floor within 4 tiles, walking
  only between tiles you can step between (canReachTo: no wall, same level), each on a tile of their own, sorted by
  id. The saved post is changed for good (it is ModData, so a reload keeps it), so NPC Crew's sweep and Bring here use
  it too. One console line a move: old post, why, new post. Downed members' posts are left alone (83 and NPC Crew).
  A member rebuilt beside their bed walks back into it from the sleep block (81 never writes posts; P.Record writes
  the post again from the body while it is loaded).
- **Not back: the reason, then one try a minute (2 Dec).** A refusal says NPC Crew's own answer and the plain words
  ("a copy of them that left your crew stands there", "no free floor by their post", "NPC Crew could not make their
  body"; an answer we don't know shows as NPC Crew said it). Five quick tries, one a pass; then one a minute while
  King is in the base, never giving up. After the fifth, one line says so with what happens next, and the member's
  card in the crew window (76's away card, wrapped from 82's install: no edit to 76) reads "Not back: <why>" with what
  King can do and a **Bring here** button (NPC Crew's P.Unstuck: builds them next to King, job kept; works out of
  range). A card with its own button (Help up) keeps it. A changed reason is said once; the same one isn't repeated.
- **Bring here on a sleeper (2 Dec).** A member asleep in the sleep block of their shift plan (NPCRoutine to bed) who
  is brought is noted "back to bed": 20 s after reaching the base at night, Schedule.ApplyBlock puts the sleep block
  back (NPC Crew's own door). If the morning comes first, the note is dropped and their day block gives the job back.
  The card says "back to bed once they stand in the base" with a **Back to bed** button.
- **Bring here keeps the job.** NPC Crew's Bring here sets a member in the world to follow you (:10282). The file wraps
  P.Unstuck: a worker it turns into a follower goes back to the job once in a crew base (NPC Crew's AtBase) and 20 s
  on: Production.SetAuto for a bench, Interact.ApplyOrder for the other jobs, SetOrder for Stay and Guard (the saved
  spot), SendHome for relaxing. Any Interact.SetOrder by hand (Follow on the card, the crew wheel) cancels it. Saved in
  ModData `EmpireCrewPresence`.
- **New recruits get a job.** NPC Crew starts a recruit following (Interact.lua:1128) and the hourly pass only takes
  relaxing crew (63 FREE_AUTO). A member recruited after this file came in (brain.tcRecruitHour) and still following
  after half an in-game hour in a crew base is sent to relax there (Interact.SendHome, silent); the hourly pass then
  gives them a job. Any order to them first (Follow by hand, a job, Stay) and they are left alone for good.
- **The window row.** 76's workerRows calls `EmpireCrewPresence.row` (one line). A member following you or staying put
  with no other next step shows "following you, so no job" or "staying put, so no job" and a **Give a job** button
  (relax at the base, then 63's relaxing-crew pass at once). After Bring here the row says when they go back, with a
  **Back to work** button.
- **Not covered:** a post in a cell that isn't loaded (it comes back when you get close enough), other bases than the one
  you stand in, members followed by hand on purpose. 80's plan never moves a member told to stay (shown "Staying put"
  under No change).
- `crewpresence_test.lua` (156 checks, 29 mutations; the 2 Dec bed case is section Q, King's upstairs as a mock with
  walls, beds and a dresser, and its BeginRestore refuses an unsafe post with a bare false as the real one does).
  `crewui_test.lua` draws the not-back card at four sizes (previews s1-s4 from `tools/dev/crewui_preview.py`). Not
  checked in the game: that a body rebuilt past 25 tiles never meets a second copy from Bandits' population (NPC
  Crew's copy net is made for this, and Bring here already rebuilds at any distance); that EmpireBases and NPC Crew's
  AtBase agree on where the base is; the 30 s, 20 s and 90 s waits; that the game's canReachTo and isFree read beds,
  walls and doors as the mock does; that BeginRestore accepts the moved tile; that a member rebuilt beside a bed
  walks back into it at night.

## Crew near the base (85_CrewNearBase, 2 Dec 2026)

King, 2 Dec 2026: "like i just had charles davis crew like so far away from the base wtf? i never sent hm out? he is the
forester wtf?" Charles Davis's post was 5905,5300,0, 197 tiles from King at 6097,5259 (f:50896); at f:1 it was 6014,5270
(26 tiles past the base's west edge) and he was felling a big Clearing 1 (160 logs on the ground).

**Why, from the code (NPC Crew 3.14.93.1).**
- *Which area a forester resolves to:* ForestZones.Work (ForestZones.lua:430-533), read at call time by the forester
  (Forestry.lua:803 workOf, F.Zone and F.ClearZone), its windows, its shift plan and 82: the shift block's planting area,
  else the assignment (brain.forester f/c at its base), else the old legacy rectangles on the brain. No distance check.
- *Whether a forester path walks far:* yes. clearFell (ForestJob.lua:4078) walks to the nearest wild tree in the clearing,
  wherever it lies; drawing a far area only warns (Interact.lua:7219); old legacy rectangles within 150 tiles of a beacon
  are moved into base areas (FZ.MIG_RANGE, ForestZones.lua:45), so an old far one can be a "Clearing N". 82 carried the
  logs of every finished clearing it remembered, near or far.
- *The rope run and the collection crate:* no. 69's rope run moves rope from base storage into the bag through NPC
  Crew's item move (69_CrewRestock.lua:896 ropesInto, Storage.MoveItem), no walking and no job change; NPC Crew's own rope
  trip and the collection crate are the base's (Base.SiteFor).
- *Assign all, the hourly pass, Best jobs, Give a job:* yes, before this fix. All of them go through 63's OPEN.forest
  (63_CrewAutoJobs.lua:763), which gave the base's first planting and clearing areas with no distance check; Give a job
  (82_CrewPresence) sends the member to relax and then runs that pass; Best jobs (80) reads OPEN and assigns through
  assignOne.

**What (single player only, NPC Crew's own doors).**
1. **Near.** A rectangle is near a base when every corner lies inside its base area or at most 60 tiles past its edge,
   or within 75 tiles of its beacon (NPC Crew's own Schedule.HOME_RANGE, Schedule.lua:1491). Bases are NPC Crew's sites
   with a base area. No base area anywhere: everything counts as near (nothing changes).
2. **NPC Crew's answer.** ForestZones.Work is wrapped: a far planting or clearing area is dropped from the answer, one
   console line per member and area. Nothing left: why = "far", and NPC Crew's own "no area" stop (ForestJob.lua:3484
   noZone: stand still, say it once) says "No clearing near the base: draw one in Work areas."
3. **Home.** A loaded forester whose answer is "far" is sent to relax at the base (Interact.SendHome, :5911), at most
   once a game hour; mid-batch NPC Crew does it after the batch; not while 82 has the forester carrying logs. The crew
   window row says "needs you: no clearing near the base: draw one in Work areas" (EmpireCrewWork.statusOf, read by
   76 for every row) until a near area exists.
4. **Far members.** While King is in an Empire base, a member whose body or post is not near any base gets one console
   line per far spell: name, where, how far, how far from King, job, and why if known. One with no body, a base job
   (forestry, relaxing, a bench, boiling, sorting), more than 25 tiles from King, far for a real minute, with King awake,
   on foot and NPC Crew past its warmup, is brought back next to King through NPC Crew's Bring here
   (Persistence.Unstuck, :10012), 2 tries a session a minute apart. Followers, loot and corpse runs, Stay and Guard,
   fishing, farming, animals and water runs are only reported.
5. **63, 82, Work areas.** 63's OPEN.forest gives only near areas and says "no clearing near the base: draw one in
   Work areas" when all are far; Who works it refuses a far area; Work areas marks it "too far out, the foresters skip
   it". 82 forgets far finished clearings. 80's to-do for that refusal: "Draw a clearing near <base> (the ones there are
   too far out)".

**Lifecycle.** King away from the base: nothing is said or moved. Reload: the wraps are put on NPC Crew's fresh tables
once (the 30 s start wait, then every game minute). Night (NPCRoutine): not sent again; the note stays. A clearing
finished or deleted: NPC Crew's own "gone" answer, nothing of ours. Assign all: only near areas. Yard full, no rope, axe
broken: 82 and NPC Crew as before (a forester carrying logs is never sent home).

**Console.** `[EmpireCrewNear]`: "Charles Davis: Clearing 1 (5890,5290 to 5920,5310) lies 150 tiles past the base (60 at
most): skipped, foresters work only near the base."; "Charles Davis is far from the base: post 5905,5300,0, 135 tiles
past the base, 196 from you (not in the world); job: forestry; why: their area Clearing 1 lies out there (skipped
now)."; "Charles Davis: brought back next to you (NPC Crew's Bring here) from 5905,5300,0; job kept: forestry."; "Charles
Davis (forester): no clearing or planting area near the base (...): sent to relax at the base. Draw one near the base in
Work areas."

Tests: crewnear_test (6 scenarios, 33 mutations; charles is the mock of King's case), crewjobs_test section 18,
crewsetup_test F (Who works it, the Work areas word).

**Not checked in the game yet (near the base).** The 60-tile edge against King's real Clearing 1 (a clearing that
reaches far out is skipped whole: redraw it nearer); Bring here of a far member with no body landing next to King with
the job kept; NPC Crew's forester standing still on "far" and then relaxing at the base; that 76's row shows the words.

## Crew slaughter (86_CrewSlaughter, 2 Dec 2026)

King, 2 Dec 2026: "turn slaughter on.. appropriate tho..", while planning an animal pen for long-term food, and "i want
to be as hands off as possible".

**Why, from the code (NPC Crew 3.14.93.1).**
- *Where the rules live:* one record a pen in NPC Crew's livestock store, `store.sites[<site key>].zones[<lead key>]`
  (Lv.ZoneRec, shared/BanditsNPCLivestock.lua:1078; groupRecord :1543). A pen made of several zones keeps its rules under
  its lead zone (Lv.LeaderKey :1477: the smallest key with a record, else the smallest key). The slaughter fields and
  their defaults: Lv.RULE_DEFAULTS :1190 (kill false, killAge 99 = percent of a life, killDay 2, carcass and bones on),
  Lv.RULE_FIELDS :1212-1213, and the counts kept per kind, Lv.KILL_COUNT_DEFAULT :1254 (killMax 0 = no herd cap,
  killMales 1, killKeep 1).
- *The master switch:* the pen's `kill` field. Switching it on needs NPC Crew's slaughter to be live (Lv.KillLive,
  shared/BanditsNPCLivestockSlaughter.lua:1591; Lv.KILL_LIVE is true at :116) and stores the pen's shape with it
  (killSig, applyRuleOp, shared/BanditsNPCLivestock.lua:3453, written near :3652-3685). When the pen's zones change,
  NPC Crew's sweep clears kill and killSig (shared/BanditsNPCLivestockHerd.lua:870). The pause in NPC Crew's settings is
  Lv.KillPaused (:1598).
- *The setter:* Lv.SetRule(site, zone, field, value, key) (client/BanditsNPCLivestockNet.lua:328) -> Lv.SendRule :299
  (keeper on, value checked by Lv.CheckValue, shared/BanditsNPCLivestock.lua:1382) -> Lv.ApplyRule :3801 in single
  player. The Slaughter window writes through the same call, one call a number
  (client/ISUI/BanditsNPCLivestockSlaughterWindow.lua:466, in its flush order :1482); its Off writes kill false.
- *Who is slaughtered* (Lv.SlaughterPlan, shared/BanditsNPCLivestockSlaughter.lua:718): never an untended or wild
  animal, a baby or young one, a pregnant female, a mother whose young still need her, a named animal; a pig, cow or
  sheep only with a usable butcher hook. It keeps breeding stock (killKeep females and the youngest fertile male; the
  last female when none is kept), then applies three rules: males above killMales (oldest first), age (life at or above
  killAge %), and stock (grown animals above killMax: males first, then the oldest).

**The rules picked, and why (a farmer's: keep the breeding herd, eat the surplus).**
- *Herd cap of 10 grown chickens, turkeys and pigs a pen* (killMax 10 for those three kinds only). They breed fast and
  a pen fills without a cap; 10 grown is a healthy breeding group, and the stock rule takes the spare males first, then
  the oldest.
- *No herd cap for cows and sheep* (killMax left at 0). The stock rule would take milking cows and ewes once the males
  are gone. Without a cap only spare bulls and rams go, so every cow and ewe stays to breed and give milk.
- *The age rule off* (killAge 0). NPC Crew's 99 % would take an old cow or ewe that is still milking.
- *NPC Crew's own defaults kept:* 1 male of each kind (killMales 1), 1 kept for breeding (killKeep 1), at most 2
  animals a pen a day (killDay 2), carcasses and bones taken care of. With its protections above, the last pair, the
  young, the pregnant, mothers with young and named animals are never taken.
- In plain words, as the tab says it: "keeps 1 male of each kind and every cow and ewe, culls chickens, turkeys and pigs
  above 10 grown a pen, never the young or pregnant".

**What (single player only, through NPC Crew's setter only; 86_CrewSlaughter.lua).**
1. **Once a pen.** Shortly after load (800 ticks, after 79's 700) and then every 10 game minutes, every pen of a crew
   base (Lv.ZonesOfSite) that has no slaughter rules yet gets them through Lv.SetRule, in the window's order: killMax
   per kind, killAge 0, kill true last (`M.entries`, :103; `penPass`, :318). ModData `EmpireCrewSlaughter.ours` notes
   the pen before the first write. A pen drawn later is switched on within 10 minutes. One console line a base.
2. **King's word stands.** A pen with slaughter rules before 86 got to it, one switched off in the Slaughter window
   (kill false), or one whose numbers were changed (another count, killDay, killMales, killKeep, another kind) is
   marked King's (`EmpireCrewSlaughter.hand`) and never written again (`standing`, :254).
3. **A pen that changes shape.** NPC Crew's sweep clears the switch. When 86's numbers are still there untouched, it
   switches the pen on again with the same rules (one line). When the lead zone moved, the rules start on the new lead
   unless that zone holds rules of King's.
4. **Never:** a pen two crew bases reach (it is King's, as in 79), multiplayer, while Hands off is off (79's switch),
   while NPC Crew can't slaughter (Lv.KillLive false) or its animal keeping is off. A write NPC Crew refuses is said
   once and tried again in 10 minutes.

**The Hands off tab (76).** One "Slaughter" line at the end of the pens, read from NPC Crew's own state each time
(Lv.KillRules): "On in 2 of 3 pens: <the rules>. "Cow pasture" off: two crew bases reach it, so it's yours." It says
"but paused in NPC Crew's settings" when Lv.KillPaused is true, "off, as you set it" for a pen King switched off, and
"Off" with the reason when nothing is on. To-dos only for what the keepers can't do without King:
- *No knife* where a pen has slaughter on and Lv.ToolNeeds(site, pen, "knife") says "missing"
  (shared/BanditsNPCLivestockField.lua:533): "No knife for slaughter: put a kitchen knife, hunting knife or meat
  cleaver in the collection crate."
- *No butcher hook* only while a pig, cow or sheep is due under the rules (NPC Crew's Lv.SlaughterPreview counts) and
  the hook is unset, gone or unusable (Lv.KillRules hook, read when Lv.HookLive): "No butcher hook, so the spare pigs
  wait: put one up near the pens and assign it in the Animals tab.", with the Open the Animals tab button. A hook whose
  square is not loaded right now is not a to-do. The hook needs a Large Hook (the crew forge's "Forge Large Hook").
- No crate to-do: the meat goes to the egg crate, else the collection crate (Lv.EggCrate,
  shared/BanditsNPCLivestockEggs.lua:548).

**Common sense first.** The line says "on" only where NPC Crew's record really has kill true for the pen's current
shape, and the to-dos come from NPC Crew's own reads of the knife and the hook, so the tab says what the keepers will
do: chickens over 10 go, the pig waits for a hook, and a cow is never taken for being old.

**Console.** `[EmpireCrewSlaughter] beacon <key>: slaughter switched on in "Chicken coop" and "Pig pen": keeps 1 male of
each kind and every cow and ewe, culls chickens, turkeys and pigs above 10 grown a pen, never the young or pregnant`;
`"Pig pen" changed shape, so slaughter is switched on again with the same rules`; `slaughter switched off by hand in
"Goats": it stays off`; `"Sheep" has slaughter rules set by hand: left as they are`.

Tests: crewslaughter_test (7 scenarios, 58 checks, 16 mutations, against a stand-in of NPC Crew's store, setter, plan
and sweep), crewui_test B (the tab with both to-dos and the line at 1280x800 Medium and 800x600 Large).

**Not checked in the game yet (slaughter).** Lv.SetRule in a real save (ApplyRule answering in the same call, the record
landing under the lead zone); Lv.KillLive and Lv.HookLive true at runtime (Lv.ButcherLive); the Slaughter window
showing these numbers and its Off writing kill false (read in its source, not seen); the sweep clearing kill on a pen
change and 86 switching it on again within 10 minutes; Lv.ToolNeeds "missing" against a knife in the collection crate
or a keeper's bag; the hook states (unset, gone, not loaded) and the forge's Large Hook being accepted by "Assign
butcher hook"; Lv.SlaughterPreview counts matching what the keepers take; chickens over 10 being slaughtered and the
meat landing in the crate.

## Stuck, downed and tool-less crew (76 statusOf, 83_CrewHelpUp, 80 to-dos; 1 Dec 2026)

King: "i want to be as hands off as possible". Three gaps closed:

- **No more false "working".** Every NPC Crew pause code has a plain status (`PAUSE_STATUS` in 76, exported as
  `EmpireCrewEconomy.PAUSE_STATUS` for 75 to read). A code nobody here knows shows "paused: <code>" as Needs you, never
  "working". Base jobs read NPC Crew's own status (`Fishing/Farm/Livestock.StatusOf`, the forester's `forestSaid`): a wait
  that only the player can fix (crate full, no zone, no water, closed coop, no rope...) is Needs you with one line; work
  steps (walking, casting, harvesting) stay "working". A finished batch with nowhere to go reads NPC Crew's
  `_dropNoSpot` / `_dropUnreach` marks. The Find a bench button still shows for "their bench is gone".
- **Tools.** A batch waiting for a tool, a standing order paused on "no materials" because an outstanding line has no
  tool (NPC Crew folds "notool" into "nomats"), and a base job without its tool (rod, bucket, cutting tool, axe, spade,
  rake) all say "needs you: no <tool>" (a broken one is no tool). When base storage has a working one and Auto jobs are
  on, it says the hourly restock brings it (69 does). Otherwise Best jobs' to-do list gets "Craft or find <a tool> for
  <name>", or "Give <name> <a tool> from base storage" when the hourly restock won't bring it (Auto off, or a line that
  takes no materials, which 69 doesn't stock). No button: there is no honest one-click fix.
- **Downed members get helped up.** Every 10 game minutes (single player) 83 helps each downed member up through NPC
  Crew's own Help up (`Combat.HelpUp`), which puts them back on their job. It waits while a horde night is on and while
  any live zombie or hostile bandit is within 12 tiles of them (NPC Crew's own threat test). A member NPC Crew moved
  off while down, or one in an unloaded cell, is brought to you by NPC Crew (`recallExiled` / `Persistence.Unstuck`),
  so that waits until you are at a base, awake, on foot, with no zombies near you. The HUD squad is left to NPC Crew's
  Auto-unstuck when that is on. The row says what it waits for, and a **Help up** button (any range) skips the waits
  but keeps NPC Crew's own checks. Each help-up prints one `[EmpireCrewHelpUp]` line in the console.

Tested in `tests/chores/crewstuck_test.lua` (mock NPC Crew, 9 mutation probes). Not checked in the game yet: Help up
called from EveryTenMinutes rather than NPC Crew's own button; the storage check for a tool uses the hourly base read
(31), so a tool put in a box shows up within the hour; the cause of "sunk" (an order stopped because what they make
doesn't stay in storage) is NPC Crew's, and which of our movers triggers it in this pack is not known.

## Not checked in the game yet

- The client files loading before NPC Crew's recipe snapshot in 42.22 (the load line says if the lines went missing).
- That NPC Crew calls Production, Routine and Storage through their tables each time (read in its source), so the
  gate, the eating hook and the drink hook really fire.
- A batch frozen with gunpowder before this update waits for its old materials.
- Goods landing in the collection crate and being filed by the sorter.
- The window's look and column widths at 1920 x 1080; Assign in the live mod (tested against a mock of NPC Crew).
- Food items in storage (the "items" count) still count every food item, also raw or rotten food the crew won't eat;
  the calories (76 `foodKcal`) count only what NPC Crew's FoodRules.MayEat lets the crew eat (no recipe check: food
  the crew would only cook is counted as it is).
- Pipelines (each call is in pcall and falls back or skips): setting uses on a part-used can or stack
  (setCurrentUses, else setUsedDelta) and getCurrentUses; a magazine's recipe list and the player's known recipes; a
  written notebook (isCustomName, getCustomPages); a car part's condition; item tags and metal value; clothing fabric
  and covered parts; Ammo Maker's ModData lists of feeders, beds and Electrolysis Setups and their container types;
  power on a square (haveElectricity, hasGridPower); NPC Crew's Storage calls for moving items; the container on a
  right-clicked object.
- Ammo Maker's feeders and beds working as its data says
  (about a dropping per seed from 5:00 to 21:00; dung turning to nitre after 7 days).
- The balance numbers come from a mock with Ammo Maker played by the test. Watch the first real week: rounds per day,
  nitre per day, and whether the advice names the right thing.
- Ammo Maker's nitre bed keeping its 7-day clock for dung already inside when more is topped up.
- The station sprites of player-built furnaces, forges and kilns (read from vanilla's entity scripts, never seen on a
  built one in the game), and whether NPC Crew's own smithing bench sits on a forge sprite.
- The bird feeder taking an insect by weight (a cricket as five droppings), as Ammo Maker's data suggests.
- The cost of the hourly read on a large base (the console prints a read in one go over 20 ms, or a sliced read whose
  worst tick is; at most 20000 squares with something on them and 250000 looked at, said once in the console when a
  base is bigger). The slice budget (4 ms, 3000 work) is an estimate from King's 1 Dec numbers.
- The sliced read in the real game: Events.OnTick taking the handler off from inside itself; whether OnTick runs while
  the game is paused (the read then waits, and the last complete read serves meanwhile); a box whose chunk unloads
  mid-read (left out until the next hour's read, as with a read in one go).
- What held a count that was not a number in King's 1 Dec log ("__mul not defined for operands in haveOf"): the
  console names the type and the value once now.
- The container types of B42's appliances (barbecue, propane barbecue, wood stove, crafted furnaces, forges and kilns)
  matching the appliance words of 54 and 79.
- EmpireSortAll's `Storage.homeFor` and vanilla's effective capacity choosing the box for a new item (tested against
  mocks), and NPC Crew dropping an auto job whose TakeInputs says no (read in its source).
- NPC Crew's livestock reads (the Animals tab rule "manure" per zone and the base default, the manure crate key).
- The Economy tab's ledger (84) in a real save: NPC Crew calling each wrapped field through its table (read in its
  source), a real item's type checks (is it food, a tool, a bag, a seed), the milk barrel's amount read, and the
  console line saying 5 of 5 deliveries are booked.
- The catch-up (81) in the real game: that a save keeps the member's record and the base boxes from the same moment
  (a reload mid-settle); Squad.Collect's cost once a tick while a settle runs; NPC Crew's FoodRules, water spots
  (Base.SpotsCached right after a load), Water.IsVessel / IsEndless / HasFluid, moveFluidToTemporaryContainer, useFluid
  and IsoFlagType.waterPiped; Production.StockOf saying "not sure" while boxes load; the frame cost of the sorter's
  homeFor and AddItem for a batch. Away, only clean water is drunk (NPC Crew's CleanWaterAt).
- 84_CrewHunger in the real game: that `Food:multiplyFoodValues` scales calories as well as hunger on a B42.22 food
  (read in NPC Crew's notes on the jar, not seen), and that a part-eaten bag piece comes back from ConsumedUse "h" after
  a reload with its calories; NPC Crew taking the "refused" end for an empty crate as its source says; the hooks
  firing in the live mod (NPC Crew called through its tables); NeedsRateMult read once a second (a sandbox change
  shows within a second); a member out of food staying hungry and kept from work at 90 as 75 says.
- 84_CrewThirst in the real game: a tap on running water reporting 10000 and useFluid not lowering it, and a barrel
  going down by what DrinkAt moved (NPC Crew's notes on the bytecode, Water.lua:2239-2242, not seen); NPC Crew reading
  DRINK_SIP at call time and calling Needs.Reduce right after a drink (read in its source); the fluid type strings
  "Water" and "CarbonatedWater" on a B42.22 bottle; SpotsCached holding the base's water spots after a load; a frozen
  barrel in winter; the water card's days after the shutoff (sinks' leftovers are not counted).
- The hourly cost (2 Dec 2026), which the mocks cannot measure: real getTimestampMs timings and Kahlua's speed, so the
  4 ms slices and the EventTimer numbers above are expected, not seen; a real base of 23000 items; `instanceof(item,
  "Food")` and 76's calories as 75 reads them (`foodKcal` from the reads, as of the last read); the sorter's `rowOf`
  and `sweepBox` giving the same boxes and labels as its list (checked on a mock base); OnTick handlers coming off from
  inside themselves and whether OnTick runs while the game is paused (the work then waits); `getTrueMultiplier` while
  NPC Crew fast-forwards; the sorter filing the crew's crates while King sleeps.

## Common sense first (King, 2 Dec 2026)

King, 2 Dec 2026, verbatim: "come on like why don't you designt his properly its so fucking frustrating i can't fucking play the game i basically am just debuggig but these are just comon sense". He said the same on 1 Dec: "can you not reason and spot all the needed thigsn?".
- What the windows say must match what the crew do. No "food for 50 days" while members starve, no "wood yard full" with room left, no 0 for a day the crew worked.
- Jobs stay put. A member keeps their job; nobody is shuffled into fishing because a bench ran out of work points or because fishing is the filler. A job gets more people only when the base is short of what it makes.
- The crew open sealed cans and jars with a tool, as a player would (King: "they should be able to open cans with tools").
- Before King plays a change, it is played in the real game on a copy of his save (standing yes) and every crew window is looked at next to what the crew are doing. King plays; he does not debug.
