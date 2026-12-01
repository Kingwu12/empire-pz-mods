# Pack review, 1 Dec 2026

Read-only review of King's current Project Zomboid B42.22.2 save and mod pack. Nothing on the PC was changed, subscribed or installed. Nothing is committed.

Evidence: the newest save `2026-11-28_12-47-32` (mods.txt written 1 Dec 13:38, console.txt from the 1 Dec 14:18 launch), the Workshop folder on D:, the repo audit docs, live Steam `GetPublishedFileDetails` (1 Dec 2026), and Steam comment pages read the same day.

## 1. The airdrop answer

- **There was never an airdrop mod on this PC.** No Workshop folder, mod.info, save mods.txt, saved_modlists.txt, backup list or repo commit mentions one. `git log --all -S airdrop -i` returns nothing. Empire OS recall has no Project Zomboid airdrop memory either (only unrelated iPhone AirDrop notes).
- What King probably remembers: the **vanilla helicopter event** (still on: `Helicopter 3` = Sometimes), our own **EmpireAmmoDrop** (June 2026 save, zombies drop ammo), and the **Ammo Loot Drop for Guns of 93** add-ons in the two 27 Nov saves. All three are ammo or noise, not crates from the sky.
- **Orphan check done.** The current save does NOT enable `guns93` or any `AmmoLootDropGuns93B42*` id. Guns of Marz (`GunsOfMarz`, `SWMG`, `HeavyOrdnance`) is the only gun stack. The Workshop folder still holds Guns of 93 (3183820077, 78 MB) and Ammo Loot Drop (3404184088) as dead subscriptions: unsubscribe them.
- **Recommendation: Military Drop - Radio Supply Airdrops** (Workshop 3811752923, mod id `batman_MilitaryDrop`). It is the only airdrop mod that states Build 42.22, was updated 26 Nov 2026, and has a setting that removes the zombie guard (`MilitaryDrop.MinZombies = 0` and `MaxZombies = 0`; the tooltip says "If minimum and maximum are both 0, no zombies spawn"). Rotor and landing noise still pull zombies that already exist, which fits King's rule. Details and the three required items are in section 3.
- Rejected airdrop mods:

| Workshop id | Mod | Updated | Why not |
|---|---|---|---|
| 3590950467 | Airdrops (16.9k subs) | 2026-09-08 | Its page says zombies may appear near the drop, expiry can spawn zombies or aggressive animals, and bandits appear near drops when the Bandits mod is active (we run Bandits2). Comments: 16 Nov "unable to forage", 30 Sep "could not access item spawn from Debug menu", 14 Sep Lua error in flare_client.lua. |
| 3783689404 | Military Airdrop 42 (`Airdrop42`) | 2026-08-15 | Built for 42.20.x only. Page lists "nearby infected" (switchable, but unverified). Comments from 10 Sep: map marker not shown in single player. |
| 3655233584 | Random Airdrops [B42.13.2] | 2026-01-31 | Tagged 42.13.2, 10 months old, error reports from May and August. The older 3282789883 is marked Discontinued. |
| 2458631365 | Expanded Helicopter Events | 2025-10-12 | Build 41 only. No B42 release. |

## 2. The pack (current save)

- The current save `mods.txt` has **201 mod ids** and is identical to `docs/presets/EmpirePlay.txt` (also 201, not 178). No id differs either way. It already has the 4 tile packs the Louisville port's 42 folder needs.
- Orphans: none. All 201 ids loaded in the 1 Dec console (`loading <id>` found for every one). No mod is missing a requirement in the enabled list.
- Verdict totals: **KEEP 77, TEST 116, FIX 3, CUT 5** (201).
- Definitions: **KEEP** = updated on or after 28 Sep 2026 (the 42.21 stable cut-off) or audit KEEP, and no console error names it. It means "no evidence of trouble", not "proved good": nothing was played. **TEST** = older, heavy, per-frame vehicles, or minor console noise; never load-tested on 42.22.2. **FIX** = a named problem. **CUT** = duplicate or dead.
- The audit's 124 TEST items shrank: 1 Dec dates show most of the Neat, Bandits, Legendary, Project Cook and NeatUI stack was updated 15 to 30 Nov, after the audit.
- Live Steam check of the 179 Workshop ids: no item removed, none newer than the local copy.

### Console findings (1 Dec launch, 21,350 lines, 3,039 ERROR and 122 WARN)

- About 3,000 ERROR lines are `ImportedSkeleton.collectBoneFrames: Could not find bone index for node name "Bip01_..." / "HLPR..."` at world load. They come from animation files (names like Bip01_Prop1_end, HLPR-ChestTransform), not from any Lua mod, and I could not attribute them to one mod. They did not stop loading. Treat as noise unless frame time is bad; not tested against a vanilla-only load.
- Real mod-attributed lines are in the Evidence column below. Map lines I could not attribute: `invalid room metaID in cell 25,33 while reading map_meta.bin` (x4) and `duplicate RoomDef.metaID` in lotheaders 48_19, 49_19, 50_19 (a map-overlap sign; map mods in the pack are Fort Preston, Louisville port, RV interiors, Take A Bath depth map).
- No Lua stack traces and no `RuntimeException` appear in this console. The 42.21 strict-recipe errors the audit feared did not fire.

### Top FIX and CUT items

1. `ProximityInventory` (CUT, **reversed 1 Dec: KEEP**): this verdict was wrong. The EmpireQoL registry is the crew's container list, not a loot-window view; Proximity Inventory is King's "Proximity" loot tab (his 27 Nov call: no opening chests one by one). Put back in the preset.
2. `IMWSEnergyDrinks` (CUT): its mod.info calls it "Energy Drinks OBSOLETE" and the NEW id from the same item is enabled too.
3. `Neat_Crafting` (FIX): console logs the batch-cannot-continue bug twice.
4. `ReactiveSE` (FIX via settings): spawns zombie and scream scenes.
5. `KnownAndCollected` + patch, `GenRange` (CUT): duplicates, one with a console WARN.
6. Guns of Marz keeps 3 guns with no reload animation (MP412, COLT_SINGLE, MAC10).

### Every enabled mod

"Updated" is the Steam date. "-" means local mod.

| Mod id | Workshop id | Name | Updated | MB | Verdict | Evidence |
|---|---|---|---|---|---|---|
| GenRange | 2972289937 | Generator Range | 2024-12-29 | 0.0 | CUT | Generator range shown twice (BetterGeneratorInfo also enabled). Updated 2024-12-29, never verified on 42.22. |
| IMWSEnergyDrinks | 2674541310 | Energy Drinks OBSOLETE | 2026-04-05 | 1.5 | CUT | mod.info name is "Energy Drinks OBSOLETE"; same Workshop item 2674541310 as IMWSEnergyDrinksNEW, which is enabled too. Duplicate items. |
| KnownAndCollected | 2881764317 | Known And Collected | 2026-08-10 | 0.2 | CUT | Duplicate of P4HasBeenRead (both mark read books); audit said keep one. 42.13 patch logs: require("ISInventoryTransferAction") failed. |
| KnownAndCollected42.13patch | 3625570271 | Known And Collected 42.13+ patch | 2026-01-04 | 1.4 | CUT | Patch for the duplicate above. Console WARN: require("ISInventoryTransferAction") failed. |
| ProximityInventory | 3669550831 | Proximity Inventory B42.19+ | 2026-06-04 | 0.4 | CUT | Audit CUT 26 Nov but still enabled. Overlaps EmpireQoL base registry and EmpireSortAll (container enumeration). Last update 2026-06-04. **Reversed 1 Dec: KEEP.** No overlap: it is the player's loot-window tab, which nothing else gives. |
| Neat_Crafting | 3502080466 | Neat Crafting [B42.12] | 2026-11-26 | 4.4 | FIX | Console (2x): "[Neat Crafting] Selected-type input allocation failed after refresh; batch cannot continue." Batch crafting (ammo) is the thing King needs. Test ammo crafting; if it stops, disable Neat_Crafting + AddonXP. |
| Neat_Crafting_AddonXP | 3540503606 | Neat Crafting - XP & Mod Display [B42.12 | 2026-10-15 | 4.0 | FIX | Add-on of Neat_Crafting; goes with it. |
| ReactiveSE | 3656190498 | Reactive Sound Events | 2026-10-24 | 20.3 | FIX | Mod is fine but its settings spawn zombies: EnableZombieScene true (8 to 16 zombies), EnableScreamScene true (3 zombies). Against the no-spawn rule. See Settings. |
| 62daimlerFerret | 3787530735 | '62 Daimler Ferret | 2026-10-15 | 9.5 | TEST | Updated 2026-10-15. KI5/damnlib/tsar vehicle: per-frame handler per vehicle (audit); console shows vehicle part templates not found (JP84SpareTires, BR89SpareTiresPD, BUSHTires, SUB87Gunrack, DAMN87chevySuburbanDually, KI5CRStabilizerB16), so some spare-tire and rack parts are missing. |
| 67commando | 2478247379 | '67 M706 Cadillac Gage Commando V100 | 2026-10-01 | 15.8 | TEST | Updated 2026-10-01. KI5/damnlib/tsar vehicle: per-frame handler per vehicle (audit); console shows vehicle part templates not found (JP84SpareTires, BR89SpareTiresPD, BUSHTires, SUB87Gunrack, DAMN87chevySuburbanDually, KI5CRStabilizerB16), so some spare-tire and rack parts are missing. |
| 74amgeneralM151A2 | 2785549133 | '74 AM General M151A2 MUTT | 2026-11-03 | 17.1 | TEST | Updated 2026-11-03. KI5/damnlib/tsar vehicle: per-frame handler per vehicle (audit); console shows vehicle part templates not found (JP84SpareTires, BR89SpareTiresPD, BUSHTires, SUB87Gunrack, DAMN87chevySuburbanDually, KI5CRStabilizerB16), so some spare-tire and rack parts are missing. |
| 78amgeneralM35A2 | 2799152995 | '78 AM General M35 Series Trucks | 2026-05-14 | 34.8 | TEST | Updated 2026-05-14. KI5/damnlib/tsar vehicle: per-frame handler per vehicle (audit); console shows vehicle part templates not found (JP84SpareTires, BR89SpareTiresPD, BUSHTires, SUB87Gunrack, DAMN87chevySuburbanDually, KI5CRStabilizerB16), so some spare-tire and rack parts are missing. |
| 80manKat1 | 3248388837 | '80 MAN KAT1 | 2026-10-27 | 10.4 | TEST | Updated 2026-10-27. KI5/damnlib/tsar vehicle: per-frame handler per vehicle (audit); console shows vehicle part templates not found (JP84SpareTires, BR89SpareTiresPD, BUSHTires, SUB87Gunrack, DAMN87chevySuburbanDually, KI5CRStabilizerB16), so some spare-tire and rack parts are missing. |
| 82jeepJ10 | 2886832257 | '82 Jeep J10 | 2026-10-22 | 13.9 | TEST | Updated 2026-10-22. KI5/damnlib/tsar vehicle: per-frame handler per vehicle (audit); console shows vehicle part templates not found (JP84SpareTires, BR89SpareTiresPD, BUSHTires, SUB87Gunrack, DAMN87chevySuburbanDually, KI5CRStabilizerB16), so some spare-tire and rack parts are missing. |
| 82oshkoshM911 | 2618213077 | '82 Oshkosh M911 | 2026-10-27 | 31.2 | TEST | Updated 2026-10-27. KI5/damnlib/tsar vehicle: per-frame handler per vehicle (audit); console shows vehicle part templates not found (JP84SpareTires, BR89SpareTiresPD, BUSHTires, SUB87Gunrack, DAMN87chevySuburbanDually, KI5CRStabilizerB16), so some spare-tire and rack parts are missing. |
| 83amgeneralM923 | 2811383142 | '83 AM General M923 Hillbilly | 2026-10-27 | 14.5 | TEST | Updated 2026-10-27. KI5/damnlib/tsar vehicle: per-frame handler per vehicle (audit); console shows vehicle part templates not found (JP84SpareTires, BR89SpareTiresPD, BUSHTires, SUB87Gunrack, DAMN87chevySuburbanDually, KI5CRStabilizerB16), so some spare-tire and rack parts are missing. |
| 84jeepXJ | 3409287192 | '84 Jeep XJ Cherokee | 2026-10-27 | 17.7 | TEST | Updated 2026-10-27. KI5/damnlib/tsar vehicle: per-frame handler per vehicle (audit); console shows vehicle part templates not found (JP84SpareTires, BR89SpareTiresPD, BUSHTires, SUB87Gunrack, DAMN87chevySuburbanDually, KI5CRStabilizerB16), so some spare-tire and rack parts are missing. |
| 84merc | 2805630347 | '84 Mercedes Benz W460 | 2026-06-25 | 28.1 | TEST | Updated 2026-06-25. KI5/damnlib/tsar vehicle: per-frame handler per vehicle (audit); console shows vehicle part templates not found (JP84SpareTires, BR89SpareTiresPD, BUSHTires, SUB87Gunrack, DAMN87chevySuburbanDually, KI5CRStabilizerB16), so some spare-tire and rack parts are missing. |
| 86chevyCUCV | 3428008364 | '86 Chevrolet CUCVs + M101A2 Trailer | 2026-08-27 | 41.5 | TEST | Updated 2026-08-27. KI5/damnlib/tsar vehicle: per-frame handler per vehicle (audit); console shows vehicle part templates not found (JP84SpareTires, BR89SpareTiresPD, BUSHTires, SUB87Gunrack, DAMN87chevySuburbanDually, KI5CRStabilizerB16), so some spare-tire and rack parts are missing. |
| 87chevySuburban | 3196180339 | '87 Chevrolet Suburban | 2026-11-19 | 16.0 | TEST | Updated 2026-11-19. KI5/damnlib/tsar vehicle: per-frame handler per vehicle (audit); console shows vehicle part templates not found (JP84SpareTires, BR89SpareTiresPD, BUSHTires, SUB87Gunrack, DAMN87chevySuburbanDually, KI5CRStabilizerB16), so some spare-tire and rack parts are missing. |
| 88toyotaHilux | 3435796523 | '88 Toyota Hilux | 2026-02-26 | 11.8 | TEST | Updated 2026-02-26. KI5/damnlib/tsar vehicle: per-frame handler per vehicle (audit); console shows vehicle part templates not found (JP84SpareTires, BR89SpareTiresPD, BUSHTires, SUB87Gunrack, DAMN87chevySuburbanDually, KI5CRStabilizerB16), so some spare-tire and rack parts are missing. |
| 89defender | 3570973322 | '89 LAND ROVER Defender | 2026-10-26 | 29.1 | TEST | Updated 2026-10-26. KI5/damnlib/tsar vehicle: per-frame handler per vehicle (audit); console shows vehicle part templates not found (JP84SpareTires, BR89SpareTiresPD, BUSHTires, SUB87Gunrack, DAMN87chevySuburbanDually, KI5CRStabilizerB16), so some spare-tire and rack parts are missing. |
| 89fordBronco | 2886833398 | '89 Ford Bronco | 2026-10-26 | 11.8 | TEST | Updated 2026-10-26. KI5/damnlib/tsar vehicle: per-frame handler per vehicle (audit); console shows vehicle part templates not found (JP84SpareTires, BR89SpareTiresPD, BUSHTires, SUB87Gunrack, DAMN87chevySuburbanDually, KI5CRStabilizerB16), so some spare-tire and rack parts are missing. |
| 90fordF350ambulance | 2952802178 | '90 Ford F350 Ambulance Type 1 | 2026-10-26 | 10.5 | TEST | Updated 2026-10-26. KI5/damnlib/tsar vehicle: per-frame handler per vehicle (audit); console shows vehicle part templates not found (JP84SpareTires, BR89SpareTiresPD, BUSHTires, SUB87Gunrack, DAMN87chevySuburbanDually, KI5CRStabilizerB16), so some spare-tire and rack parts are missing. |
| 92amgeneralM998 | 2642541073 | '92 AM General M998 + M101A3 Trailer | 2026-10-27 | 24.3 | TEST | Updated 2026-10-27. KI5/damnlib/tsar vehicle: per-frame handler per vehicle (audit); console shows vehicle part templates not found (JP84SpareTires, BR89SpareTiresPD, BUSHTires, SUB87Gunrack, DAMN87chevySuburbanDually, KI5CRStabilizerB16), so some spare-tire and rack parts are missing. |
| 92jeepYJ | 3287727378 | '92 Jeep Wrangler YJ | 2026-10-27 | 21.7 | TEST | Updated 2026-10-27. KI5/damnlib/tsar vehicle: per-frame handler per vehicle (audit); console shows vehicle part templates not found (JP84SpareTires, BR89SpareTiresPD, BUSHTires, SUB87Gunrack, DAMN87chevySuburbanDually, KI5CRStabilizerB16), so some spare-tire and rack parts are missing. |
| 97bushmaster | 2897390033 | '97 ADI Bushmaster | 2026-10-27 | 12.3 | TEST | Updated 2026-10-27. KI5/damnlib/tsar vehicle: per-frame handler per vehicle (audit); console shows vehicle part templates not found (JP84SpareTires, BR89SpareTiresPD, BUSHTires, SUB87Gunrack, DAMN87chevySuburbanDually, KI5CRStabilizerB16), so some spare-tire and rack parts are missing. |
| [B42] 815Tatra | 3404869345 | [B42] Tatra_815 | 2025-12-13 | 16.3 | TEST | Updated 2025-12-13. KI5/damnlib/tsar vehicle: per-frame handler per vehicle (audit); console shows vehicle part templates not found (JP84SpareTires, BR89SpareTiresPD, BUSHTires, SUB87Gunrack, DAMN87chevySuburbanDually, KI5CRStabilizerB16), so some spare-tire and rack parts are missing. |
| AccessibleContainers | 3400854913 | AccessibleContainers | 2025-01-07 | 0.4 | TEST | Updated 2025-01-07. Console WARN: require("ISUI/InventoryPage") failed. Overlaps EmpireSortAll/registry UI. |
| Ahu'sToolWeapon | - | - | - | - | TEST | 634 MB. Console: require("recipecode") failed in AhuRecipe.lua; 5 trait-text format exceptions (cosmetic). Updated 2026-03-16. |
| All Shots Fired Increase Aiming XP | 3394109542 | All Shots Fired Increase Aiming XP | 2024-12-28 | 0.8 | TEST | Updated 2024-12-28; never load-tested on 42.22.2; no console error naming it. |
| AuthenticZBackpacks+ | 2335368829 | Authentic Z - Backpacks+ | 2026-10-31 | 877.8 | TEST | 878 MB. Console WARN: AuthenticZ_HotbarVisibility require ISHotbar failed. Will interact with Second Back Slot if added. |
| autotsartrailers | 3402493701 | Autotsar Trailers | 2026-09-09 | 27.6 | TEST | Updated 2026-09-09. KI5/damnlib/tsar vehicle: per-frame handler per vehicle (audit); console shows vehicle part templates not found (JP84SpareTires, BR89SpareTiresPD, BUSHTires, SUB87Gunrack, DAMN87chevySuburbanDually, KI5CRStabilizerB16), so some spare-tire and rack parts are missing. |
| B42Survival | 3402516345 | [B42] Survival | 2026-08-05 | 0.5 | TEST | Updated 2026-08-05; never load-tested on 42.22.2; no console error naming it. |
| BetterFlashlightsFixed | - | - | - | - | TEST | Workshop id 3420478458 [B42.22] Better Flashlights, updated 2026-11-16 (mod.info id differs from list). |
| BetterGeneratorInfo | 3576056135 | Better Generator Info | 2026-09-16 | 5.1 | TEST | Updated 2026-09-16; never load-tested on 42.22.2; no console error naming it. |
| BIASC | 3389724292 | Bleach Is A Strong Chemical | 2024-12-22 | 2.9 | TEST | Updated 2024-12-22; never load-tested on 42.22.2; no console error naming it. |
| BrighterHeadlights | 3425507560 | BrighterHeadlights | 2025-06-10 | 0.1 | TEST | Updated 2025-06-10; never load-tested on 42.22.2; no console error naming it. |
| CerberusPack | 3470478700 | Cerberus Pack | 2026-08-02 | 13.5 | TEST | Updated 2026-08-02; never load-tested on 42.22.2; no console error naming it. |
| ChuckleberryFinnAlertSystem | 3077900375 | [Optional] Mod Update and Alert System | 2026-04-08 | 0.7 | TEST | Updated 2026-04-08; never load-tested on 42.22.2; no console error naming it. |
| ClimbDownRope | 3000725405 | Climb Down the Rope | 2024-12-18 | 1.0 | TEST | Updated 2024-12-18, description says B41 only; audit says 42.22 removed the ClimbSheetRope state. Console only shows it overriding climb.xml, no error. Remove if rope climbing misbehaves. |
| ClothingProtectionRebalanced | 3548639002 | Clothing Protection: Rebalanced | 2025-08-29 | 0.4 | TEST | Updated 2025-08-29; never load-tested on 42.22.2; no console error naming it. |
| ConditionOnDash | 3306168142 | Condition On Dash | 2024-12-21 | 0.0 | TEST | Updated 2024-12-21; never load-tested on 42.22.2; no console error naming it. |
| ContainerFavorite | 3728084370 | Container Favorite | 2026-05-29 | 0.2 | TEST | Updated 2026-05-29; never load-tested on 42.22.2; no console error naming it. |
| DangerAwareness | 3170356924 | Danger Awareness | 2025-01-13 | 1.0 | TEST | Updated 2025-01-13; never load-tested on 42.22.2; no console error naming it. |
| DBFaster50 | 3393821407 | [B42] Drag Bodies Faster 50% | 2026-08-02 | 1.3 | TEST | Updated 2026-08-02; never load-tested on 42.22.2; no console error naming it. |
| DEON_CVG | 3390487814 | Carry visible Generators | 2024-12-24 | 0.4 | TEST | Updated 2024-12-24; never load-tested on 42.22.2; no console error naming it. |
| DoggyLibrary | 3428272880 | Doggy's Library | 2025-06-29 | 0.1 | TEST | Updated 2025-06-29; never load-tested on 42.22.2; no console error naming it. |
| EffortlessTowing | 3442862183 | Effortless Towing | 2025-12-26 | 0.1 | TEST | Updated 2025-12-26; never load-tested on 42.22.2; no console error naming it. |
| EFTBP | 3432928943 | Escape From Tarkov Backpacks | 2026-08-11 | 15.5 | TEST | Updated 2026-08-11; never load-tested on 42.22.2; no console error naming it. |
| enhanced_flashlight_glow | 3389781770 | Enhanced Flashlight Glow | 2025-12-13 | 1.9 | TEST | Updated 2025-12-13; never load-tested on 42.22.2; no console error naming it. |
| EquipClothingWhileMoving | 3446510982 | Equip Clothing While Moving | 2025-12-13 | 0.1 | TEST | Updated 2025-12-13; never load-tested on 42.22.2; no console error naming it. |
| Erikas_Tiles | 3346506593 | Erika's Tiles | 2026-08-07 | 290.7 | TEST | 290.7 MB heavy content pack, updated 2026-08-07; measure frame time and RAM. |
| EURY_CLOTHINGINFO | 3604080281 | Better Clothing Info | 2026-09-10 | 2.2 | TEST | Updated 2026-09-10; never load-tested on 42.22.2; no console error naming it. |
| EURY_DST | 3572846242 | Detailed Skill Tooltips | 2026-09-20 | 5.1 | TEST | Updated 2026-09-20; never load-tested on 42.22.2; no console error naming it. |
| ExerciseWithCorpses | 3404074048 | ExerciseWithCorpses | 2026-09-08 | 0.2 | TEST | Updated 2026-09-08; never load-tested on 42.22.2; no console error naming it. |
| extendedBatteryLife | 3387462212 | [B42] Extended Battery Life | 2025-01-01 | 0.0 | TEST | Updated 2025-01-01; never load-tested on 42.22.2; no console error naming it. |
| FasterHoodOpening | 2584112711 | Faster Hood Opening | 2026-01-27 | 0.1 | TEST | Updated 2026-01-27; never load-tested on 42.22.2; no console error naming it. |
| FixBlowTorchPropaneTank | 3044705007 | Fix BlowTorch & PropaneTank | 2026-09-18 | 0.1 | TEST | Updated 2026-09-18; never load-tested on 42.22.2; no console error naming it. |
| Fully Automatic Fishing | 3642554378 | Fully Automatic Fishing | 2026-01-16 | 5.6 | TEST | Updated 2026-01-16; never load-tested on 42.22.2; no console error naming it. |
| FunctionalClipboard | 3387382165 | Functional Clipboard | 2026-08-09 | 3.6 | TEST | Updated 2026-08-09; never load-tested on 42.22.2; no console error naming it. |
| GetUpQuick | 3444943638 | Get Up Quick | 2025-03-15 | 0.0 | TEST | Updated 2025-03-15; never load-tested on 42.22.2; no console error naming it. |
| H_E_C_U | 3737864976 | H.E.C.U. B42 | 2026-08-14 | 20.2 | TEST | Updated 2026-08-14; never load-tested on 42.22.2; no console error naming it. |
| hand-bag-window-climb | 3389093252 | Hand Bag Window Climb | 2024-12-22 | 0.6 | TEST | Updated 2024-12-22; never load-tested on 42.22.2; no console error naming it. |
| HereGoesTheSun | 3618557184 | Here Goes the Sun | 2026-03-09 | 4.5 | TEST | Updated 2026-03-09; never load-tested on 42.22.2; no console error naming it. |
| hf_point_blank | 2990322197 | Point Blank [b41+] | 2026-09-07 | 3.7 | TEST | Updated 2026-09-07; never load-tested on 42.22.2; no console error naming it. |
| HideDebugMenu | 3554048011 | Hide Debug Menu | 2026-02-26 | 0.1 | TEST | Updated 2026-02-26; never load-tested on 42.22.2; no console error naming it. |
| Horse | 3661336777 | Horse Mod | 2026-08-23 | 58.5 | TEST | Updated 2026-08-23; never load-tested on 42.22.2; no console error naming it. |
| hydeco_floatingremote | 3678539282 | HydeCo Garage Remote - Floating Button | 2026-05-02 | 0.0 | TEST | Updated 2026-05-02; never load-tested on 42.22.2; no console error naming it. |
| hydecoautomaticgaragedoors | 3594285774 | HydeCoAutomaticGarageDoors | 2026-08-28 | 1.7 | TEST | Updated 2026-08-28; never load-tested on 42.22.2; no console error naming it. |
| IMWSEnergyDrinksNEW | 2674541310 | Energy Drinks | 2026-04-05 | 1.5 | TEST | Updated 2026-04-05; never load-tested on 42.22.2; no console error naming it. |
| isoContainers | 2625625421 | Containers! | 2026-09-17 | 10.9 | TEST | Updated 2026-09-17. KI5/damnlib/tsar vehicle: per-frame handler per vehicle (audit); console shows vehicle part templates not found (JP84SpareTires, BR89SpareTiresPD, BUSHTires, SUB87Gunrack, DAMN87chevySuburbanDually, KI5CRStabilizerB16), so some spare-tire and rack parts are missing. |
| ItemRarityUI | 3662387304 | Item Rarity UI | 2026-02-16 | 1.2 | TEST | Updated 2026-02-16; never load-tested on 42.22.2; no console error naming it. |
| JBMoveCorpses | 3415416226 | Bring Out Your Dead | 2026-07-31 | 1.1 | TEST | Updated 2026-07-31; never load-tested on 42.22.2; no console error naming it. |
| KATTAJ1_ClothesCore | 3470422050 | KATTAJ1 Clothes Core | 2026-09-27 | 20.9 | TEST | Updated 2026-09-27; never load-tested on 42.22.2; no console error naming it. |
| KATTAJ1_Military | 3470426196 | KATTAJ1 Military Pack | 2026-09-27 | 117.9 | TEST | 117.9 MB heavy content pack, updated 2026-09-27; measure frame time and RAM. |
| KI5campers | 3670064951 | Campers! | 2026-09-17 | 28.1 | TEST | Updated 2026-09-17. KI5/damnlib/tsar vehicle: per-frame handler per vehicle (audit); console shows vehicle part templates not found (JP84SpareTires, BR89SpareTiresPD, BUSHTires, SUB87Gunrack, DAMN87chevySuburbanDually, KI5CRStabilizerB16), so some spare-tire and rack parts are missing. |
| KI5GeneralFixes | 3789366983 | KI5 General Fixes | 2026-10-15 | 0.3 | TEST | Updated 2026-10-15. KI5/damnlib/tsar vehicle: per-frame handler per vehicle (audit); console shows vehicle part templates not found (JP84SpareTires, BR89SpareTiresPD, BUSHTires, SUB87Gunrack, DAMN87chevySuburbanDually, KI5CRStabilizerB16), so some spare-tire and rack parts are missing. |
| KI5PerfPatch | 3808100388 | KI5 Vehicle Performance Patch (Unofficia | 2026-09-25 | 0.0 | TEST | Updated 2026-09-25; never load-tested on 42.22.2; no console error naming it. |
| KI5trailers | 3330403100 | Trailers! | 2026-01-29 | 11.8 | TEST | Updated 2026-01-29. KI5/damnlib/tsar vehicle: per-frame handler per vehicle (audit); console shows vehicle part templates not found (JP84SpareTires, BR89SpareTiresPD, BUSHTires, SUB87Gunrack, DAMN87chevySuburbanDually, KI5CRStabilizerB16), so some spare-tire and rack parts are missing. |
| LBB42 | 3538353228 | Legendary Backpack | 2026-11-15 | 168.1 | TEST | 168.1 MB heavy content pack, updated 2026-11-15; measure frame time and RAM. |
| LetMeEatRatsAndMice | 3416205082 | Let Me Eat Rats and Mice | 2026-07-28 | 0.6 | TEST | Updated 2026-07-28; never load-tested on 42.22.2; no console error naming it. |
| LightNailsAndScrews | 3387401141 | Lightened Nails and Screws | 2026-08-01 | 0.3 | TEST | Updated 2026-08-01; never load-tested on 42.22.2; no console error naming it. |
| LT | 3387547602 | Lighter Textiles | 2026-08-01 | 0.3 | TEST | Updated 2026-08-01; never load-tested on 42.22.2; no console error naming it. |
| LynxPack | 3470485566 | Lynx Pack | 2026-03-13 | 21.0 | TEST | Updated 2026-03-13; never load-tested on 42.22.2; no console error naming it. |
| Mad_EasySetAlarm | 3566088272 | Easy Set Alarm | 2025-09-11 | 0.7 | TEST | Updated 2025-09-11; never load-tested on 42.22.2; no console error naming it. |
| MapLegendUI | 2710167561 | Map Legend UI | 2026-03-13 | 0.8 | TEST | Updated 2026-03-13; never load-tested on 42.22.2; no console error naming it. |
| MapSymbolSizeSlider | 2734705913 | Map Symbol Size Slider | 2026-08-01 | 0.3 | TEST | Updated 2026-08-01; never load-tested on 42.22.2; no console error naming it. |
| MapSymbolsPlusDeonHand | 3399645148 | Map Symbols Plus (Hand-drawn) | 2025-01-04 | 1.1 | TEST | Updated 2025-01-04; never load-tested on 42.22.2; no console error naming it. |
| melos_tiles_for_miles_pack | 2879745353 | Melos Tiles For Miles | 2026-07-29 | 1647.2 | TEST | 1647.2 MB heavy content pack, updated 2026-07-29; measure frame time and RAM. |
| MoodleFramework | 3396446795 | MoodleFramework | 2026-09-07 | 0.2 | TEST | Updated 2026-09-07; never load-tested on 42.22.2; no console error naming it. |
| MoreVarietyLoot | 3427382678 | MoreVarietyLoot | 2026-09-15 | 0.6 | TEST | Updated 2026-09-15; never load-tested on 42.22.2; no console error naming it. |
| MSXBow | 3661252602 | Makeshift Crossbow | 2026-04-17 | 20.6 | TEST | Updated 2026-04-17; never load-tested on 42.22.2; no console error naming it. |
| muldraughmilitarybaseas24 | 3496507146 | Fort Preston | 2025-12-16 | 20.8 | TEST | Updated 2025-12-16; never load-tested on 42.22.2; no console error naming it. |
| Neat_Building | 3536052310 | Neat Building [B42.12] | 2026-11-29 | 53.0 | TEST | Neat suite, updated 2026-11-29 (already newer than the audit). Watch EmpireQoL build-from-base hooks. |
| NWMF1 | 3651242585 | NWMFweaponry | 2026-03-10 | 3.2 | TEST | Updated 2026-03-10; never load-tested on 42.22.2; no console error naming it. |
| odz_fallout_riotarmorpack | 3723570902 | Fallout: Riot Armor Pack | 2026-06-14 | 9.1 | TEST | Updated 2026-06-14; never load-tested on 42.22.2; no console error naming it. |
| OpenAllContainers | 3465040406 | Open All Containers | 2026-08-09 | 23.0 | TEST | Updated 2026-08-09; never load-tested on 42.22.2; no console error naming it. |
| P4MySoCalledSnack | 2877535263 | My So-Called Snack | 2026-09-09 | 36.7 | TEST | Updated 2026-09-09; never load-tested on 42.22.2; no console error naming it. |
| P4PickingMeister | 3422220305 | Picking Meister | 2026-09-04 | 1.4 | TEST | Updated 2026-09-04; never load-tested on 42.22.2; no console error naming it. |
| P4PostFlag | 3184471683 | Post Flag | 2026-08-12 | 1.0 | TEST | Updated 2026-08-12; never load-tested on 42.22.2; no console error naming it. |
| PertsPartyTiles | 2837923608 | Perts Party Tiles | 2025-12-16 | 144.5 | TEST | Console WARN: require("Definitions/ContainerButtonsIcons") failed. Map/tile pack; 144 MB. Needed by the Louisville port (42 folder). |
| RealisticProfessionsRemastered | 3390602483 | Realistic Professions Remastered | 2026-04-09 | 0.3 | TEST | Updated 2026-04-09; never load-tested on 42.22.2; no console error naming it. |
| RepairableWindows | 3378304610 | Repairable Windows | 2026-08-13 | 6.7 | TEST | Updated 2026-08-13; never load-tested on 42.22.2; no console error naming it. |
| ReplaceBandage | 2944344655 | Replace Bandage | 2026-01-02 | 0.6 | TEST | Updated 2026-01-02; never load-tested on 42.22.2; no console error naming it. |
| RndmNames | 3452785522 | RandomName | 2025-05-01 | 0.0 | TEST | Updated 2025-05-01; never load-tested on 42.22.2; no console error naming it. |
| Rotten_91RE | 3663628428 | 'Rotten 91 RE | 2026-09-16 | 14.0 | TEST | Updated 2026-09-16. KI5/damnlib/tsar vehicle: per-frame handler per vehicle (audit); console shows vehicle part templates not found (JP84SpareTires, BR89SpareTiresPD, BUSHTires, SUB87Gunrack, DAMN87chevySuburbanDually, KI5CRStabilizerB16), so some spare-tire and rack parts are missing. |
| RUNE-EXP | 3391145494 | RuneExp | 2024-12-25 | 1.5 | TEST | Updated 2024-12-25. Console: 10 missing icon files media/ui/RUNE-EXP_icon_*.png (cosmetic). |
| RVInteriorExpansion | 3618427553 | RV Interior Expansion | 2026-05-08 | 72.2 | TEST | Updated 2026-05-08; never load-tested on 42.22.2; no console error naming it. |
| RVInteriorExpansionPart2 | 3622163276 | RV Interior Expansion Part 2 | 2025-12-12 | 18.1 | TEST | Updated 2025-12-12; never load-tested on 42.22.2; no console error naming it. |
| SHdynamicmusic | 3556702241 | SHdynamicmusic | 2026-08-22 | 1627.1 | TEST | 1.6 GB, description mentions B41 only; audit: 42.22 moved FMOD bank files. Pure taste, biggest download in the pack. |
| simonMDsTiles | 2852704777 | Simon MDs Tiles | 2026-11-04 | 808.6 | TEST | 808.6 MB heavy content pack, updated 2026-11-04; measure frame time and RAM. |
| SomewhatWater | 3582960654 | Somewhat Water | 2026-07-29 | 0.6 | TEST | Updated 2026-07-29; never load-tested on 42.22.2; no console error naming it. |
| SPIKES-PATCHES-BASIC | - | - | - | - | TEST | Workshop 3417132838 Spike's Patches, updated 2025-02-01. Console shows it loading. |
| StandardizedVehicleUpgrades3Core | 3403490889 | Standardized Vehicle Upgrades 3 - Core | 2026-10-18 | 1.0 | TEST | Console: require("Tuning2/ATA2Tuning2") failed; 24 "ATA2Tuning ERROR Icon not found Item_C4_*" lines. Armor tuning parts lack icons. |
| TacHold | 3677017550 | Tactical hold | 2026-03-04 | 2.3 | TEST | Updated 2026-03-04; never load-tested on 42.22.2; no console error naming it. |
| TacHold AR | 3677017550 | Tactical hold AIMING REQUIREMENT | 2026-03-04 | 2.3 | TEST | Updated 2026-03-04; never load-tested on 42.22.2; no console error naming it. |
| TradingTrailer | 3572122233 | Trading Trailer | 2025-11-07 | 16.5 | TEST | Updated 2025-11-07; never load-tested on 42.22.2; no console error naming it. |
| UnofficialMappersCommunityTilePack | 3628736763 | CommunityTilePack | 2026-07-18 | 219.6 | TEST | Console WARN: ContainerButtonIconsCTP require failed. Needed by the port. Description mentions "abandon". |
| UsefulBarrelsMP | 3436537035 | Useful Barrels | 2026-08-30 | 0.7 | TEST | Updated 2026-08-30; never load-tested on 42.22.2; no console error naming it. |
| VanillaFoodsExpanded | 3577903007 | Vanilla Foods Expanded | 2026-11-25 | 129.9 | TEST | 129.9 MB heavy content pack, updated 2026-11-25; measure frame time and RAM. |
| VanillaGearExpanded | 3401134276 | Vanilla Gear Expanded | 2026-09-07 | 6.0 | TEST | Updated 2026-09-07; never load-tested on 42.22.2; no console error naming it. |
| VanillaVehiclesAnimated | 3281755175 | Vanilla Vehicles Animated | 2026-11-22 | 71.2 | TEST | Console: VVA WARNING could not modify Base.Vehicles_VanRadio and Base.VVA_VanSeats_PIK_nr (script does not exist). 71 MB. |
| Waterpipes | 3546314080 | Waterpipes 42.19 | 2026-08-22 | 31.4 | TEST | Console: require("ISUI/ISLayoutManager") failed (TAInfoPump, TAInfoFlowmeter); 5 sandbox text format exceptions (cosmetic). One of 4 overlapping water mods. |
| ammomaker | 2788256295 | Ammo Maker | 2026-11-11 | 15.2 | KEEP | Updated 2026-11-11 (on/after 42.21 stable cut-off), no console error naming it. |
| ATakeABathAndShowerDepthMap | 3592172476 | Take A Bath And Shower: DepthMap fix | 2026-10-06 | 40.0 | KEEP | Updated 2026-10-06 (on/after 42.21 stable cut-off), no console error naming it. |
| AutoCook | 3388721641 | Auto Cook | 2026-11-02 | 0.2 | KEEP | Updated 2026-11-02 (on/after 42.21 stable cut-off), no console error naming it. |
| AutoTailoring | 3388183573 | Auto Tailoring | 2026-11-04 | 0.7 | KEEP | Updated 2026-11-04 (on/after 42.21 stable cut-off), no console error naming it. |
| Bandits2 | 3268487204 | Bandits | 2026-11-29 | 168.3 | KEEP | Console WARN only: require Farming/CFarmingSystem and ISCharacterScreen failed (load order). 168 MB. Updated 2026-11-29. |
| better-auto-mechanics | 3635856965 | Better Auto Mechanics | 2026-08-08 | 1.5 | KEEP | Audit KEEP; no console error naming it. |
| BurdSurvivalJournals | 3639628777 | Burd's Survival Journals | 2026-11-13 | 23.1 | KEEP | Updated 2026-11-13 (on/after 42.21 stable cut-off), no console error naming it. |
| CleanHotBar | 3461263912 | CleanHotBar | 2026-11-17 | 0.8 | KEEP | Updated 2026-11-17 (on/after 42.21 stable cut-off), no console error naming it. |
| CleanUI | 3437629766 | CleanUI [B42.12] | 2026-11-29 | 16.5 | KEEP | Updated 2026-11-29 (on/after 42.21 stable cut-off), no console error naming it. |
| damnlib | 3171167894 | that DAMN Library 0.9897b | 2026-11-24 | 43.6 | KEEP | Updated 2026-11-24 (on/after 42.21 stable cut-off), no console error naming it. |
| EmpireEatAll | - | - | - | - | KEEP | Our own mod; loaded without errors in console. |
| EmpireLoot | - | - | - | - | KEEP | Our own mod; loaded without errors in console. |
| EmpireProduction | - | - | - | - | KEEP | Our own mod; loaded without errors in console. |
| EmpireQoL | - | - | - | - | KEEP | Our own mod; loaded without errors in console. |
| EmpireSortAll | - | - | - | - | KEEP | Our own mod; loaded without errors in console. |
| EmpireStockpiles | - | - | - | - | KEEP | Our own mod; loaded without errors in console. |
| EmpireZones | - | - | - | - | KEEP | Our own mod; loaded without errors in console. |
| EvolvingTraitsWorld | 2914075159 | Evolving Traits World (ETW) | 2026-11-26 | 7.8 | KEEP | Console: require ETW_CommonServerFunctions failed (WARN, load order) and 5 "failed to parse custom sandbox option" lines (page headers). Dynamic traits are off. |
| FastRipClothes | 3280232245 | Fast Rip Clothes | 2026-11-23 | 0.3 | KEEP | Updated 2026-11-23 (on/after 42.21 stable cut-off), no console error naming it. |
| GenStreetlightRestore | 3578735933 | Generator Streetlights Restored [B42] | 2026-11-10 | 0.2 | KEEP | Updated 2026-11-10 (on/after 42.21 stable cut-off), no console error naming it. |
| GunHitFix42_22 | 3837999415 | Gun Hit Fix (42.22 zero-damage firearms) | 2026-11-11 | 0.1 | KEEP | Updated 2026-11-11 (on/after 42.21 stable cut-off), no console error naming it. |
| GunsOfMarz | 3722134990 | Guns of Marz | 2026-11-24 | 93.6 | KEEP | Console: [Gunworks/ReloadAnim] Invalid handler options for MarzGuns.MP412, COLT_SINGLE, MAC10 (animId missing), so those 3 guns may lack a reload animation. Avoid them until fixed. |
| HeavyOrdnance | 3802070967 | Gunworks Heavy Ordnance | 2026-11-07 | 14.6 | KEEP | Updated 2026-11-07 (on/after 42.21 stable cut-off), no console error naming it. |
| KAMER_RepairWall | - | - | - | - | KEEP | Workshop 3006882690 / 3002666175 [B41&B42] Repair Wall / Show Wall Health, both updated 2026-11-09 (needed for "walls can break"). |
| KAMER_WallHealth | - | - | - | - | KEEP | Workshop 3006882690 / 3002666175 [B41&B42] Repair Wall / Show Wall Health, both updated 2026-11-09 (needed for "walls can break"). |
| KillCount | 2553809727 | KillCount | 2026-12-01 | 0.6 | KEEP | Updated 2026-12-01 (on/after 42.21 stable cut-off), no console error naming it. |
| Ladders4222 | 3629835761 | Ladders?! B42.22+ (Craftable & movable l | 2026-11-13 | 2.0 | KEEP | Updated 2026-11-13 (on/after 42.21 stable cut-off), no console error naming it. |
| LCB42 | 3549294472 | Legendary Cap | 2026-11-15 | 16.4 | KEEP | Updated 2026-11-15 (on/after 42.21 stable cut-off), no console error naming it. |
| LFB42 | 3552050880 | LegendaryFannypack | 2026-11-15 | 11.0 | KEEP | Updated 2026-11-15 (on/after 42.21 stable cut-off), no console error naming it. |
| LNB42 | 3580577925 | Legendary Naginata | 2026-11-15 | 13.7 | KEEP | Console WARN: failed to parse custom sandbox option "LN.SpawnChance" (cosmetic; LN_SpawnChance 3 is read). |
| LSB42 | 3560352772 | Legendary Satchel | 2026-11-15 | 14.7 | KEEP | Updated 2026-11-15 (on/after 42.21 stable cut-off), no console error naming it. |
| mapmodmanager | 3360392628 | Map Mod Manager | 2026-11-06 | 6.3 | KEEP | Updated 2026-11-06 (on/after 42.21 stable cut-off), no console error naming it. |
| MiniHealthPanel | 2866258937 | Mini Health Panel | 2026-10-04 | 1.5 | KEEP | Updated 2026-10-04 (on/after 42.21 stable cut-off), no console error naming it. |
| ModLoadOrderSorter_b42 | 3423660713 | Mod Load Order Sorter [b42] | 2026-10-23 | 0.2 | KEEP | Updated 2026-10-23 (on/after 42.21 stable cut-off), no console error naming it. |
| MoreBuilds | 515555911 | More Builds (B42) | 2026-10-01 | 5.0 | KEEP | Updated 2026-10-01 (on/after 42.21 stable cut-off), no console error naming it. |
| Neat_Building_AddonXP | 3540503606 | Neat Building - XP & Mod Display [B42.12 | 2026-10-15 | 4.0 | KEEP | Updated 2026-10-15 (on/after 42.21 stable cut-off), no console error naming it. |
| Neat_Rocco | 3723726293 | Neat Rocco's UI | 2026-10-25 | 1.8 | KEEP | Updated 2026-10-25 (on/after 42.21 stable cut-off), no console error naming it. |
| NeatUI_Framework | 3508537032 | NeatUI_Framework | 2026-11-17 | 2.3 | KEEP | Updated 2026-11-17 (on/after 42.21 stable cut-off), no console error naming it. |
| NoWelcomeWindow | 3389338537 | No Welcome Window [B42.21+] | 2026-10-11 | 2.2 | KEEP | Updated 2026-10-11 (on/after 42.21 stable cut-off), no console error naming it. |
| NPCCrew | 3800132623 | NPC Crew | 2026-11-29 | 32.5 | KEEP | Console: "[NPC Crew] v3.14.93.1 loaded OK (Bandits mod found)". NoHostileBandits true, MaxCrewPerPlayer 12. |
| P4HasBeenRead | 2544353492 | Has Been Read | 2026-10-10 | 1.3 | KEEP | Updated 2026-10-10 (on/after 42.21 stable cut-off), no console error naming it. |
| P4TidyUpMeister | 2769706949 | Tidy Up Meister | 2026-11-23 | 1.3 | KEEP | Updated 2026-11-23 (on/after 42.21 stable cut-off), no console error naming it. |
| PlaceAnywhereMod | 3613917826 | PlaceAnywhereMod | 2026-10-01 | 0.7 | KEEP | Updated 2026-10-01 (on/after 42.21 stable cut-off), no console error naming it. |
| Project_Cook | 3490188370 | Project Cook [Legacy] | 2026-11-17 | 8.3 | KEEP | Updated 2026-11-17 (on/after 42.21 stable cut-off), no console error naming it. |
| Project_Cook_Pixel_Icon_Pack | 3490188370 | Project Cook Pixel Icon Pack [Legacy] | 2026-11-17 | 8.3 | KEEP | Updated 2026-11-17 (on/after 42.21 stable cut-off), no console error naming it. |
| PROJECTRVInterior42 | 3543229299 | [B42]PROJECT RV Interior | 2026-10-26 | 21.5 | KEEP | Updated 2026-10-26 (on/after 42.21 stable cut-off), no console error naming it. |
| PSR | 3725311427 | Plysken Solar Revolution | 2026-11-20 | 6.3 | KEEP | Updated 2026-11-20 (on/after 42.21 stable cut-off), no console error naming it. |
| RainCleansBlood | 2956146279 | Rain Cleans Blood | 2026-09-25 | 2.3 | KEEP | Audit KEEP; no console error naming it. |
| REDLIBRARY | 3705029261 | Red Library | 2026-10-01 | 0.4 | KEEP | Updated 2026-10-01 (on/after 42.21 stable cut-off), no console error naming it. |
| ReducedWoodWeight2x41 | 2377867605 | 50% Wood Weight | 2026-10-08 | 0.2 | KEEP | Updated 2026-10-08 (on/after 42.21 stable cut-off), no console error naming it. |
| ReloadBackAgain | 3837229266 | Reload Those Weapons Again | 2026-11-16 | 0.1 | KEEP | Updated 2026-11-16 (on/after 42.21 stable cut-off), no console error naming it. |
| SandboxSettings | 3386906181 | [B42] Sandbox Options | 2026-10-03 | 9.3 | KEEP | Updated 2026-10-03 (on/after 42.21 stable cut-off), no console error naming it. |
| SaucedCarts | 3651954650 | SaucedCarts - Pushable Carts | 2026-10-04 | 9.0 | KEEP | Updated 2026-10-04 (on/after 42.21 stable cut-off), no console error naming it. |
| SaucedTrolleys | 3653487630 | SaucedTrolleys - Custom Carts | 2026-02-05 | 3.9 | KEEP | Audit KEEP; no console error naming it. |
| ShelterHold_Beehive | 3596827035 | ShelterHold: Beehive | 2026-11-16 | 11.1 | KEEP | Updated 2026-11-16 (on/after 42.21 stable cut-off), no console error naming it. |
| SimonMDLVHarbor | 3149613879 | Louisville Shipping Port | 2026-11-28 | 14.5 | KEEP | Updated 2026-11-28 (on/after 42.21 stable cut-off), no console error naming it. |
| SimpleReadWhileWalking41 | 2845952197 | Read While Walking | 2026-11-18 | 0.1 | KEEP | Updated 2026-11-18 (on/after 42.21 stable cut-off), no console error naming it. |
| StarlitLibrary | 3378285185 | Starlit Library | 2026-11-30 | 0.4 | KEEP | Updated 2026-11-30 (on/after 42.21 stable cut-off), no console error naming it. |
| SWMG | 3722064198 | Gunworks-gang | 2026-11-24 | 1.1 | KEEP | Updated 2026-11-24 (on/after 42.21 stable cut-off), no console error naming it. |
| TakeABathAndShowerNew | 3592172476 | Take A Bath And Shower [SP/MP] | 2026-10-06 | 40.0 | KEEP | Updated 2026-10-06 (on/after 42.21 stable cut-off), no console error naming it. |
| TchernoLib | 3389605231 | TchernoLib | 2026-10-30 | 0.8 | KEEP | Updated 2026-10-30 (on/after 42.21 stable cut-off), no console error naming it. |
| Tempo_PerfKit | 3736629791 | Tempo - A Performance & FPS Optimizer | 2026-09-28 | 0.5 | KEEP | Performance mod; console shows it detects Bandits2 and Waterpipes. |
| TheShortcut | 3470659758 | TheShortcut [Legacy] | 2026-11-30 | 9.5 | KEEP | Updated 2026-11-30 (on/after 42.21 stable cut-off), no console error naming it. |
| tsarslib | 3402491515 | Tsar's Common Library | 2026-12-01 | 11.0 | KEEP | Updated 2026-12-01 (on/after 42.21 stable cut-off), no console error naming it. |
| UnifiedCarryWeightFramework | 3682045254 | Unified Carry Weight Framework | 2026-08-31 | 0.1 | KEEP | Needed by Evolving Traits World (its mod.info requires it). The 26 Nov CUT is superseded. |
| VB_CommonSense | 3750253491 | Common Sense | 2026-11-19 | 0.9 | KEEP | Updated 2026-11-19 (on/after 42.21 stable cut-off), no console error naming it. |
| VehicleRepairOverhaul | 2757712197 | Vehicle Repair Overhaul [build 41] | 2026-11-16 | 3.4 | KEEP | Updated 2026-11-16 (on/after 42.21 stable cut-off), no console error naming it. |
| VehicleSalvageOverhaulB42 | 2757712197 | Vehicle Salvage Overhaul [build 42] | 2026-11-16 | 3.4 | KEEP | Updated 2026-11-16 (on/after 42.21 stable cut-off), no console error naming it. |
| VestandOveralls | 2914817886 | Vest + Overalls B42 | 2026-10-09 | 3.2 | KEEP | Updated 2026-10-09 (on/after 42.21 stable cut-off), no console error naming it. |
| VMZNEW | 3436499337 | Vehicle Military Zones | 2026-10-03 | 0.4 | KEEP | Updated 2026-10-03 (on/after 42.21 stable cut-off), no console error naming it. |
| VVA_cullseats | 3281755175 | Vanilla Vehicles Animated: disable passe | 2026-11-22 | 71.2 | KEEP | Updated 2026-11-22 (on/after 42.21 stable cut-off), no console error naming it. |
| VVA_PikamyDelight | 3281755175 | Vanilla Vehicles Animated: Pikamy's Deli | 2026-11-22 | 71.2 | KEEP | Updated 2026-11-22 (on/after 42.21 stable cut-off), no console error naming it. |
| VVA_snapDoors | 3281755175 | Vanilla Vehicles Animated: Snappy Doors | 2026-11-22 | 71.2 | KEEP | Updated 2026-11-22 (on/after 42.21 stable cut-off), no console error naming it. |
| VVA_transparentWindows | 3281755175 | Vanilla Vehicles Animated: window transp | 2026-11-22 | 71.2 | KEEP | Updated 2026-11-22 (on/after 42.21 stable cut-off), no console error naming it. |
| WashFix | 3460812542 | Washing Menus Improved [Legacy B42.12] | 2026-11-29 | 4.2 | KEEP | Updated 2026-11-29 (on/after 42.21 stable cut-off), no console error naming it. |
| YAPZLib | 3624971238 | Yet Another PZ Library | 2026-10-03 | 0.1 | KEEP | Updated 2026-10-03 (on/after 42.21 stable cut-off), no console error naming it. |
| ZombiesOnMap | 3764035961 | Zombies On Map | 2026-07-13 | 0.7 | KEEP | Audit KEEP; no console error naming it. |

## 3. Additions (main deliverable)

None of these is installed or subscribed on the PC yet (checked in `D:\SteamLibrary\steamapps\workshop\content\108600`). The only requirement already installed is NeatUI Framework 3508537032 (needed by Dead Man's Stash). Sizes and dates are live Steam values from 1 Dec 2026.

How I judged "B42.22 evidence": explicit 42.22 text on the page, or Nov 2026 comments without errors. A "Build 42" tag alone is weak and is marked so. I did not read the mods' Lua. Mod ids come from the page text or from the author's repo; where the page does not publish one it says so, and the id must be read from `mods\<folder>\42*\mod.info` after subscribing. `tools/ready-to-play.ps1` already prints missing ids.

### First wave: add now (6 items, 8 Workshop ids to subscribe)

| # | Item (Workshop id) | Enable these `mod =` lines | Requires (Workshop id, mod id, on PC?) | Existing save? | Sandbox values for King's rules | Load order and clashes | Updated, size, subs | B42.22 evidence | Perf risk |
|---|---|---|---|---|---|---|---|---|---|
| 1 | **Military Drop - Radio Supply Airdrops** (3811752923) | `batman_MilitaryDrop` (skip `batman_MilitaryDropJammer`, a separate optional mod) | Belt Walkie-Talkie 3817018338 `batman_BeltRadio` (not on PC); Signal Smoke 3811010882 `batman_SignalSmoke` (not on PC); Tooltiplib 3694097672 `TooltipLib` (not on PC). Required ids read from the mod's own mod.info on GitHub. | **Yes.** It is a radio and event system, not map or loot-table. The first drop only starts when King calls it from a military radio. | `MilitaryDrop.MinZombies=0`, `MilitaryDrop.MaxZombies=0` (no guard zombies, per its own tooltip). Leave rotor and landing noise at default: they pull existing zombies. `CrashGunfire` stays false (default). `DecoyEnabled` true is fine (a siren that lures existing hordes away). 71 options total; the rest are drop timing and trust. | Put it after TooltipLib, BeltRadio and SignalSmoke. Author added TVRadio ReInvented support in 0.8.3 (not in our pack, so n/a). One 13 Nov comment says NPC Crew survivors and Bandits stopped appearing alongside it, but the cause there was TVRadio; unverified, so watch the NPC Crew beacon on the first day. No overlap with Guns of Marz: requisition lots are built from loot tables, so Marz items can appear in them. Needs a military radio and memos (about 1 in 10 army or police zombies carry one). | 2026-11-26, 11.6 MB, 5.3k subs. Deps: 0.1 MB, 3.2 MB, 0.4 MB (updated 2026-10-21, 2026-10-21, 2026-10-08) | Page says "Build 42.22, Singleplayer & Multiplayer, Standalone". Repo commit 19 Nov "target 42.22". Author answers comments (28 Nov). | Low to medium. 11.6 MB, event handlers; 71 options. The deps are tiny. |
| 2 | **Zombie Visibility Fix + Stair-O-Vision** (3814073243) | `ZombieVisibilityFix` | none | **Yes.** | none | Replaces the deprecated Check Around (already cut). No clash. Comments on 29 Nov: one FPS-in-woods report the author says is not this mod. | 2026-11-08, 0.1 MB, 193k subs | Description has a "B42.22 pre-release note". | Very low |
| 3 | **Julles Tanker Trucks** (3833260073) | `JullesLiquidTankers` | none | **Yes, only in unexplored areas.** Tankers spawn like vanilla cars (author FAQ, 23 Nov). Construction-site concrete tankers can still appear after you have been there. | Spawn weights are sandbox options (the 27 Nov comment asks about the percentages). Keep default or "low": a tanker is only a loot-and-haul vehicle. No zombies. | Works with SVU3 armor, VVA and KI5 per the page. Overlaps the 4 water mods already in the pack (Waterpipes, TankWater, SomewhatWater, UsefulBarrelsMP), but adds a vehicle, not a system. A 15 Nov comment: rear parts cannot be repaired (so far unfixed in the thread). | 2026-11-13, 49.1 MB, 19.9k subs | Page tag "B42 MP". Nov comments to 27 Nov, no error reports besides the repair bug. | Low (one vehicle model) |
| 4 | **Second Back Slot** (3819163031) | id not on the page (read mod.info) | none | **Yes.** Hotbar slots after "Back" shift up by one, so check hotbar keys once. | `Required Strength Level = 0` (slot unlocked from the start). | Comment 12 Nov: "kinda bugs out with weapon sling mods". Pack has Authentic Z, Legendary, EFTBP, Cerberus and Lynx backpacks; a 20 Oct user comment lists Authentic Z, EFTBP and Legendary backpacks running with it. Fits Guns of Marz (rifle + shotgun on the back). | 2026-10-23, 0.0 MB, 35k subs | Comment 16 Nov: "Works fine in MP 42.22 so far." | Very low |
| 5 | **Johnson's Weapon Racks** (3835057498) | `SuporteFuzis` | none | **Yes.** Furniture you build. | none known | New 3D racks and cabinets (100 capacity metal, 80 wood, weapons and ammo only). EmpireSortAll and the base registry may treat them as boxes: test that "sort all" does not choke on them. Fits Guns of Marz display. | 2026-11-27, 2.4 MB, 46.5k subs | Updated 3 days ago; comment page empty; only "Build 42" tag (weak). | Low (3D models in view) |
| 6 | **Barricade The Door** (3807705597) | id not on the page (read mod.info) | none | **Yes.** | Door health multiplier: x5 (sandbox choices x1/x3/x5/x10). | Locks a door with a chair; slows zombies and NPCs. Hands-off friendly. No clash known. | 2026-10-01, 0.1 MB, 24.8k subs | Only "Build 42" tag and no comments (weak). Small enough that the risk is low. | Very low |

### Later, or needs a new save

| Item (Workshop id, mod id) | Why later | Existing save? | Notes |
|---|---|---|---|
| **Lugli - Dead Man's Stash** (3842379885, `Lugli_DeadMansStash`; requires NeatUI Framework 3508537032 `NeatUI_Framework`, already on the PC) | Hidden locked crates in about 1 building in 14 with better loot, found by key, code or lockpick; loud ways draw existing zombies (noise only). Author says a save-state bug (30 Nov comment: "it is not there" text when opening a box) is fixed in the next update, which has not shipped. Wait for that update. | Only buildings you have not loaded yet get stashes (chunk generation). | 2026-11-23, 7.8 MB, 9.4k subs. |
| **GarageWorks** (3827271522, id not on page) | Tire racks, battery cabinets, light garage storage (69k subs, 17.8 MB, 2026-11-09). Comments: "an error every time they press a key" (16 Nov), fuel-can rack not compatible with damnlib military cans (29 Nov), gas canister storage cannot hold gasoline (30 Nov). Wait. | Yes. | Fits vehicle upkeep. |
| **STFO 3T: Traps, Turrets and Towers** (3838240933, `STFO`) | Base defence: spring guns, motion floodlights, electric fences, turrets. Fits "harder base defence", but it is a **beta**, needs 42.22 exactly (a user lost it on 42.21), and it converts electric fences you have already built into the new "electric railing". Zombies hop it when unpowered. Author notes A-Life NPC compatibility is not done; NPC Crew unverified. | Yes, but changes existing electric fences. | 2026-11-26, 19.1 MB, 4.5k subs. Traps only start watching zombies once one is built, so cost is near zero until used. |
| **Collapse - Destructible Buildings** (3831085225, `TilterWreck`) | Walls shatter into pieces; vehicles break fences and trees. Fun for the "walls can break" theme but 61 MB, the author gives an FPS slider because big collapses drop FPS, and a comment says helicopters smash through houses. Measure after the first wave. | Yes. | 2026-11-20, 9.7k subs. |
| **LiveWater** (3842634322, `batman_LiveWater`; also `batman_LiveWaterViewpoint` only if Project Viewpoint is used) | Pumps, pipes and sprinklers. Works, but the pack already has four water mods; a fifth needs the bake-off first. | Yes. | 2026-11-27, 7.3 MB, 19k subs. |
| **Farming Zone** (3838784593, `FarmingZone`) | Crop list for painted fields. Our EmpireQoL AutoFarm already waters and harvests in painted zones, so it adds a manual list only. | Yes. | 2026-11-25, 1.6 MB. |

### Rejected after reading

| Item | Reason |
|---|---|
| toot's Base Defense (3825722984) | Three performance reports 14 to 22 Nov: barbed-wire check spikes of 18 to 57 ms every few seconds even when unused. Against "performance matters" on a Ryzen 5 3600. |
| Dynamic Outposts (3791152383) | Unclaimed outposts "turn into Zombie Hives" and claimed ones are attacked by hordes: spawns zombies. |
| Radio Traders B42 (3807707103) | Sends NPC runners to 52 posts around the map (v3.7): another NPC layer beside NPC Crew and Bandits, 161 MB. |
| Physical Bullets (3839695306) | Requires ZombieBuddy, a Java loader; TIS does not support Java mods and we dropped them. |
| Living World [NPC] (3837614147), Stay With Me (3800989007) | A second NPC system next to NPC Crew. |
| Julles Portable Ladders (3836958908) | Pack already has Ladders4222. |

### Lines to add (paste into the `mods` block after the existing ones, then re-run `tools/ready-to-play.ps1`)

```
    mod = TooltipLib,
    mod = batman_BeltRadio,
    mod = batman_SignalSmoke,
    mod = batman_MilitaryDrop,
    mod = ZombieVisibilityFix,
    mod = JullesLiquidTankers,
    mod = SuporteFuzis,
    mod = <Second Back Slot id from its mod.info>,
    mod = <Barricade The Door id from its mod.info>,
```

Subscribe: 3694097672, 3811010882, 3817018338, 3811752923, 3814073243, 3833260073, 3819163031, 3835057498, 3807705597.

### Removals to do at the same time (FIX and CUT)

1. **Unsubscribe the dead items still on disk** (none are enabled in the save): Guns of 93 3183820077 (78 MB), Ammo Loot Drop for Guns of 93 3404184088, Knox Survivors 3749727604, More Traits Legacy 1299328280, old Common Sense 2875848298, Check Around 3300688173, Military Tool Kit 2705406713, Erika's Furniture Store 3363546437, Auto Mechanics 3387539308, Swap It 2366717227, On the Door 3056481712, 41.78+ Propane Torch Fix 2883755057, old Simple Flashlight on Belt 3394588830, Load All Magazines 2920899878, Every Texture Optimized 3119788162 (269 MB). Also the third-party tile packs the old Harbor needed (`DylansTiles`, `tkTiles_01`, `Diederiks Tile Palooza`, 144 MB): the 42 folder of the port no longer requires them. 
2. **Remove from the mod list:** ~~`ProximityInventory`~~ (reversed: kept), `IMWSEnergyDrinks` (keep `IMWSEnergyDrinksNEW`), `KnownAndCollected` + `KnownAndCollected42.13patch` (keep `P4HasBeenRead`), `GenRange` (keep `BetterGeneratorInfo`).
3. **Settings fixes** from section 4 (Reactive Sound Events zombie and scream scenes, population peak, migration).
4. **Watch:** Neat_Crafting batch bug (section 2), three Marz guns without reload animation.

## 4. Settings (current save)

I could not decode `map_sand.bin` (binary, no decoder in the repo tools). I used the sandbox echo the game wrote into `console.txt` when it loaded the save at 14:18 today ("Sandbox Options:" block). That is what the engine read from this save, so it is the live value. Preset file `Sandbox Presets\EmpirePlay.cfg` (27 Nov) was not needed. Enum meanings come from the game's own `Translate\EN\Sandbox.json`.

| Setting | Live value | Meaning | King's rule |
|---|---|---|---|
| `ZombieRespawn` | 4 | None | OK |
| `RespawnHours`, `RespawnUnseenHours`, `RespawnMultiplier` | 0, 0, 0 | no respawn | OK |
| `HoursForLootRespawn` | 0 | loot never respawns | OK |
| `SprinterPercentage` | 0 (with `Speed` 4 = Random) | no sprinters; mix of fast shamblers and shamblers | OK |
| `PopulationMultiplier` / `PopulationStartMultiplier` | 1.2 / 1.0 | High | OK |
| `PopulationPeakMultiplier` / `PopulationPeakDay` | **1.5 / 28** | population climbs from 1.0 to 1.5 by day 28 | **BREAKS "no new zombies".** Set peak to 1.0 (or 1.2) so nothing is added over time. |
| `ZombieMigrate` | **true** | existing zombies may walk into empty cells | **Borderline.** Cleared areas can refill. Set false. |
| `RedistributeHours` | **12** | zombies move to empty parts of the same cell; 0 disables | **Borderline.** Set 0 with the line above. |
| `Helicopter` | 3 | Sometimes. Vanilla event, noise only, draws existing zombies | OK |
| `MetaEvent` | **3** | Often (1 Never, 2 Sometimes, 3 Often): distant gunshots that attract zombies | Does not spawn zombies. Often is the highest value; Sometimes (2) is calmer if King sees surprise trains of zombies. |
| `ReactiveSEEvents.EnableZombieEvents`, `ReactiveSEScenes.EnableZombieScene` | **true**, ZombieSceneMin/Max **8 / 16** | option names say a zombie scene of 8 to 16 zombies (I did not read the mod's Lua) | **BREAKS the rule.** Set `EnableZombieScene=false`. |
| `ReactiveSEScenes.EnableScreamScene`, `ScreamZombieCount` | **true**, 3 | scream scene spawns 3 zombies | **BREAKS the rule.** Set false or count 0. |
| `ReactiveSEScenes.EnableGunfightScene`, `EnableVehicleCrashScene`, `CorpseCount` 3, `EventSceneChance` 100 | true | spawns corpses and loot at event sites, no live zombies | Fun, allowed (corpse and loot scenes). |
| `ZombiesCountBeforeDelete` | 300 | vanilla default | OK |
| `PlayerSpawnZombieRemoval` | 1 | zombies removed around spawn | OK |
| `GeneratorFuelConsumption` | **0.01** | almost free generator fuel (vanilla 1.0) | Not in any repo doc. Probably deliberate for hands-off power; confirm with King. **King 1 Dec: "Normal fuel use"; 77_HouseRules sets 1.0.** |
| `CarSpawnRate` 3, `TrafficJam` true, `LockedCar` 4, `CarGasConsumption` 1.0 | | roads have cars, jams exist | Matches "driving is not danger" |
| `BanditsNPC.NoHostileBandits`, `MaxCrewPerPlayer` | true, 12 | no raids; crew cap 12 | OK |
| `EvolvingTraitsWorld.DisableAllDynamicTraits` | true | no traits gained or lost | OK |
| `MarzGuns.LootMultiplier` | 1.0 | | OK |

Everything else echoed was default or loot scaling already decided in PLAY-READY (food, medical, mechanics and materials at 3.0, ammo and guns at 1.0, `RemoveZombieLoot` false).

How to apply the three fixes: in game, Options > Mods > Reactive Sound Events (scene toggles) and the sandbox page for Population and Zombie Migration. Population and migration changes on an existing save apply to cells not yet loaded; cells already visited keep their count.

Unverified or not done in this review: nothing was launched or played; I read no mod Lua; Steam comment pages were read only for the additions and the airdrop candidates (several pages answered 429 earlier and were re-fetched); the per-mod KEEP/TEST verdicts for the 77 auto-KEEP items rest on update date plus absence of a console error.
