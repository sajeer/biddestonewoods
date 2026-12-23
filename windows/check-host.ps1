<#
.SYNOPSIS
  Read-only Windows deployment host baseline & readiness check (SPEC.md Phase 4a).
.DESCRIPTION
  Checks WSL2 distros, Docker Desktop status, WSL2 RAM/swap/disk, Windows vs WSL clock
  sync, container restart policies, and Biddestone Woods portal zero-port isolation.
  Makes zero changes and never restarts WSL or Docker Desktop.
.EXAMPLE
  powershell -ExecutionPolicy Bypass -File windows\check-host.ps1
#>
[CmdletBinding()]
param(
    [string]$WslDistro = 'Ubuntu'
)

$ErrorActionPreference = 'Continue'
$results = New-Object System.Collections.Generic.List[object]

function Add-Check($Name, $Status, $Detail) {
    $results.Add([pscustomobject]@{ Check = $Name; Status = $Status; Detail = $Detail })
}

# 1. Windows account & free disk on C:
Add-Check 'Windows Account' 'INFO' (whoami)
$driveC = Get-PSDrive C -ErrorAction SilentlyContinue
if ($driveC) {
    $freeGB = [math]::Round($driveC.Free / 1GB, 1)
    $st = if ($freeGB -ge 40) { 'PASS' } else { 'WARN' }
    Add-Check 'C: Free Disk' $st "$freeGB GB free (40 GB+ recommended)"
}

# 2. BitLocker status (may require elevated shell)
try {
    $bl = Get-BitLockerVolume -MountPoint 'C:' -ErrorAction Stop
    Add-Check 'BitLocker (C:)' 'INFO' "ProtectionStatus=$($bl.ProtectionStatus), VolumeStatus=$($bl.VolumeStatus)"
} catch {
    Add-Check 'BitLocker (C:)' 'INFO' 'Run as Administrator to inspect BitLocker status'
}

# 3. WSL2 distro & clock drift
# wsl.exe outputs UTF-16LE (embedded null bytes under Windows PowerShell 5.1); strip them before matching.
$wslList = ((wsl -l -v 2>&1) -join "`n") -replace "`0", ""
if ($wslList -match "(?m)\b$([regex]::Escape($WslDistro))\s+\w+\s+2\b") {
    Add-Check "WSL2 ($WslDistro)" 'PASS' 'Running on WSL version 2'
} else {
    Add-Check "WSL2 ($WslDistro)" 'WARN' "Check 'wsl -l -v' output for $WslDistro version 2"
}

$winUtc = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
$wslEpochRaw = (wsl -d $WslDistro -- date -u +%s 2>$null)
if ($wslEpochRaw -match '^\d+$') {
    $drift = [math]::Abs($winUtc - [int64]$wslEpochRaw)
    $st = if ($drift -le 30) { 'PASS' } else { 'WARN' }
    Add-Check 'Windows/WSL Clock Drift' $st "${drift}s difference (must be <= 30s)"
} else {
    Add-Check 'Windows/WSL Clock Drift' 'WARN' "Could not query UTC clock inside $WslDistro"
}

# 4. WSL2 RAM, Swap & /var/discourse disk
$wslStats = ("free -h | awk '/Mem:|Swap:/ {printf `"%s total=%s avail/free=%s; `", `$1, `$2, `$NF}'; df -h / | awk 'NR==2 {printf `"root_avail=%s`", `$4}'" | wsl -d $WslDistro -- bash -s 2>$null)
if ($wslStats) {
    Add-Check 'WSL2 Resources' 'INFO' ($wslStats -join ' ')
}

# 5. Docker Desktop & containers baseline
$dver = (docker version --format 'Client={{.Client.Version}} Server={{.Server.Version}}' 2>$null)
if ($LASTEXITCODE -eq 0 -and $dver) {
    Add-Check 'Docker Desktop' 'PASS' $dver
    $allIds = @(docker ps -aq 2>$null)
    $noRestart = @()
    foreach ($id in $allIds) {
        $info = (docker inspect $id --format '{{.Name}}|{{.HostConfig.RestartPolicy.Name}}|{{.State.Status}}' 2>$null)
        if ($info) {
            $parts = $info -split '\|'
            if ($parts[1] -eq 'no' -or $parts[1] -eq '') { $noRestart += "$($parts[0]) ($($parts[2]))" }
        }
    }
    Add-Check 'Total Containers' 'INFO' "$($allIds.Count) container(s) present"
    if ($noRestart.Count -eq 0) {
        Add-Check 'Restart Policies' 'PASS' 'All containers have an automatic restart policy'
    } else {
        Add-Check 'Restart Policies' 'WARN' ("Containers with restart=no: " + ($noRestart -join ', '))
    }

    foreach ($cname in @('biddestone_tunnel', 'app')) {
        $cinfo = (docker inspect $cname --format '{{.State.Status}}|{{.HostConfig.PortBindings}}|{{range $k,$v := .NetworkSettings.Networks}}{{$k}} {{end}}' 2>$null)
        if ($LASTEXITCODE -eq 0 -and $cinfo) {
            $p = $cinfo -split '\|'
            $ok = ($p[0] -eq 'running' -and $p[1] -eq 'map[]' -and $p[2] -match 'biddestone_net')
            Add-Check "Portal Container ($cname)" ($(if ($ok) { 'PASS' } else { 'FAIL' })) "status=$($p[0]) ports=$($p[1]) nets=$($p[2].Trim())"
        } else {
            Add-Check "Portal Container ($cname)" 'INFO' 'Not created yet'
        }
    }
} else {
    Add-Check 'Docker Desktop' 'FAIL' 'docker daemon unreachable'
}

$results | Format-Table -AutoSize -Wrap
$fails = @($results | Where-Object Status -eq 'FAIL').Count
Write-Output "Failures: $fails"
exit $fails
