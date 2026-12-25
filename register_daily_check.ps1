# Registers (or removes) a Windows scheduled task that re-reads the DoED licence pages every day
# and records new / removed / changed licences (data/changes.json, data/update_log.txt).
# Usage:
#   powershell -ExecutionPolicy Bypass -File register_daily_check.ps1            # daily at 07:30
#   powershell -ExecutionPolicy Bypass -File register_daily_check.ps1 -At 18:00
#   powershell -ExecutionPolicy Bypass -File register_daily_check.ps1 -Remove
# Re-run it after moving this folder: the task points at this script's location.
param([string]$At = '07:30', [switch]$Remove)
$ErrorActionPreference = 'Stop'
$name = 'Nepal hydro licence map - daily DoED check'
if ($Remove) { Unregister-ScheduledTask -TaskName $name -Confirm:$false; Write-Host "Removed '$name'"; return }

$scrape = Join-Path $PSScriptRoot 'scrape_doed.ps1'
$out = Join-Path $PSScriptRoot 'data\last_run.txt'
$cmd = "& '$scrape' *> '$out'"
$action = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -Command `"$cmd`"" -WorkingDirectory $PSScriptRoot
$trigger = New-ScheduledTaskTrigger -Daily -At $At
# StartWhenAvailable: if the PC was off or asleep at that time, run as soon as it is back
$settings = New-ScheduledTaskSettingsSet -StartWhenAvailable -RunOnlyIfNetworkAvailable -ExecutionTimeLimit (New-TimeSpan -Hours 1) -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries
Register-ScheduledTask -TaskName $name -Action $action -Trigger $trigger -Settings $settings -Description 'Re-reads doed.gov.np hydropower licence tables and logs new licences for the licence map.' -Force | Out-Null
$t = Get-ScheduledTask -TaskName $name
Write-Host "Registered '$name': daily at $At (state: $($t.State)). Script: $scrape"
