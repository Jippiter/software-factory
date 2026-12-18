# Software Factory - one-time machine setup (Windows)
# Installs/checks: Git, GitHub CLI, Node.js LTS, Python 3.12, Claude Code
# Then signs you in to GitHub and Claude.
#
# Run:  powershell -ExecutionPolicy Bypass -File .\setup.ps1
#   or: double-click setup.cmd

$ErrorActionPreference = 'Stop'

function Write-Step($msg) { Write-Host "`n==> $msg" -ForegroundColor Cyan }
function Write-Ok($msg)   { Write-Host "    [ok] $msg" -ForegroundColor Green }
function Write-Warn2($msg){ Write-Host "    [!] $msg" -ForegroundColor Yellow }

function Update-PathFromRegistry {
    $machine = [Environment]::GetEnvironmentVariable('Path', 'Machine')
    $user    = [Environment]::GetEnvironmentVariable('Path', 'User')
    $env:Path = "$machine;$user;$env:USERPROFILE\.local\bin"
}

function Test-Cmd($name) { [bool](Get-Command $name -ErrorAction SilentlyContinue) }

function Install-WithWinget($cmd, $id, $label) {
    if (Test-Cmd $cmd) { Write-Ok "$label already installed"; return }
    if (-not (Test-Cmd 'winget')) {
        throw "winget is not available. Install 'App Installer' from the Microsoft Store, then run this again."
    }
    Write-Host "    installing $label ..."
    winget install --id $id -e --source winget --accept-package-agreements --accept-source-agreements --silent
    Update-PathFromRegistry
    if (Test-Cmd $cmd) { Write-Ok "$label installed" }
    else { Write-Warn2 "$label installed but '$cmd' not on PATH yet - close and reopen PowerShell, then run setup again." }
}

Write-Step 'Checking tools'
Install-WithWinget 'git'    'Git.Git'              'Git for Windows'
Install-WithWinget 'gh'     'GitHub.cli'           'GitHub CLI'
Install-WithWinget 'node'   'OpenJS.NodeJS.LTS'    'Node.js LTS'
Install-WithWinget 'python' 'Python.Python.3.12'   'Python 3.12'

Write-Step 'Claude Code'
Update-PathFromRegistry
if (Test-Cmd 'claude') {
    Write-Ok "Claude Code already installed ($(claude --version))"
} else {
    Write-Host '    installing Claude Code (official installer) ...'
    Invoke-RestMethod https://claude.ai/install.ps1 | Invoke-Expression
    Update-PathFromRegistry
    if (Test-Cmd 'claude') { Write-Ok 'Claude Code installed' }
    else { Write-Warn2 "Claude Code installed but not on PATH yet - reopen PowerShell. (Expected in $env:USERPROFILE\.local\bin)" }
}

Write-Step 'Git identity'
$gitName  = git config --global user.name
$gitEmail = git config --global user.email
if (-not $gitName)  { $gitName  = Read-Host '    Your name for git commits';  git config --global user.name  "$gitName" }
if (-not $gitEmail) { $gitEmail = Read-Host '    Your email for git commits'; git config --global user.email "$gitEmail" }
git config --global init.defaultBranch main
Write-Ok "git user: $gitName <$gitEmail>"

Write-Step 'GitHub sign-in'
cmd /c "gh auth status >nul 2>&1"
if ($LASTEXITCODE -eq 0) { Write-Ok 'already signed in to GitHub' }
else {
    Write-Host '    A browser will open to sign in to GitHub.'
    gh auth login --web --git-protocol https --scopes 'repo,workflow'
}

Write-Step 'Claude sign-in'
Write-Host '    If you have not used Claude Code on this PC yet, start it once with:  claude'
Write-Host '    and pick "Claude account" to log in with your subscription.'

Write-Host "`nSetup done. Next:" -ForegroundColor Green
Write-Host '    .\new-project.ps1 -Name my-app -Type web      (web | script | mobile | blank)'
