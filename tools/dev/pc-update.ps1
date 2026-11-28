$d = 'C:\Users\user\Zomboid\mods'
'--- status before'
git -C $d status --short
'--- fetch'
git -C $d fetch origin 2>&1
'--- merge'
git -C $d merge --ff-only origin/master 2>&1
'--- head'
git -C $d log -1 --oneline
'--- files'
'--- status after'
git -C $d status --short
