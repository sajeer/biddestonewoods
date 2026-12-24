<#
.SYNOPSIS
  Registers Windows Task Scheduler tasks for Biddestone Woods portal recovery and daily voter audit.
.DESCRIPTION
  Must be run by the operator in an elevated (Administrator) PowerShell window under the
  Windows account that owns Docker Desktop. Registers:
    1. '\Biddestone\StartPortal' — triggered at logon with a 60-second delay.
    2. '\Biddestone\CheckDuplicateVoters' — daily at 08:00 to alert @leadership if >1 voter shares a Street Number.
.EXAMPLE
  powershell -ExecutionPolicy Bypass -File windows\install-startup-tasks.ps1
#>
[CmdletBinding()]
param(
    [string]$TaskFolder = '\Biddestone\',
    [string]$TaskName = 'StartPortal',
    [string]$VoterAuditTaskName = 'CheckDuplicateVoters',
    [string]$VoterAuditTime = '08:00',
    [switch]$NoLock
)

$ErrorActionPreference = 'Stop'

$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin) {
    throw "Please run this script from an Administrator PowerShell prompt."
}

$scriptPath = (Resolve-Path (Join-Path $PSScriptRoot 'start-portal.ps1')).Path
$argLine = "-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$scriptPath`""
if ($NoLock) { $argLine += ' -NoLock' }

$action = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument $argLine
$trigger = New-ScheduledTaskTrigger -AtLogOn -User $env:USERNAME
$trigger.Delay = 'PT60S'
$settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -StartWhenAvailable -ExecutionTimeLimit (New-TimeSpan -Minutes 15)
$principal = New-ScheduledTaskPrincipal -UserId $env:USERNAME -LogonType Interactive -RunLevel Limited

Register-ScheduledTask -TaskPath $TaskFolder -TaskName $TaskName -Action $action -Trigger $trigger -Settings $settings -Principal $principal -Force | Out-Null

$voterScriptPath = (Resolve-Path (Join-Path $PSScriptRoot 'check-duplicate-voters.ps1')).Path
$voterArgLine = "-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$voterScriptPath`""
$voterAction = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument $voterArgLine
$voterTrigger = New-ScheduledTaskTrigger -Daily -At $VoterAuditTime
$voterSettings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -StartWhenAvailable -ExecutionTimeLimit (New-TimeSpan -Minutes 10)

Register-ScheduledTask -TaskPath $TaskFolder -TaskName $VoterAuditTaskName -Action $voterAction -Trigger $voterTrigger -Settings $voterSettings -Principal $principal -Force | Out-Null

Write-Output "Registered scheduled task '${TaskFolder}${TaskName}' for user '$env:USERNAME' (60s logon delay)."
Write-Output "Registered scheduled task '${TaskFolder}${VoterAuditTaskName}' for user '$env:USERNAME' (daily at $VoterAuditTime)."
Write-Output "Logs will be written to: $env:ProgramData\Biddestone\"
