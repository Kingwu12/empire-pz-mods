#!/usr/bin/env bash
# Runs every Lua mock test in this folder; exits non-zero if any fails.
#   bash tests/chores/run_all.sh                  (fengari must be on NODE_PATH: npm i --no-save fengari)
#   ORIG_SORTER=/path/to/EmpireSortAll_Client.orig.lua bash tests/chores/run_all.sh   (adds the sorter A/B checks)
set -u
cd "$(dirname "$0")/../.."
Q=EmpireQoL/42/media/lua/client
S=EmpireSortAll/42/media/lua/client
R=tests/chores/runner.js
failed=0
run() {
  local name=$1; shift
  local out; out=$(node "$R" "$@" 2>&1); local rc=$?
  local tally; tally=$(printf '%s\n' "$out" | grep -E '^[0-9]+ checks' | tail -1)
  if [ $rc -ne 0 ]; then
    failed=1; echo "FAIL $name: ${tally:-no tally}"
    printf '%s\n' "$out" | grep -E '^FAIL|LUA ERROR' | head -20
  else
    echo "ok   $name: $tally"
  fi
}
run chores     $Q/13_AutoChores.lua tests/chores/chores_test.lua
run needs      $Q/13_AutoChores.lua tests/chores/needs_test.lua $Q/14_AutoNeeds.lua
run farm       $Q/13_AutoChores.lua tests/chores/farm_test.lua $Q/15_AutoFarm.lua
run production $Q/13_AutoChores.lua tests/chores/production_test.lua $Q/16_AutoProduction.lua \
               EmpireProduction/42/media/lua/shared/EmpireProd_Core.lua $S/EmpireSortAll_Config.lua
run restock    $Q/13_AutoChores.lua tests/chores/restock_test.lua $Q/17_PreTripRestock.lua
run basecache  $Q/31_BaseCache.lua tests/chores/basecache_test.lua
run perfguard  $Q/02_PerformanceGuard.lua tests/chores/performanceguard_test.lua
run sorter     $S/EmpireSortAll_Client.lua tests/chores/sorter_test.lua $S/EmpireSortAll_Config.lua ${ORIG_SORTER:-}
run storagemenu $S/EmpireSortAll_Client.lua tests/chores/storagemenu_test.lua
run overview $S/EmpireSortAll_Client.lua tests/chores/overview_test.lua $S/EmpireSortAll_Overview.lua $S/EmpireSortAll_Config.lua
run waypoints $Q/18_Waypoints.lua tests/chores/waypoints_test.lua
run travelmenu $Q/18_Waypoints.lua tests/chores/travelmenu_test.lua $Q/20_TravelMenu.lua
run empiremenu $Q/21_EmpireMenu.lua tests/chores/empiremenu_test.lua
run cheats    $Q/50_Cheats.lua tests/chores/cheats_test.lua
run vehiclecheck $Q/42_VehicleCheck.lua tests/chores/vehiclecheck_test.lua
run unstick    $Q/41_VehicleUnstick.lua tests/chores/unstick_test.lua
run trailerplace $Q/33_TrailerPlace.lua tests/chores/trailerplace_test.lua $Q/18_Waypoints.lua $Q/41_VehicleUnstick.lua
run roofplumbing $Q/40_RoofPlumbing.lua tests/chores/roofplumbing_test.lua
run enginestart EmpireLoot/42/media/lua/client/EmpireLoot.lua tests/chores/enginestart_test.lua
run mechrepair  $Q/47_QuickRepair.lua tests/chores/mechanics_repair_test.lua
run mechreplace $Q/48_QuickReplace.lua tests/chores/mechanics_replace_test.lua
run mechparts   $Q/45_MechanicFromBase.lua tests/chores/mechanics_parts_test.lua
run mechcraft   $Q/44_CraftFromBase.lua tests/chores/mechanics_craft_test.lua $Q/46_M998PartCompat.lua
run craftbatch  $Q/44_CraftFromBase.lua tests/chores/craftbatch_test.lua
run buildpanel  $Q/44_CraftFromBase.lua tests/chores/buildpanel_test.lua $Q/31_BaseCache.lua
run recovery    EmpireNPC/media/lua/client/13_Recovery.lua tests/chores/recovery_test.lua
run deathrescue $Q/51_DeathRecovery.lua tests/chores/deathrecovery_test.lua
run deathgear   $Q/51_DeathRecovery.lua tests/chores/deathgear_test.lua
run furniture $Q/43_FurnitureClear.lua tests/chores/furniture_test.lua
run deleteitem $Q/37_DeleteItem.lua tests/chores/deleteitem_test.lua
run placeheavy $Q/55_PlaceHeavy.lua tests/chores/placeheavy_test.lua
run containerclose $Q/56_ContainerClose.lua tests/chores/containerclose_test.lua
run beaconbase $Q/57_BeaconFromBase.lua tests/chores/beaconbase_test.lua
run crewarea   $Q/58_CrewBaseArea.lua tests/chores/crewarea_test.lua
run crewautobase $Q/59_CrewAutoBase.lua tests/chores/crewautobase_test.lua EmpireZones/42/media/lua/shared/EmpireZones_Core.lua
run crewcrates $S/EmpireSortAll_Config.lua tests/chores/crewcrates_test.lua
run crewqol    $Q/54_CrewQoL.lua tests/chores/crewqol_test.lua $S/EmpireSortAll_Config.lua
run crewammo   $Q/60_CrewAmmo.lua tests/chores/crewammo_test.lua
run crewgear   $Q/61_CrewGear.lua tests/chores/crewgear_test.lua $Q/54_CrewQoL.lua $S/EmpireSortAll_Config.lua
run crewreloader $Q/62_CrewReloader.lua tests/chores/crewreloader_test.lua
run crewjobs   $Q/63_CrewAutoJobs.lua tests/chores/crewjobs_test.lua
run crewsetup  $Q/63_CrewAutoJobs.lua tests/chores/crewsetup_test.lua tests/chores/npccrew_standin.lua
run homebags   $Q/64_HomeBags.lua tests/chores/homebags_test.lua $Q/13_AutoChores.lua
run crewfarm   $Q/65_CrewFarm.lua tests/chores/crewfarm_test.lua EmpireZones/42/media/lua/shared/EmpireZones_Core.lua \
    EmpireZones/42/media/lua/client/EmpireZones_Paint.lua
run kingsbed   $Q/66_KingsBed.lua tests/chores/kingsbed_test.lua
run crewautofarm $Q/67_CrewAutoFarm.lua tests/chores/crewautofarm_test.lua
run crewhandsoff $Q/79_CrewHandsOff.lua tests/chores/crewhandsoff_test.lua $S/EmpireSortAll_Config.lua
run crewfastfwd $Q/68_CrewFastForward.lua tests/chores/crewfastfwd_test.lua
run crewrestock $Q/69_CrewRestock.lua tests/chores/crewrestock_test.lua $Q/63_CrewAutoJobs.lua
run crewtools  $Q/69_CrewRestock.lua tests/chores/crewtools_test.lua $Q/63_CrewAutoJobs.lua
run woodyard   $Q/82_CrewWoodYard.lua tests/chores/woodyard_test.lua $Q/76_CrewEconomy.lua
run crewnear   $Q/85_CrewNearBase.lua tests/chores/crewnear_test.lua
run crewlivestock $Q/86_CrewLivestockGovernor.lua tests/chores/crewlivestock_test.lua
run crewwork   $Q/75_CrewWork.lua tests/chores/crewwork_test.lua $Q/62_CrewReloader.lua
run crewpipes  $Q/75_CrewWork.lua tests/chores/crewpipes_test.lua $Q/62_CrewReloader.lua $Q/76_CrewEconomy.lua \
    $Q/84_CrewThirst.lua
run crewecon   $Q/76_CrewEconomy.lua tests/chores/crewecon_test.lua $Q/78_CrewEconomyUI.lua $Q/84_CrewLedger.lua
run crewcatchup $Q/81_CrewCatchUp.lua tests/chores/crewcatchup_test.lua $Q/75_CrewWork.lua $Q/62_CrewReloader.lua \
    $Q/76_CrewEconomy.lua $Q/84_CrewHunger.lua $Q/84_CrewThirst.lua
run crewawaywork $Q/84_CrewAwayWork.lua tests/chores/crewawaywork_test.lua $Q/76_CrewEconomy.lua
run crewhunger $Q/84_CrewHunger.lua tests/chores/crewhunger_test.lua $Q/76_CrewEconomy.lua
run crewthirst $Q/84_CrewThirst.lua tests/chores/crewthirst_test.lua $Q/76_CrewEconomy.lua
run crewui     $Q/78_CrewEconomyUI.lua tests/chores/crewui_test.lua $Q/76_CrewEconomy.lua $Q/63_CrewAutoJobs.lua \
               tests/chores/npccrew_standin.lua $Q/84_CrewLedger.lua
run crewledger $Q/84_CrewLedger.lua tests/chores/crewledger_test.lua $Q/76_CrewEconomy.lua
run crewplanner $Q/80_CrewPlanner.lua tests/chores/crewplanner_test.lua $Q/63_CrewAutoJobs.lua $Q/76_CrewEconomy.lua \
    $Q/78_CrewEconomyUI.lua
run crewstuck $Q/76_CrewEconomy.lua tests/chores/crewstuck_test.lua $Q/83_CrewHelpUp.lua $Q/80_CrewPlanner.lua
run crewsleep  $Q/81_CrewSleep.lua tests/chores/crewsleep_test.lua $Q/63_CrewAutoJobs.lua $Q/66_KingsBed.lua
run kat1      $Q/70_Kat1Suspension.lua tests/chores/kat1_test.lua
run solarconnect $Q/71_SolarMapBuildings.lua tests/chores/solarconnect_test.lua
run crewaway   $Q/72_CrewAwayWatch.lua tests/chores/crewaway_test.lua
run crewpresence $Q/82_CrewPresence.lua tests/chores/crewpresence_test.lua $Q/76_CrewEconomy.lua
run solarbase  $Q/73_SolarBase.lua tests/chores/solarbase_test.lua
run houserules $Q/77_HouseRules.lua tests/chores/houserules_test.lua
run hordenight $Q/74_HordeNight.lua tests/chores/hordenight_test.lua
run finditem   $Q/19_FindItem.lua tests/chores/finditem_test.lua
run zone       EmpireZones/42/media/lua/shared/EmpireZones_Core.lua tests/chores/zone_test.lua "$(cat $Q/29_BaseRegistry.lua)"
run zonepaint  EmpireZones/42/media/lua/client/EmpireZones_Paint.lua tests/chores/zonepaint_test.lua EmpireZones/42/media/lua/shared/EmpireZones_Core.lua
run keyclash  $Q/22_KeyClash.lua tests/chores/keyclash_test.lua
run banditcars $Q/51_BanditCarParts.lua tests/chores/banditcars_test.lua
run basestorage $Q/52_BaseStorage.lua tests/chores/basestorage_test.lua $Q/19_FindItem.lua
run loothaul    $Q/53_LootHaul.lua tests/chores/loothaul_test.lua
run eventtimer  $Q/01_EventTimer.lua tests/chores/eventtimer_test.lua
run carlag     $Q/03_CarLag.lua tests/chores/carlag_test.lua $Q/01_EventTimer.lua
run cardoor    $Q/04_CarDoor.lua tests/chores/cardoor_test.lua
# Needs the vanilla loot tables (not shipped here): VANILLA_ITEMS=<42.22.2>/media/lua/server/Items
if [ -n "${VANILLA_ITEMS:-}" ]; then
  run stockpiles EmpireStockpiles/42/media/lua/server/Items/EmpireStockpiles.lua tests/chores/stockpiles_test.lua \
      "$VANILLA_ITEMS/ProceduralDistributions.lua" "$VANILLA_ITEMS/Distributions.lua"
fi
# King's 1-2 Dec logs: 339 stack traces from BanditBrain.Get(nil). A pcall catches the error, but the real game
# still prints a 30-line stack trace for it, so a one-line pcall'd BanditBrain.Get(x) must check x first.
bg=$(find Empire* -name '*.lua' -print0 | xargs -0 perl -ne 'if (/pcall\(function\(\).*?BanditBrain\.Get\(([\w.]+)\)/) { my $q = quotemeta($1); print "$ARGV:$.\n" unless /if $q then|$q and BanditBrain\.Get/ } close ARGV if eof')
if [ -n "$bg" ]; then failed=1; echo "FAIL brainget: pcall'd BanditBrain.Get without a nil check at:"; printf '%s\n' "$bg"
else echo "ok   brainget: every pcall'd BanditBrain.Get checks its argument"; fi
# King's 2 Dec log: 84_CrewLedger called si:getTypeString(), which 42.22's script Item does not have. A pcall catches
# it, but the game prints "tried to call nil" with a stack trace every time. Methods 42.22 lacks, called as :name(.
gone=$(find Empire* -name '*.lua' -print0 | xargs -0 perl -ne 's/--.*$//; print "$ARGV:$.\n" if /:(getTypeString)\(/; close ARGV if eof')
if [ -n "$gone" ]; then failed=1; echo "FAIL gonemethods: a call to a method 42.22 does not have at:"; printf '%s\n' "$gone"
else echo "ok   gonemethods: no calls to methods 42.22 does not have (getTypeString)"; fi
# PC tool (PowerShell): adds new preset mods to an existing save. Skips itself when pwsh is missing.
if out=$(bash tests/tools/add_to_save_test.sh 2>&1); then printf '%s\n' "$out" | tail -1
else failed=1; printf '%s\n' "$out" | grep -E 'FAIL' | head -20; fi
exit $failed
