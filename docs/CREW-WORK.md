# Crew work days and the Crew economy window (built 1 Dec 2026)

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

Files: `EmpireQoL/.../client/75_CrewWork.lua` (work days), `76_CrewEconomy.lua` (the window and its books),
`62_CrewReloader.lua` (the reloader's lines, now with no materials), `63_CrewAutoJobs.lua` (work lines first, one-worker
assign), `69_CrewRestock.lua` (no restock for a line with no materials). Tests: `tests/chores/crewwork_test.lua`,
`crewecon_test.lua`, `crewreloader_test.lua`, `crewjobs_test.lua`, `crewrestock_test.lua`.

## What changed

Before (NPC Crew 3.14.93.1): a worker at a bench turned materials from her crate into a product. With no materials she
stood at the bench on "no materials" for ever (Mia, Noah, Lucy and Lincoln in King's save on 1 Dec). The reloader needed
gunpowder, which the crew can only make at a powered tier-3 lab.

Now: every trade worker brings goods in each day from her work (scavenging, hunting, salvage), paid by her daily work
points, not by materials. The base pays her upkeep: real food from base storage (NPC Crew's own meals), water, a bed,
safety. A well-fed, rested, skilled worker on a good bench brings in the most.

The goods are made by NPC Crew's own production: a work line is an ordinary recipe line with no inputs, so the batch
runs at her bench, lands in her collection crate and is filed by the crew sorter like any craft.

## Work points, worked out once a day

    points = 10 x skill x wellbeing x bench   (+ up to 10 points left over from yesterday)

- **Skill:** her trade level 1-10, our own (NPC Crew has no trade skill). It starts at 3 when her old job fits the trade
  (hunter for hunting, mechanic for mechanics, nurse or doctor for medicine...), else 1. Level N becomes N+1 after N x 2
  days she worked. Factor 0.6 + 0.06 x level: 0.66 at 1, 0.9 at 5, 1.2 at 10.
- **Wellbeing,** 0.2 to 1.2: NPC Crew's own needs averaged over the day before (fed, watered, rested, not bored, clean),
  plus a bed of her own in the base and her affinity, minus hurt (0.2) and a crew death in the last 7 days (0.15).
  Starving, parched or exhausted at grant time: no work that day, and she says why.
- **Bench tier:** x1.0, x1.25, x1.5.
- Leftover points carry to the next day (at most 10), so a line that costs more than one day's points still gets made.

## What each trade brings in (per 10 work points; `RATES` in 75_CrewWork)

| Trade | Goods per 10 points |
|---|---|
| Reloader | 60 of 9mm or .38; 40 of .45 / .44 / .357 / .50 AE; 30 shells or slugs; 40 of 5.56 / .223 / 7.62x39 / 5.45x39 / .30-30; 25 of 7.62x51 / .308 / .30-06 / 7.62x54R (tier 3 only) |
| Hunter | 3 venison, or 2 beef, or 4 rabbit, or 1 deer hide (fur), or 3 bones |
| Mechanic | 20 scrap metal, or 3 small sheet metal, or 2 engine parts |
| Carpenter | 20 planks, or 50 nails |
| Medicine and science | 10 bandages, or 2 painkillers, or 1 antibiotics, or 3 gunpowder |
| Electronics | 3 batteries, or 10 electronics scrap |
| Tailoring | 15 thread, or 10 leather strips, or 10 ripped sheets |
| Smithing | 50 nails, or 3 metal bars, or 2 metal pipes |

Unchanged (they already do real things in the world): cook, farmer, fisher, forester, water carrier, hauler, guard.
The old material lines stay in each trade's list for anyone who wants them, and they still use materials.

## How a day runs

- Her standing order (NPC Crew's Job tab) still says what to make and "keep N in stock" still stops her when the
  shelves are full. Work lines take turns, so 7.62x51 is not starved by 5.56.
- When her points are spent she stops with "Done for today", and Crew jobs gives her a base job (sorting, farming,
  fishing...) until her points come back the next day. Too hungry or too tired: she stays at her bench; NPC Crew's own
  routine feeds or beds her.
- At 20:00 one console line and one halo: "Crew day 52: Mia 40 x 5.56x45mm (skill 3, fed, rested); Charles 3 venison;
  Noah 0 (starving)".
- One-time switch on the first load: the reloader gets 5.56 (keep 2000) and 7.62x51 (keep 1000) at the top of her
  standing order; every other trade worker gets her trade's first two work lines in front. One console line each.
- The "Work days: ON/OFF" switch in the Crew economy window (default ON; `EmpireCrewWork.toggle`). OFF hides every work
  line: no free goods.

## The Crew economy window (76_CrewEconomy)

Empire menu > Crew economy. One wide window (1180 x 720), a header and two tabs.

- **Header:** crew count, how many are working, idle, unwell and away; meals eaten today and per day (7-day average);
  food items in base storage and how many days that lasts at that rate (red under 3 days); the top three goods per day;
  drinks of water. A "Work days: ON/OFF" switch at the right.
- **Workers tab:** one row per crew member: name, job (trade and bench tier, or base job), status (working on what, or
  idle / unwell / away and why: "points spent", "shelves full", "no materials", "starving", "no bench"...), trade skill
  and days to the next level, work points today and left, wellbeing with its reasons, and what she made today and in the
  last 7 days.
  Pick a row and the right side shows her job box (every trade and base job; hers says "(now)") with **Assign**, and her
  standing order: each line with its keep target, what is in stock, work line (points per batch) or materials, and a
  warning when her bench tier is too low. **Set keep**, **Up**, **Down**, **Take out**, and **Add line** (work lines first).
  Assign uses the same doors as "Give the crew jobs": NPC Crew's own profession change for a new trade, then a free
  bench (or one taken over from an old, parked trade), her crate, a standing order and Auto; or the base job's order.
  When it can't, the window says why in her words (mid-craft, busy, outside a base, no free bench...).
- **Economy tab:** IN (food eaten by item, water, materials used by material lines), OUT (goods made per trade) and NET
  (made minus used, per item), each for today and as a day on the 7-day average. Green is a gain, red a loss.

How the books are kept: meals are **counted, not estimated**. NPC Crew's eat calls (Routine.EatFromInventory /
EatFromContainer) take the food out of a container and call Storage.TellServerRemoved for it; the window books the item
seen inside the meal. A meal whose item was not seen is booked as "food (kind not seen)". Drinks are counted from
Routine.DrinkFromInventory and DrinkAt. Goods and materials are booked when each batch starts (75's TakeInputs hook).
The books keep today and the 7 days before (ModData "EmpireCrewEconomy"). The average is over the whole days on the
books, so the first day shows today's numbers only.

## Changed from the design

- Hunter hides are Base.DeerLeather_Fur; the "random car part" line was dropped (no single item to make).
- Each work line has its own keep target for the one-time switch and Crew jobs' default lines (for example 50 bandages,
  20 venison); the reloader's 5.56 and 7.62x51 lines come first.
- 7.62x51 and the other full-power rifle rounds need a tier-3 bench (the powered press). Mia's tier-1 bench can't make
  them; her row says "needs tier 3".
- A crew death is detected approximately: NPC Crew writes the same roster entry for a death and a dismissal, so a death
  counts when she was hurt or downed at the hour before, or the entry says died.
- The reloader's Guns of Marz lines have no gunpowder any more (King: none).

## Rules it keeps

- Materials in base storage are never used by work lines.
- Single player only, like the rest of our crew files.
- No new walking or spawning: goods appear through NPC Crew's own batch finishing, like any craft.
- Nothing runs every frame. The window rebuilds at most once a second, and only while it is open.

## Not checked in the game yet

- The client files loading before NPC Crew's recipe snapshot in 42.22 (the load line says if the lines went missing).
- That NPC Crew calls Production, Routine and Storage through their tables each time (read in its source), so the
  gate, the eating hook and the drink hook really fire.
- A batch frozen with gunpowder before this update waits for its old materials.
- Goods landing in the collection crate and being filed by the sorter.
- The window's look and column widths at 1920 x 1080; Assign in the live mod (tested against a mock of NPC Crew).
- Food in storage counts every food item, also raw or rotten food the crew won't eat.
