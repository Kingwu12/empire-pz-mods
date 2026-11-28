# Dev helpers

Run from the repo root on the box.

- **Syntax check** (Lua 5.1 parser, catches what Kahlua would reject at load):
  `(cd tools/dev && npm i --no-save luaparse)` once, then `node tools/dev/check-lua.cjs EmpireQoL EmpireSortAll ...`
- **Mock tests**: `bash tests/chores/run_all.sh` (fengari; see `tests/chores/README.md`).
- **Vanilla symbol check**: `python3 -I tools/dev/verify_symbols.py ~/work/pz-reference/vanilla-42.22.2/lua ISContextMenu.addSubMenu ...`
  The vanilla 42.22.2 Lua copy lives in `~/work/pz-reference/` on the box. It is the game's own code: read it, never commit it.
- **PC (King's gaming machine)**: copy a script over and run it.
  ```
  scp tools/dev/pc-running.ps1 pc:"C:/Users/user/pc-running.ps1"
  ssh pc 'powershell -NoProfile -ExecutionPolicy Bypass -File C:\Users\user\pc-running.ps1'
  ```
  `pc-running.ps1` prints `NO ZOMBOID PROCESS` when the game is closed. Only then run `pc-update.ps1`,
  which fast-forwards the PC's mods clone (`C:\Users\user\Zomboid\mods`) to origin/master.
  Never update the PC while the game runs. The game log is `C:/Users/user/Zomboid/console.txt`.
