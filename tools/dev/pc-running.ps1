$p = Get-Process | Where-Object { $_.ProcessName -like 'ProjectZomboid*' -or $_.ProcessName -like 'zomboid*' -or $_.ProcessName -eq 'java' }
if ($p) { $p | Select-Object ProcessName, Id, StartTime | Format-Table -AutoSize | Out-String } else { 'NO ZOMBOID PROCESS' }
