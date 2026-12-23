<#
.SYNOPSIS
  Registers the Windows Task Scheduler logon task for Biddestone Woods portal recovery (SPEC.md 5.1).
.DESCRIPTION
  Must be run by the operator in an elevated (Administrator) PowerShell window under the
  Windows account that owns Docker Desktop. Registers task '\Biddestone\StartPortal' triggered
  at logon with a 60-second delay.
.EXAMPLE
  powershell -ExecutionPolicy Bypass -File windows\install-startup-tasks.ps1
#>
[CmdletBinding()]
param(
    [string]$TaskFolder = '\Biddestone\',
    [string]$TaskName = 'StartPortal',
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

Write-Output "Registered scheduled task '${TaskFolder}${TaskName}' for user '$env:USERNAME' (60s logon delay)."
Write-Output "Log output will be written to: $env:ProgramData\Biddestone\startup.log"
