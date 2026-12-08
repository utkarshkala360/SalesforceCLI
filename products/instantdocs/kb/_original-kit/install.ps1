<#
.SYNOPSIS
  Installs the "instantdocs-onboarding" Claude Code skill and checks the tools it uses.

.DESCRIPTION
  Copies the instantdocs-onboarding folder next to this script into your personal Claude Code skills folder
  (default: %USERPROFILE%\.claude\skills\instantdocs-onboarding). An existing copy is renamed to
  "<folder>.bak-<timestamp>" first, so nothing is lost. Then it checks the prerequisites and prints what is missing.
  It installs nothing else.

.EXAMPLE
  powershell -ExecutionPolicy Bypass -File .\install.ps1
.EXAMPLE
  powershell -ExecutionPolicy Bypass -File .\install.ps1 -Target "D:\test\skills\instantdocs-onboarding"
#>
param(
    [string]$Target = (Join-Path $env:USERPROFILE '.claude\skills\instantdocs-onboarding'),
    [switch]$SkipChecks
)

$ErrorActionPreference = 'Stop'
$source = Join-Path $PSScriptRoot 'instantdocs-onboarding'
if (-not (Test-Path (Join-Path $source 'SKILL.md'))) {
    throw "SKILL.md not found in $source. Run this script from the unzipped kit folder."
}

# 1. Back up an existing install, then copy
if (Test-Path $Target) {
    $backup = $Target + '.bak-' + (Get-Date -Format 'yyyyMMdd-HHmmss')
    Rename-Item -Path $Target -NewName (Split-Path $backup -Leaf)
    Write-Output "Existing install moved to: $backup"
}
$parent = Split-Path $Target -Parent
if (-not (Test-Path $parent)) { New-Item -ItemType Directory -Path $parent -Force | Out-Null }
Copy-Item -Path $source -Destination $Target -Recurse
Get-ChildItem -Path $Target -Recurse -Directory -Filter '__pycache__' | Remove-Item -Recurse -Force -Confirm:$false
$files = (Get-ChildItem -Path $Target -Recurse -File | Measure-Object).Count
Write-Output "Installed skill: $Target ($files files)"

if ($SkipChecks) { return }

# 2. Prerequisite checks (report only)
Write-Output ''
Write-Output 'Prerequisites:'
function Test-Tool {
    # Runs $Probe and reports ok when it exits 0 with output (or, with -Pattern, when the output matches).
    # Output is collected in full: cutting a native command's pipeline short sets its exit code to -1.
    param([string]$Name, [scriptblock]$Probe, [string]$Hint, [string]$Pattern = '')
    $ErrorActionPreference = 'Continue'
    $out = @(); $code = 1
    try { $out = @(& $Probe 2>$null); $code = $LASTEXITCODE } catch { $code = 1 }
    $text = ($out | ForEach-Object { "$_" }) -join "`n"
    $detail = ''
    if ($out.Count -gt 0) { $detail = "$($out[0])".Trim() }
    if ($Pattern) { $ok = ($text -match $Pattern); if ($ok) { $detail = $Matches[0] } }
    else { $ok = (($code -eq 0) -and ($detail -ne '')) }
    if ($ok) { Write-Output ("  [ok]      {0,-30} {1}" -f $Name, $detail) }
    else     { Write-Output ("  [missing] {0,-30} {1}" -f $Name, $Hint) }
}

$sf = Join-Path $env:APPDATA 'npm\sf.cmd'
if (-not (Test-Path $sf)) { $cmd = Get-Command sf -ErrorAction SilentlyContinue; if ($cmd) { $sf = $cmd.Source } }
Test-Tool 'Salesforce CLI (sf)' { & $sf --version } 'Install: npm install -g @salesforce/cli'

$py = Get-Command py -ErrorAction SilentlyContinue
if (-not $py) { $py = Get-Command python -ErrorAction SilentlyContinue }
if ($py) {
    $pyExe = $py.Source
    Test-Tool 'Python' { & $pyExe --version } ''
    Test-Tool 'Python: lxml, pymupdf, pillow' { & $pyExe -c "import lxml, pymupdf, PIL; print('lxml, pymupdf, pillow')" } 'Install: py -m pip install lxml pymupdf pillow'
} else {
    Write-Output '  [missing] Python                         Install Python 3.12+ from python.org (with the py launcher)'
}
# pdftotext: on PATH, or the copy that ships with Git for Windows (mingw64\bin, on the Git Bash PATH only)
$pdftotext = $null
$onPath = Get-Command pdftotext -ErrorAction SilentlyContinue
if ($onPath) { $pdftotext = $onPath.Source }
else {
    $git = Get-Command git -ErrorAction SilentlyContinue
    if ($git) {
        $cand = Join-Path (Split-Path (Split-Path $git.Source -Parent) -Parent) 'mingw64\bin\pdftotext.exe'
        if (Test-Path $cand) { $pdftotext = $cand }
    }
}
if ($pdftotext) {
    Test-Tool 'pdftotext (Poppler/xpdf)' { & $pdftotext -v 2>&1 | ForEach-Object { "$_" } } 'Install Poppler for Windows and add its bin folder to PATH' 'pdftotext version [\d.]+'
    if (-not $onPath) { Write-Output "            found in Git's mingw64\bin: works in Git Bash; add that folder to PATH to use it from PowerShell" }
} else {
    Write-Output '  [missing] pdftotext (Poppler/xpdf)       Install Poppler for Windows and add its bin folder to PATH'
}
Test-Tool 'Git' { git --version } 'Install Git for Windows'
Test-Tool 'Claude Code' { claude --version } 'Install Claude Code (CLI, desktop app or IDE extension)'

Write-Output ''
Write-Output 'Next: start Claude Code and type'
Write-Output '  /instantdocs-onboarding client="<Client>" org=<SandboxAlias> files="<folder with the client files>"'
Write-Output 'Read README.md in the kit for the process and the rules.'
