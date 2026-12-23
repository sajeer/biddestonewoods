<#
.SYNOPSIS
  Logon verification script for unattended Windows reboot recovery (SPEC.md Section 5.1).
.DESCRIPTION
  Waits up to 10 minutes for Docker Desktop to become ready after Windows sign-in,
  confirms biddestone_tunnel and app are running (starting ONLY those two if stopped,
  never touching unrelated homelab containers), writes a rolling 30-entry log to
  %ProgramData%\Biddestone\startup.log, and locks the workstation unless -NoLock is set.
.EXAMPLE
  powershell -ExecutionPolicy Bypass -File windows\start-portal.ps1 -NoLock
#>
[CmdletBinding()]
param(
    [int]$MaxWaitSeconds = 600,
    [switch]$NoLock
)

$ErrorActionPreference = 'Continue'
$logDir = Join-Path $env:ProgramData 'Biddestone'
$logFile = Join-Path $logDir 'startup.log'
New-Item -ItemType Directory -Force -Path $logDir | Out-Null

function Write-Log($Message) {
    $line = "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') | $Message"
    Add-Content -Path $logFile -Value $line -Encoding UTF8
    # Keep only the last 30 log entries
    $lines = @(Get-Content -Path $logFile -ErrorAction SilentlyContinue)
    if ($lines.Count -gt 30) {
        $lines | Select-Object -Last 30 | Set-Content -Path $logFile -Encoding UTF8
    }
}

$deadline = (Get-Date).AddSeconds($MaxWaitSeconds)
$dockerReady = $false
while ((Get-Date) -lt $deadline) {
    $null = docker info 2>$null
    if ($LASTEXITCODE -eq 0) {
        $dockerReady = $true
        break
    }
    Start-Sleep -Seconds 10
}

if (-not $dockerReady) {
    Write-Log "ERROR: Docker Desktop did not become ready within ${MaxWaitSeconds}s."
    if (-not $NoLock) { Start-Process rundll32.exe -ArgumentList 'user32.dll,LockWorkStation' }
    exit 1
}

$statuses = @()
foreach ($cname in @('biddestone_tunnel', 'app')) {
    $state = (docker inspect $cname --format '{{.State.Status}}' 2>$null)
    if ($LASTEXITCODE -ne 0 -or -not $state) {
        $statuses += "${cname}=missing"
        continue
    }
    if ($state -ne 'running') {
        $null = docker start $cname 2>$null
        Start-Sleep -Seconds 3
        $state = (docker inspect $cname --format '{{.State.Status}}' 2>$null)
        $statuses += "${cname}=started(${state})"
    } else {
        $statuses += "${cname}=running"
    }
}

$runningTotal = @(docker ps -q 2>$null).Count
Write-Log "OK: Docker ready ($runningTotal running containers) | $($statuses -join ', ')"

if (-not $NoLock) {
    Start-Process rundll32.exe -ArgumentList 'user32.dll,LockWorkStation'
}
exit 0
