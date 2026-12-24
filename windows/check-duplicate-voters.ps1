<#
.SYNOPSIS
  Runs the Biddestone Woods duplicate @household_voters audit inside WSL 2 Discourse.
.DESCRIPTION
  Invoked daily by Windows Task Scheduler (\Biddestone\CheckDuplicateVoters) or manually.
  If more than one active @household_voters account shares a Street Number, Discourse sends
  a deduplicated Private Message to @leadership (and auto-closes it once resolved).
.EXAMPLE
  powershell -ExecutionPolicy Bypass -File windows\check-duplicate-voters.ps1
#>
[CmdletBinding()]
param(
    [string]$WslDistro = 'Ubuntu',
    [string]$LogDir = (Join-Path $env:ProgramData 'Biddestone')
)

$ErrorActionPreference = 'Stop'

if (-not (Test-Path $LogDir)) {
    New-Item -ItemType Directory -Path $LogDir -Force | Out-Null
}
$logFile = Join-Path $LogDir 'voter-audit.log'

function Write-Log([string]$Message) {
    $line = "[{0}] {1}" -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $Message
    Add-Content -Path $logFile -Value $line -Encoding UTF8
    Write-Output $line
}

try {
    $running = (docker inspect -f '{{.State.Running}}' app 2>$null)
    if ($LASTEXITCODE -ne 0 -or $running -ne 'true') {
        Write-Log "Discourse container 'app' is not running — skipped duplicate voter audit."
        exit 0
    }

    Write-Log "Starting duplicate @household_voters audit..."
    $output = wsl -d $WslDistro -- bash -c "docker exec -i app rails runner - < ~/biddestone-woods/portal/scripts/check-duplicate-voters.rb" 2>&1
    $exitCode = $LASTEXITCODE
    foreach ($line in $output) {
        Write-Log ($line.ToString())
    }
    if ($exitCode -ne 0) {
        Write-Log "Duplicate voter audit exited with code $exitCode."
        exit $exitCode
    }
} catch {
    Write-Log "ERROR: $($_.Exception.Message)"
    exit 1
}
