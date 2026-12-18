# Software Factory - create a new project wired into the agent pipeline.
#
# Examples:
#   .\new-project.ps1 -Name todo-web   -Type web
#   .\new-project.ps1 -Name sync-tool  -Type script
#   .\new-project.ps1 -Name habit-app  -Type mobile
#   .\new-project.ps1 -Name idea-x     -Type blank          (let the planner pick a stack)
#   .\new-project.ps1 -Name todo-web   -Type web -NoGitHub  (local only)
#   .\new-project.ps1 -Path ..\my-app -Type nextjs -AddKitOnly   (add the factory to an existing repo)

[CmdletBinding()]
param(
    [string]$Name,
    [ValidateSet('web', 'nextjs', 'script', 'mobile', 'blank')]
    [string]$Type = 'blank',
    [string]$Path,
    [switch]$NoGitHub,
    [switch]$Public,
    [switch]$AddKitOnly
)

$ErrorActionPreference = 'Stop'
$FactoryRoot = $PSScriptRoot
$KitDir      = Join-Path $FactoryRoot 'kit'

function Write-Step($msg) { Write-Host "`n==> $msg" -ForegroundColor Cyan }
function Write-Ok($msg)   { Write-Host "    [ok] $msg" -ForegroundColor Green }
function Write-Warn2($msg){ Write-Host "    [!] $msg" -ForegroundColor Yellow }

# UTF-8 without BOM (Windows PowerShell 5.1 adds a BOM otherwise, which breaks pyproject.toml)
function Write-Utf8($file, $text) {
    $dir = Split-Path $file -Parent
    if ($dir -and -not (Test-Path $dir)) { New-Item -ItemType Directory -Force -Path $dir | Out-Null }
    [IO.File]::WriteAllText($file, $text, (New-Object Text.UTF8Encoding $false))
}
function Add-Utf8($file, $text) {
    [IO.File]::AppendAllText($file, $text, (New-Object Text.UTF8Encoding $false))
}
function Invoke-Native {
    param([string]$What, [scriptblock]$Block)
    & $Block
    if ($LASTEXITCODE -ne 0) { throw "$What failed (exit code $LASTEXITCODE)" }
}

# ---------- resolve target ----------
if ($AddKitOnly) {
    if (-not $Path) { throw 'With -AddKitOnly, give -Path to the existing project folder.' }
    $ProjectDir = (Resolve-Path $Path).Path
    $Name = Split-Path $ProjectDir -Leaf
} else {
    if (-not $Name) { $Name = Read-Host 'Project name (letters, digits, dashes)' }
    if ($Name -notmatch '^[A-Za-z0-9][A-Za-z0-9._-]*$') { throw "Invalid project name '$Name'." }
    $Parent = if ($Path) { $Path } else { Split-Path $FactoryRoot -Parent }   # default: next to the factory, e.g. Documents\Code
    $ProjectDir = Join-Path (Resolve-Path $Parent).Path $Name
    if (Test-Path $ProjectDir) { throw "Folder already exists: $ProjectDir  (use -AddKitOnly -Path to add the factory to it)" }
}

# ---------- scaffold ----------
if (-not $AddKitOnly) {
    $ParentDir = Split-Path $ProjectDir -Parent
    Push-Location $ParentDir
    try {
        switch ($Type) {
            'web' {
                Write-Step "Scaffolding web app (Vite + React + TypeScript)"
                Invoke-Native 'create-vite' { npx --yes create-vite@latest $Name --template react-ts --no-interactive }
                Set-Location $ProjectDir
                Invoke-Native 'npm install' { npm install }
                Invoke-Native 'test deps'   { npm install -D vitest jsdom @testing-library/react @testing-library/jest-dom }
                Invoke-Native 'npm pkg'     { npm pkg set "scripts.test=vitest" }
                Write-Utf8 (Join-Path $ProjectDir 'vitest.config.ts') @"
import { defineConfig } from 'vitest/config'
import react from '@vitejs/plugin-react'

export default defineConfig({
  plugins: [react()],
  test: {
    environment: 'jsdom',
    globals: true,
    setupFiles: ['./src/setupTests.ts'],
  },
})
"@
                Write-Utf8 (Join-Path $ProjectDir 'src/setupTests.ts') "import '@testing-library/jest-dom/vitest'`n"
                Write-Utf8 (Join-Path $ProjectDir 'src/App.test.tsx') @"
import { render } from '@testing-library/react'
import App from './App'

describe('App', () => {
  it('renders without crashing', () => {
    const { container } = render(<App />)
    expect(container.firstChild).toBeInTheDocument()
  })
})
"@
            }
            'mobile' {
                Write-Step "Scaffolding mobile app (Expo + React Native + TypeScript)"
                Invoke-Native 'create-expo-app' { npx --yes create-expo-app@latest $Name --template blank-typescript }
                Set-Location $ProjectDir
                Invoke-Native 'test deps' { npx expo install jest-expo jest @types/jest @testing-library/react-native -- --save-dev }
                Invoke-Native 'npm pkg'   { npm pkg set "scripts.test=jest" "jest.preset=jest-expo" }
                Write-Utf8 (Join-Path $ProjectDir '__tests__/App.test.tsx') @"
import { render } from '@testing-library/react-native'
import App from '../App'

describe('App', () => {
  it('renders without crashing', () => {
    const screen = render(<App />)
    expect(screen.toJSON()).toBeTruthy()
  })
})
"@
            }
            'script' {
                Write-Step "Scaffolding Python project"
                New-Item -ItemType Directory -Path $ProjectDir | Out-Null
                Set-Location $ProjectDir
                $pkg = ($Name.ToLower() -replace '[^a-z0-9]+', '_').Trim('_')
                if ($pkg -match '^[0-9]') { $pkg = "app_$pkg" }
                Write-Utf8 (Join-Path $ProjectDir 'pyproject.toml') @"
[project]
name = "$Name"
version = "0.1.0"
requires-python = ">=3.11"
dependencies = []

[project.optional-dependencies]
dev = ["pytest>=8", "ruff>=0.6"]

[project.scripts]
$Name = "$($pkg).main:main"

[build-system]
requires = ["setuptools>=68"]
build-backend = "setuptools.build_meta"

[tool.setuptools.packages.find]
where = ["src"]

[tool.pytest.ini_options]
testpaths = ["tests"]
pythonpath = ["src"]

[tool.ruff]
line-length = 100
"@
                Write-Utf8 (Join-Path $ProjectDir "src/$pkg/__init__.py") ''
                Write-Utf8 (Join-Path $ProjectDir "src/$pkg/main.py") @"
import argparse


def greet(name: str) -> str:
    return f"Hello, {name}!"


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="$Name")
    parser.add_argument("--name", default="world")
    args = parser.parse_args(argv)
    print(greet(args.name))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
"@
                Write-Utf8 (Join-Path $ProjectDir 'tests/test_main.py') @"
from $pkg.main import greet, main


def test_greet():
    assert greet("Ada") == "Hello, Ada!"


def test_main_returns_zero(capsys):
    assert main(["--name", "test"]) == 0
    assert "Hello, test!" in capsys.readouterr().out
"@
                Write-Utf8 (Join-Path $ProjectDir '.gitignore') "__pycache__/`n*.pyc`n.venv/`n*.egg-info/`n.pytest_cache/`n.ruff_cache/`ndist/`nbuild/`n"
                Write-Utf8 (Join-Path $ProjectDir 'README.md') "# $Name`n`nSetup:`n`n    python -m venv .venv`n    .venv\Scripts\activate`n    pip install -e "".[dev]""`n    pytest`n"
            }
            'nextjs' {
                throw 'Next.js scaffolding is only in new-project.sh (WSL). On Windows, use -Type nextjs together with -AddKitOnly.'
            }
            'blank' {
                Write-Step "Creating empty project (planner will propose a stack)"
                New-Item -ItemType Directory -Path $ProjectDir | Out-Null
                Write-Utf8 (Join-Path $ProjectDir 'README.md') "# $Name`n"
            }
        }
    } finally { Pop-Location }
}

# ---------- install the factory kit ----------
Write-Step 'Installing factory kit (agents, commands, workflows)'
foreach ($item in @('.claude', '.github')) {
    Copy-Item -Path (Join-Path $KitDir $item) -Destination $ProjectDir -Recurse -Force
}
# Point the project at the factory plugin's GitHub repo (owner/name)
$FactoryRepo = $env:FACTORY_REPO
if (-not $FactoryRepo) {
    $url = git -C $FactoryRoot remote get-url origin 2>$null
    if ($url) { $FactoryRepo = ($url -replace '^(https://github\.com/|git@github\.com:)', '') -replace '\.git$', '' }
}
if ($FactoryRepo) {
    foreach ($f in @('.claude/settings.json', '.github/workflows/factory.yml')) {
        $p = Join-Path $ProjectDir $f
        Write-Utf8 $p ([IO.File]::ReadAllText($p).Replace('__FACTORY_REPO__', $FactoryRepo))
    }
} else {
    Write-Warn2 'The factory has no GitHub remote yet: replace __FACTORY_REPO__ in .claude/settings.json and factory.yml later.'
}
$claudeMd = Join-Path $ProjectDir 'CLAUDE.md'
$kitRules = [IO.File]::ReadAllText((Join-Path $KitDir 'CLAUDE.md'))
$stack    = [IO.File]::ReadAllText((Join-Path $KitDir "stacks/$Type.md"))
if (Test-Path $claudeMd) {
    Add-Utf8 $claudeMd ("`n`n" + $kitRules + $stack)    # keep existing CLAUDE.md content
} else {
    Write-Utf8 $claudeMd ($kitRules + $stack)
}
$plans = Join-Path $ProjectDir 'docs/plans'
New-Item -ItemType Directory -Force -Path $plans | Out-Null
Write-Utf8 (Join-Path $plans '.gitkeep') ''

$gi = Join-Path $ProjectDir '.gitignore'
if (-not (Test-Path $gi)) { Write-Utf8 $gi '' }
$giText = [IO.File]::ReadAllText($gi)
if ($giText -notmatch '(?m)^\.env$') { Add-Utf8 $gi "`n# secrets`n.env`n.env.*`n!.env.example`n.claude/settings.local.json`n" }
Write-Ok 'kit installed'

# ---------- git ----------
Push-Location $ProjectDir
try {
    Write-Step 'Git'
    if (-not (Test-Path (Join-Path $ProjectDir '.git'))) {
        Invoke-Native 'git init' { git init -b main }
    }
    Invoke-Native 'git add' { git add -A }
    cmd /c "git diff --cached --quiet"
    if ($LASTEXITCODE -ne 0) {
        $msg = if ($AddKitOnly) { 'chore: add software factory kit' } else { "chore: scaffold $Type project with software factory kit" }
        Invoke-Native 'git commit' { git commit -m $msg }
    }
    Write-Ok 'committed'

    # ---------- GitHub ----------
    if (-not $NoGitHub) {
        Write-Step 'GitHub'
        cmd /c "gh auth status >nul 2>&1"
        if ($LASTEXITCODE -ne 0) {
            Write-Warn2 'Not signed in to GitHub (run setup.ps1). Skipping GitHub - project is local only.'
        } else {
            cmd /c "git remote get-url origin >nul 2>&1"
            if ($LASTEXITCODE -ne 0) {
                $vis = if ($Public) { '--public' } else { '--private' }
                Invoke-Native 'gh repo create' { gh repo create $Name $vis --source . --push }
            } else {
                Invoke-Native 'git push' { git push -u origin HEAD }
            }
            # labels (ignore 'already exists')
            cmd /c "gh label create factory --color 5319E7 --description ""Cloud agent builds this issue"" --force >nul 2>&1"
            cmd /c "gh label create backlog --color C5DEF5 --description ""Planned work, not started"" --force >nul 2>&1"
            Write-Ok "repo ready: $(gh repo view --json url -q .url)"

            Write-Host ''
            Write-Host '    Connect the cloud agent (once per repo):' -ForegroundColor Yellow
            Write-Host '      1. Install the Claude GitHub app on this repo: https://github.com/apps/claude'
            Write-Host '      2. Create a token from your Claude subscription:   claude setup-token'
            Write-Host '      3. Store it in the repo:                          gh secret set CLAUDE_CODE_OAUTH_TOKEN'
            $ans = Read-Host '    Do steps 2+3 now? (y/N)'
            if ($ans -match '^[yY]') {
                claude setup-token
                Write-Host '    Paste the token that was printed above:'
                gh secret set CLAUDE_CODE_OAUTH_TOKEN
            }
        }
    }
} finally { Pop-Location }

Write-Host "`nDone: $ProjectDir" -ForegroundColor Green
Write-Host @"

How to use it:
  Local   cd "$ProjectDir"; claude
          then:  /backlog <describe the app>     -> breaks it into issues
                 /ship <issue number or idea>     -> plan, build, test, review, PR
  Cloud   add the label 'factory' to a GitHub issue -> agent opens a PR
          comment '@claude ...' on any issue/PR     -> agent responds or fixes
"@
