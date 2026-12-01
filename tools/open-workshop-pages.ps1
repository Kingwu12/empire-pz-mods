# Opens each Workshop page the Empire pack still needs in the Steam client (already signed in),
# one at a time, so all that is left for you is clicking Subscribe (or Unsubscribe). Pages for items
# already on this PC are skipped, and an Unsubscribe page only opens while the item is still installed,
# so after the first run this only shows what is left.
#   .\tools\open-workshop-pages.ps1          opens page 1, waits for Enter, opens page 2, ...
#   .\tools\open-workshop-pages.ps1 -List    only prints the list, opens nothing
# Run it in PowerShell on the PC. Afterwards: .\tools\ready-to-play.ps1
param([switch]$List)

# 1 Dec 2026 (docs/ADD-MODS-2026-12-01.md, docs/PACK-REVIEW-2026-12-01.md sections 3 and 4): the first wave of new
# mods, then the dead Workshop items still on disk. Earlier waves are all subscribed already.
$items = @(
    @('3694097672', 'Subscribe',   'Tooltiplib (mod id TooltipLib; Military Drop needs it)'),
    @('3811010882', 'Subscribe',   'Signal Smoke (mod id batman_SignalSmoke; Military Drop needs it)'),
    @('3817018338', 'Subscribe',   'Belt Walkie-Talkie (mod id batman_BeltRadio; Military Drop needs it)'),
    @('3811752923', 'Subscribe',   'Military Drop - Radio Supply Airdrops (mod id batman_MilitaryDrop; skip the separate Jammer mod)'),
    @('3814073243', 'Subscribe',   'Zombie Visibility Fix + Stair-O-Vision (mod id ZombieVisibilityFix)'),
    @('3833260073', 'Subscribe',   "Julles Tanker Trucks (mod id JullesLiquidTankers, 49 MB)"),
    @('3819163031', 'Subscribe',   'Second Back Slot (mod id PZAttachTwoWeaponsOnBack)'),
    @('3835057498', 'Subscribe',   "Johnson's Weapon Racks (mod id SuporteFuzis; choose Subscribe to Just This Item: its Viewpoint Support add-on pulls in Project Viewpoint and the ZombieBuddy Java loader)"),
    @('3807705597', 'Subscribe',   'Barricade The Door (mod id BarricadeTheDoor)'),
    # dead items, none enabled in the save; each is only listed while it is still installed
    @('3183820077', 'UNSUBSCRIBE', 'Guns of 93 (78 MB; replaced by Guns of Marz)'),
    @('3404184088', 'UNSUBSCRIBE', 'Ammo Loot Drop for Guns of 93 (0.3 MB; needs Guns of 93)'),
    @('3749727604', 'UNSUBSCRIBE', 'Knox Survivors (6.8 MB; replaced by NPC Crew)'),
    @('1299328280', 'UNSUBSCRIBE', 'More Traits Legacy (11.3 MB)'),
    @('2875848298', 'UNSUBSCRIBE', 'old Common Sense (3.0 MB; the pack uses Common Sense B42.20+)'),
    @('3300688173', 'UNSUBSCRIBE', 'Check Around (16.3 MB; deprecated, Zombie Visibility Fix replaces it)'),
    @('2705406713', 'UNSUBSCRIBE', 'Military Tool Kit (31.5 MB)'),
    @('3363546437', 'UNSUBSCRIBE', "Erika's Furniture Store (8.9 MB)"),
    @('3387539308', 'UNSUBSCRIBE', 'Auto Mechanics (0.8 MB)'),
    @('2366717227', 'UNSUBSCRIBE', 'Swap It (0.2 MB)'),
    @('3056481712', 'UNSUBSCRIBE', 'On the Door (5.4 MB)'),
    @('2883755057', 'UNSUBSCRIBE', '41.78+ Propane Torch Fix (0.0 MB)'),
    @('3394588830', 'UNSUBSCRIBE', 'old Simple Flashlight on Belt (0.2 MB)'),
    @('2920899878', 'UNSUBSCRIBE', 'Load All Magazines (0.2 MB)'),
    @('3119788162', 'UNSUBSCRIBE', 'Every Texture Optimized (269 MB)'),
    # pulled in by Weapon Racks' Subscribe to all on 1 Dec; never enable (Java agent + native dll)
    @('3842220650', 'UNSUBSCRIBE', "Johnson's Weapon Racks - Viewpoint Support (3.8 MB)"),
    @('3809306528', 'UNSUBSCRIBE', 'Project Viewpoint (37.5 MB; needs ZombieBuddy)'),
    @('3619862853', 'UNSUBSCRIBE', 'ZombieBuddy (14.5 MB; Java agent loader)')
)

# Skip what is already done: find the Workshop folder in the Steam libraries.
$workshopDirs = @()
$steamPath = (Get-ItemProperty 'HKCU:\Software\Valve\Steam' -ErrorAction SilentlyContinue).SteamPath
if ($steamPath) {
    $libs = @($steamPath)
    $vdf = Join-Path $steamPath 'steamapps\libraryfolders.vdf'
    if (Test-Path $vdf) {
        Select-String -Path $vdf -Pattern '"path"\s+"([^"]+)"' | ForEach-Object { $libs += ($_.Matches[0].Groups[1].Value -replace '\\\\', '\') }
    }
    foreach ($l in ($libs | Select-Object -Unique)) {
        $w = Join-Path $l 'steamapps\workshop\content\108600'
        if (Test-Path $w) { $workshopDirs += $w }
    }
}
function Installed($id) { foreach ($w in $workshopDirs) { if (Test-Path (Join-Path $w $id)) { return $true } }; return $false }
if ($workshopDirs.Count -gt 0) {
    $items = @($items | Where-Object { if ($_[1] -eq 'Subscribe') { -not (Installed $_[0]) } else { Installed $_[0] } })
    if ($items.Count -eq 0) { Write-Host 'Nothing left to click: every item is already as it should be.'; return }
}

$n = 0
foreach ($it in $items) {
    $n++
    $line = ('{0,2}/{1}  {2,-11} {3}  (item {4})' -f $n, $items.Count, $it[1], $it[2], $it[0])
    if ($List) { Write-Host $line; continue }
    Write-Host $line
    Start-Process ('steam://url/CommunityFilePage/' + $it[0])
    [void](Read-Host '      Click it in Steam, then press Enter for the next')
}
if (-not $List) { Write-Host 'Done. Wait for Steam to finish downloading, then run .\tools\ready-to-play.ps1' }
