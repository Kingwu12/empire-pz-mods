# Crew work days (design, 1 Dec 2026; waiting on King's yes)

King, 1 Dec 2026: "i still feel like the crew things are kinda shit... like they use matierla to craft things instead
of finding things... like make them basically stable source of income for certain things like maybe each has 'energy'
based on how good they are and how well they are treated so like if they have good food and emotion and also depends on
their skill levels which each energy can be spent on getting things like beef for hunters or ammo for reloaders per day
type shit... like they work and just gather and get those things instead of just being a crafting transform type
things... basically they get the base space and food and whatever else they need and they work"

## What changes

Today (NPC Crew 3.14.93.1): a worker at a bench turns materials from her crate into a product. With no materials she
stands at the bench on "no materials" for ever (Mia, Noah, Lucy and Lincoln in King's save on 1 Dec). The reloader
needs gunpowder, which the crew can only make at a powered tier-3 lab from disinfectant.

New: every worker brings in goods each day from her work (scavenging, hunting, salvage), paid for by her daily work
points, not by materials. The base pays her upkeep: food (the crew already eats real food from base storage), a bed,
safety. A well-fed, rested, skilled worker on a good bench brings in the most.

References (internal only): State of Decay 2's community (each survivor's skills and morale, facilities give daily
output, the community eats every day), Fallout 4 settlements (each assigned settler yields per day, happiness scales
it), RimWorld (mood and skill change how fast work goes).

## Work points (her "energy"), worked out once a day

    points = 10 x skill x wellbeing x bench

- Skill: her trade level 1-10, our own (NPC Crew has no trade skill). Starts at 3 when her old job fits the trade
  (hunter -> hunting, mechanic -> mechanics, nurse/doctor -> medicine ...), else 1. Rises with days worked (level N to
  N+1 takes N x 2 working days). Factor 0.6 + 0.06 x level: 0.66 at 1, 0.9 at 5, 1.2 at 10.
- Wellbeing, 0.2 to 1.2, from NPC Crew's own needs over the day: fed (hunger), rested (fatigue), not bored, clean
  (hygiene), plus treatment: a bed of her own in the base, not hurt, no crew death this week. Starving or exhausted:
  no work that day, and she says why.
- Bench tier: x1.0, x1.25, x1.5. Some goods need a tier (full-power rifle rounds need the powered press, tier 3).
- Leftover points carry to the next day (a line costing 4 points still gets made by a 3-point worker).

## What each trade brings in (draft rates at 10 points a day; one config table)

Her standing-order lines in NPC Crew's Job tab still say what to bring in and the "keep N in stock" target still stops
her when the shelves are full. Lines cost points instead of materials.

| Trade | Goods (per 10 points) |
|---|---|
| Reloader | 40 rounds of 5.56 or .223 or 7.62x39; 25 of 7.62x51 / .308 / .30-06 (tier 3); 60 of 9mm or .38; 30 shells |
| Hunter | 2 to 3 cuts of game meat a day, sometimes a hide or bones |
| Mechanic | 20 scrap metal, or 3 small sheet metal, or 2 engine parts, or 1 random car part |
| Carpenter | 20 planks, or 50 nails |
| Medicine (scientist, doctor) | 10 bandages, or 2 painkillers, or 1 antibiotics, or 3 gunpowder |
| Electronics | 3 batteries, or 10 electronics scrap |
| Tailoring | 15 thread, or 10 leather strips, or 10 ripped sheets |
| Smithing | 50 nails, or 3 metal bars, or 2 metal pipes |

Unchanged (they already do real things in the world): cook (cooks real meals from base food; her meals also raise
the crew's wellbeing), farmer, fisher, forester, water carrier, hauler, guard.

## Where the goods go and what King sees

- During her shift she works at her bench as now; NPC Crew's own production makes the goods (lines with no
  materials), so they land in the collection crate and the crew sorter files them, ammo into the ammo bin.
- One console line and one halo a day: "Crew day 52: Mia 40 x 5.56 (skill 3, fed, rested); Charles 3 venison;
  Noah 0 (starving)".
- Empire menu > "Crew report": each worker's points, skill, wellbeing and why.

## Rules it keeps

- Materials in base storage are never used up by these lines. The old material lines stay in the list for anyone who
  wants them.
- Single player only, like the rest of our crew files.
- No new walking or spawning: goods appear through NPC Crew's own batch finishing, like any craft.

## Open for King

- The rates above (first guess; one table to tune).
- Whether a reloader should still use a little gunpowder per batch (harder) or none (King's ask: none).
