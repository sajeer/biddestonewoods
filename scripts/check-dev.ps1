<#
.SYNOPSIS
  Phase 0 read-only development machine checks (SPEC.md Section 10).
.DESCRIPTION
  Checks the working copy location, Git for Windows, Hugo extended,
  git core.autocrlf, and GitHub access. Makes no changes.
  Does not check WSL or Docker (SPEC.md rule 1a).
#>
$ErrorActionPreference = 'Continue'
$results = New-Object System.Collections.Generic.List[object]

function Add-Result($Check, $Status, $Detail) {
    $results.Add([pscustomobject]@{ Check = $Check; Status = $Status; Detail = $Detail })
}

# 1. Working copy location
$expected = 'C:\Projects\Biddestone'
$root = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path.TrimEnd('\')
if ($root -ieq $expected) {
    Add-Result 'Working copy' 'PASS' $root
} else {
    Add-Result 'Working copy' 'FAIL' "Found $root, expected $expected"
}

# 2. Git for Windows
$git = Get-Command git -ErrorAction SilentlyContinue
if ($git) {
    Add-Result 'Git' 'PASS' ((git --version) -join ' ')
} else {
    Add-Result 'Git' 'FAIL' 'git not found on PATH'
}

# 3. Hugo extended
$hugo = Get-Command hugo -ErrorAction SilentlyContinue
if ($hugo) {
    $hv = (hugo version) -join ' '
    # Older releases print "+extended". Recent releases (for example v0.171) bundle libwebp in
    # every build and no longer print the marker, so also accept libwebp in "hugo env".
    $henv = (hugo env) -join ' '
    if ($hv -match '\+extended' -or $henv -match 'libwebp') {
        Add-Result 'Hugo (WebP capable)' 'PASS' $hv
    } else {
        Add-Result 'Hugo (WebP capable)' 'FAIL' "Hugo found but WebP encoding support not detected: $hv"
    }
} else {
    Add-Result 'Hugo extended' 'FAIL' 'hugo not found on PATH'
}

# 4. git core.autocrlf (effective value for this folder)
if ($git) {
    $isRepo = $false
    Push-Location $root
    try {
        git rev-parse --is-inside-work-tree 2>$null | Out-Null
        $isRepo = ($LASTEXITCODE -eq 0)
        $autocrlf = (git config --get core.autocrlf 2>$null)
    } finally { Pop-Location }
    if (-not $autocrlf) { $autocrlf = '(unset, Git default false)' }
    $scope = 'global/system'
    if ($isRepo) { $scope = 'repository' }
    if ($autocrlf -in @('false', 'input', '(unset, Git default false)')) {
        Add-Result 'core.autocrlf' 'PASS' "$autocrlf ($scope)"
    } else {
        Add-Result 'core.autocrlf' 'FAIL' "$autocrlf ($scope); must be false or input"
    }
    if (-not $isRepo) {
        Add-Result 'Git repository' 'INFO' 'Folder is not a git repository yet (created in Phase 1)'
    }
}

# 5. GitHub access (anonymous read of a public repository; no credentials sent)
if ($git) {
    $null = git ls-remote --heads https://github.com/discourse/discourse_docker 2>$null
    if ($LASTEXITCODE -eq 0) {
        Add-Result 'GitHub HTTPS' 'PASS' 'github.com reachable over HTTPS'
    } else {
        Add-Result 'GitHub HTTPS' 'FAIL' 'Cannot reach github.com over HTTPS'
    }
}
$gh = Get-Command gh -ErrorAction SilentlyContinue
if ($gh) {
    gh auth status 2>$null | Out-Null
    if ($LASTEXITCODE -eq 0) {
        Add-Result 'GitHub CLI auth' 'PASS' 'gh is signed in'
    } else {
        Add-Result 'GitHub CLI auth' 'WARN' 'gh installed but not signed in'
    }
} else {
    Add-Result 'GitHub CLI auth' 'INFO' 'gh not installed (optional; Git credential manager can be used instead)'
}

$results | Format-Table -AutoSize -Wrap
$failed = @($results | Where-Object Status -eq 'FAIL').Count
Write-Output "Failures: $failed"
exit $failed
