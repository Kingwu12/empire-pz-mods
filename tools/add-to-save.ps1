# Adds the mods of a preset that an EXISTING save does not have yet to that save's mod list
# (Zomboid\Saves\<mode>\<save>\mods.txt), so new mods show up in a playthrough already under way.
# It only adds: mods the save already has stay where they are. New ones go in preset order, right
# after the nearest mod before them in the preset (so Empire mods keep loading last).
# A mod that is not installed yet (not subscribed, or Steam has not finished the download) is skipped
# and named, because a save that lists a missing mod will not load cleanly.
# mods.txt is backed up next to itself first (mods.txt.bak-<date>).
#
# PowerShell on the PC, with the game CLOSED:
#   .\tools\add-to-save.ps1            # newest save, preset EmpirePlay
#   .\tools\add-to-save.ps1 -DryRun    # only show what would be added
#   .\tools\add-to-save.ps1 -Save 'Riverside'   # a save by folder name
#   .\tools\add-to-save.ps1 -Remove 'GenRange,ProximityInventory'   # take those mod ids OUT of the save's list
#       (same backup first; with -Remove nothing is added; works with -DryRun and -Save too)
param(
    [string]$Preset = 'EmpirePlay',
    [string]$Save = '',
    [switch]$DryRun,
    [string]$Remove = '',
    [string]$ZomboidDir = (Join-Path $env:USERPROFILE 'Zomboid'),
    [string]$WorkshopDir = ''
)
$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot

if (Get-Process | Where-Object { $_.ProcessName -like 'ProjectZomboid*' }) {
    throw 'Project Zomboid is running. Close it, then run this again.'
}

# ---- preset -------------------------------------------------------------------------------------
$presetFile = Join-Path (Join-Path (Join-Path $repo 'docs') 'presets') ($Preset + '.txt')
if (-not (Test-Path -LiteralPath $presetFile)) { throw "preset not found: $presetFile" }
$want = @([System.IO.File]::ReadAllLines($presetFile) | ForEach-Object {
    if ($_ -match '^\s*mod\s*=\s*\\?(.+?),?\s*$') { $Matches[1].Trim() } })

# ---- save ---------------------------------------------------------------------------------------
$savesDir = Join-Path $ZomboidDir 'Saves'
$saves = @(Get-ChildItem -LiteralPath $savesDir -Directory -ErrorAction SilentlyContinue |
    ForEach-Object { Get-ChildItem -LiteralPath $_.FullName -Directory -ErrorAction SilentlyContinue } |
    Where-Object { Test-Path -LiteralPath (Join-Path $_.FullName 'mods.txt') })
if ($Save) { $saves = @($saves | Where-Object { $_.Name -eq $Save }) }
if ($saves.Count -eq 0) { throw "no save with a mods.txt found under $savesDir" + $(if ($Save) { " named '$Save'" } else { '' }) }
# newest = the save whose files were written most recently
$pick = $saves | Sort-Object { (Get-ChildItem -LiteralPath $_.FullName -File | Sort-Object LastWriteTime -Descending | Select-Object -First 1).LastWriteTime } -Descending | Select-Object -First 1
$modsTxt = Join-Path $pick.FullName 'mods.txt'
"save: $($pick.Parent.Name)\$($pick.Name)"
if ($saves.Count -gt 1 -and -not $Save) { "  (newest of $($saves.Count) saves; pass -Save <name> for another)" }

# ---- installed mod ids --------------------------------------------------------------------------
if (-not $WorkshopDir) {
    $roots = @()
    $steam = (Get-ItemProperty 'HKCU:\Software\Valve\Steam' -ErrorAction SilentlyContinue).SteamPath
    if ($steam) {
        $roots += $steam
        $vdf = Join-Path $steam 'steamapps\libraryfolders.vdf'
        if (Test-Path $vdf) { Select-String -Path $vdf -Pattern '"path"\s+"([^"]+)"' | ForEach-Object { $roots += ($_.Matches[0].Groups[1].Value -replace '\\\\', '\') } }
    }
    foreach ($r in ($roots | Select-Object -Unique)) {
        $w = Join-Path $r 'steamapps\workshop\content\108600'
        if (Test-Path -LiteralPath $w) { $WorkshopDir = $w; break }
    }
}
$installed = @{}
foreach ($root in @($WorkshopDir, (Join-Path $ZomboidDir 'Workshop'), (Join-Path $ZomboidDir 'mods'))) {
    if (-not $root -or -not (Test-Path -LiteralPath $root)) { continue }
    foreach ($f in (Get-ChildItem -LiteralPath $root -Recurse -Filter mod.info -File -ErrorAction SilentlyContinue)) {
        foreach ($line in [System.IO.File]::ReadAllLines($f.FullName)) {
            if ($line -match '^\s*id\s*=\s*(.+?)\s*$') { $installed[($Matches[1] -replace '^\d+/', '')] = $true }
        }
    }
}
if ($installed.Count -eq 0 -and -not $Remove) { throw 'found no installed mods (Steam Workshop folder not found?)' }

# ---- merge --------------------------------------------------------------------------------------
$raw = [System.IO.File]::ReadAllBytes($modsTxt)
$bom = ($raw.Length -ge 3 -and $raw[0] -eq 0xEF -and $raw[1] -eq 0xBB -and $raw[2] -eq 0xBF)
$lines = @([System.IO.File]::ReadAllLines($modsTxt))
$start = -1; $end = -1
for ($i = 0; $i -lt $lines.Count; $i++) {
    if ($start -lt 0 -and $lines[$i] -match '^\s*mods\s*$') { $start = $i }
    elseif ($start -ge 0 -and $lines[$i] -match '^\s*}\s*$') { $end = $i; break }
}
if ($start -lt 0 -or $end -lt 0) { throw "could not find the mods { } block in $modsTxt" }
$have = New-Object System.Collections.Generic.List[string]
$slash = ''
for ($i = $start + 1; $i -lt $end; $i++) {
    if ($lines[$i] -match '^\s*mod\s*=\s*(\\?)(.+?),?\s*$') { if ($Matches[1]) { $slash = '\' }; $have.Add($Matches[2].Trim()) }
}
if ($Remove) {
    $drop = @($Remove -split '[,;]+' | ForEach-Object { $_.Trim() } | Where-Object { $_ })
    $keep = New-Object System.Collections.Generic.List[string]
    $gone = @(); $kept = @()
    foreach ($m in $have) {
        if ($drop -contains $m) { $gone += $m } else { $keep.Add($m) }
    }
    $notFound = @($drop | Where-Object { $have -notcontains $_ })
    if ($notFound.Count) { "not in this save's list, nothing to remove: $($notFound -join ', ')" }
    if ($gone.Count -eq 0) { 'nothing to remove'; return }
    "removing $($gone.Count): $($gone -join ', ')"
    if ($DryRun) { '(dry run: nothing written)'; return }
    $have = $keep
} else {
    $added = @(); $skipped = @()
    for ($k = 0; $k -lt $want.Count; $k++) {
        $m = $want[$k]
        if ($have.Contains($m)) { continue }
        if (-not $installed.ContainsKey($m)) { $skipped += $m; continue }
        $at = 0
        for ($j = $k - 1; $j -ge 0; $j--) { $p = $have.IndexOf($want[$j]); if ($p -ge 0) { $at = $p + 1; break } }
        $have.Insert($at, $m); $added += $m
    }
    if ($skipped.Count) { "not installed yet, so not added (subscribe, let Steam finish, run again): $($skipped -join ', ')" }
    if ($added.Count -eq 0) { 'nothing to add: the save already has every installed mod of the preset'; return }
    "adding $($added.Count): $($added -join ', ')"
    if ($DryRun) { '(dry run: nothing written)'; return }

}

$out = New-Object System.Collections.Generic.List[string]
for ($i = 0; $i -le $start; $i++) { $out.Add($lines[$i]) }
$out.Add('{')
foreach ($m in $have) { $out.Add("    mod = $slash$m,") }
for ($i = $end; $i -lt $lines.Count; $i++) { $out.Add($lines[$i]) }
$backup = $modsTxt + '.bak-' + (Get-Date -Format 'yyyyMMdd-HHmmss')
Copy-Item -LiteralPath $modsTxt -Destination $backup
[System.IO.File]::WriteAllText($modsTxt, (($out -join "`r`n") + "`r`n"), (New-Object System.Text.UTF8Encoding($bom)))
"written; backup: $backup"
