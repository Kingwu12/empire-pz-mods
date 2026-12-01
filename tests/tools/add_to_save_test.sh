#!/usr/bin/env bash
# Tests tools/add-to-save.ps1 against a fake Zomboid folder (needs pwsh). Exits non-zero on failure.
#   bash tests/tools/add_to_save_test.sh
set -u
cd "$(dirname "$0")/../.."
command -v pwsh >/dev/null || { echo "skip add_to_save: no pwsh"; exit 0; }
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0
check() { if eval "$2"; then echo "  ok  $1"; else echo "  FAIL $1"; fail=1; fi; }

# repo copy with a small preset, so the test does not depend on the real pack list
mkdir -p "$T/repo/tools" "$T/repo/docs/presets"
cp tools/add-to-save.ps1 "$T/repo/tools/"
printf '\xEF\xBB\xBFVERSION = 1,\n\nmods\n{\n    mod = A,\n    mod = Solar,\n    mod = B,\n    mod = Missing,\n    mod = EmpireQoL,\n    mod = EmpireSortAll,\n}\n\nmaps\n{\n}\n' > "$T/repo/docs/presets/EmpirePlay.txt"

Z="$T/Zomboid"; W="$T/workshop"
for m in A B Solar EmpireQoL EmpireSortAll Extra; do mkdir -p "$W/1$m/mods/$m/42"; printf 'name=%s\nid=%s\n' "$m" "$m" > "$W/1$m/mods/$m/42/mod.info"; done
mkdir -p "$Z/Saves/Sandbox/Old" "$Z/Saves/Sandbox/Riverside"
printf 'VERSION = 1,\r\n\r\nmods\r\n{\r\n    mod = \\A,\r\n    mod = \\Extra,\r\n    mod = \\B,\r\n    mod = \\EmpireQoL,\r\n    mod = \\EmpireSortAll,\r\n}\r\n\r\nmaps\r\n{\r\n    map = Muldraugh, KY,\r\n}\r\n' > "$Z/Saves/Sandbox/Riverside/mods.txt"
printf 'VERSION = 1,\nmods\n{\n    mod = A,\n}\nmaps\n{\n}\n' > "$Z/Saves/Sandbox/Old/mods.txt"
touch -d '2026-01-01' "$Z/Saves/Sandbox/Old/mods.txt"
before=$(cat "$Z/Saves/Sandbox/Riverside/mods.txt")

out=$(pwsh -NoProfile -File "$T/repo/tools/add-to-save.ps1" -ZomboidDir "$Z" -WorkshopDir "$W" -DryRun 2>&1)
check "dry run picks the newest save" '[[ "$out" == *"save: Sandbox"*"Riverside"* ]]'
check "dry run names the mod to add" '[[ "$out" == *"adding 1: Solar"* ]]'
check "dry run names the uninstalled mod" '[[ "$out" == *"not installed yet"*"Missing"* ]]'
check "dry run writes nothing" '[ "$(cat "$Z/Saves/Sandbox/Riverside/mods.txt")" = "$before" ]'

out=$(pwsh -NoProfile -File "$T/repo/tools/add-to-save.ps1" -ZomboidDir "$Z" -WorkshopDir "$W" 2>&1)
f="$Z/Saves/Sandbox/Riverside/mods.txt"
order=$(grep -oE 'mod = \\?[A-Za-z]+' "$f" | sed 's/mod = \\\?//' | tr '\n' ' ')
check "Solar goes right after A, Extra and Empire order kept" '[ "$order" = "A Solar Extra B EmpireQoL EmpireSortAll " ]'
check "keeps the save's backslash style" 'grep -q "mod = \\\\Solar," "$f"'
check "maps block untouched" 'grep -q "map = Muldraugh, KY," "$f"'
check "missing mod not added" '! grep -q Missing "$f"'
check "backup holds the old list" '[ "$(cat "$Z"/Saves/Sandbox/Riverside/mods.txt.bak-*)" = "$before" ]'
check "old save untouched" '[ "$(grep -c "mod =" "$Z/Saves/Sandbox/Old/mods.txt")" = 1 ]'

out=$(pwsh -NoProfile -File "$T/repo/tools/add-to-save.ps1" -ZomboidDir "$Z" -WorkshopDir "$W" 2>&1)
check "second run adds nothing" '[[ "$out" == *"nothing to add"* ]]'

out=$(pwsh -NoProfile -File "$T/repo/tools/add-to-save.ps1" -ZomboidDir "$Z" -WorkshopDir "$W" -Save Old -DryRun 2>&1)
check "-Save picks a save by name" '[[ "$out" == *"Old"* && "$out" == *"adding 4"* ]]'

# -Remove: dry run writes nothing, a real run drops only the named ids, keeps order, backs up, adds nothing
before=$(cat "$f")
out=$(pwsh -NoProfile -File "$T/repo/tools/add-to-save.ps1" -ZomboidDir "$Z" -WorkshopDir "$W" -Remove 'Extra, Nope' -DryRun 2>&1)
check "-Remove dry run names what it would remove" '[[ "$out" == *"removing 1: Extra"* && "$out" == *"Nope"* ]]'
check "-Remove dry run writes nothing" '[ "$(cat "$f")" = "$before" ]'
nbak=$(ls "$Z"/Saves/Sandbox/Riverside/mods.txt.bak-* | wc -l)
sleep 1
out=$(pwsh -NoProfile -File "$T/repo/tools/add-to-save.ps1" -ZomboidDir "$Z" -WorkshopDir "$W" -Remove 'Extra' 2>&1)
order=$(grep -oE 'mod = \\?[A-Za-z]+' "$f" | sed 's/mod = \\\?//' | tr '\n' ' ')
check "-Remove drops only the named mod, order kept" '[ "$order" = "A Solar B EmpireQoL EmpireSortAll " ]'
check "-Remove makes a new backup of the old list" '[ "$(ls "$Z"/Saves/Sandbox/Riverside/mods.txt.bak-* | wc -l)" -eq $((nbak + 1)) ]'
check "-Remove keeps the backslash style and maps" 'grep -q "mod = \\\\Solar," "$f" && grep -q "map = Muldraugh, KY," "$f"'
out=$(pwsh -NoProfile -File "$T/repo/tools/add-to-save.ps1" -ZomboidDir "$Z" -WorkshopDir "$W" -Remove 'Extra' 2>&1)
check "-Remove of an id that is gone says nothing to remove" '[[ "$out" == *"nothing to remove"* ]]'

[ $fail -eq 0 ] && echo "ok   add_to_save" || echo "FAIL add_to_save"
exit $fail
