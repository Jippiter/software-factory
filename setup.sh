#!/usr/bin/env bash
# Software Factory - one-time machine setup for WSL / Linux (Ubuntu/Debian).
# Installs/checks: git, GitHub CLI, Node.js LTS (via nvm), Python 3, Claude Code.
# Then sets your git identity and signs you in to GitHub.
#
# Run from WSL:  bash setup.sh
set -euo pipefail

step() { printf '\n\033[36m==> %s\033[0m\n' "$*"; }
ok()   { printf '    \033[32m[ok]\033[0m %s\n' "$*"; }
warn() { printf '    \033[33m[!]\033[0m %s\n' "$*"; }
has()  { command -v "$1" >/dev/null 2>&1; }
# A Windows binary leaking in through the WSL PATH (/mnt/c/...) does not count.
has_linux() { local p; p=$(command -v "$1" 2>/dev/null) || return 1; [[ $p != /mnt/* ]]; }

if ! grep -qi microsoft /proc/version 2>/dev/null; then
  warn "This does not look like WSL. The script works on any Debian/Ubuntu, continuing."
fi

step 'System packages (git, python3, curl)'
need=()
has_linux git     || need+=(git)
has_linux curl    || need+=(curl)
has_linux python3 || need+=(python3)
python3 -m venv --help >/dev/null 2>&1 || need+=(python3-venv)
python3 -m pip --version >/dev/null 2>&1 || need+=(python3-pip)
if ((${#need[@]})); then
  echo "    installing: ${need[*]} (sudo password may be asked)"
  sudo apt-get update -y && sudo apt-get install -y "${need[@]}"
fi
ok "git $(git --version | awk '{print $3}'), $(python3 --version)"

step 'GitHub CLI'
gh_ver=$(gh --version 2>/dev/null | head -1 | awk '{print $3}' || true)
if has_linux gh && [ "$(printf '%s\n' 2.40.0 "${gh_ver%%+*}" | sort -V | head -1)" = 2.40.0 ]; then
  ok "gh already installed ($(gh --version | head -1))"
else
  [ -n "$gh_ver" ] && echo "    gh $gh_ver is too old (Ubuntu's own package); upgrading from the official GitHub repo ..."
  echo '    installing gh from the official GitHub apt repo ...'
  sudo mkdir -p -m 755 /etc/apt/keyrings
  curl -fsSL https://cli.github.com/packages/githubcli-archive-keyring.gpg \
    | sudo tee /etc/apt/keyrings/githubcli-archive-keyring.gpg >/dev/null
  sudo chmod go+r /etc/apt/keyrings/githubcli-archive-keyring.gpg
  echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/githubcli-archive-keyring.gpg] https://cli.github.com/packages stable main" \
    | sudo tee /etc/apt/sources.list.d/github-cli.list >/dev/null
  sudo apt-get update -y && sudo apt-get install -y gh
  ok 'gh installed'
fi

step 'Node.js (nvm)'
export NVM_DIR="${NVM_DIR:-$HOME/.nvm}"
# shellcheck disable=SC1091
[ -s "$NVM_DIR/nvm.sh" ] && . "$NVM_DIR/nvm.sh"
if has_linux node; then
  ok "node $(node -v) ($(command -v node))"
else
  if ! has nvm; then
    echo '    installing nvm ...'
    curl -fsSL https://raw.githubusercontent.com/nvm-sh/nvm/v0.40.3/install.sh | bash
    # shellcheck disable=SC1091
    . "$NVM_DIR/nvm.sh"
  fi
  nvm install --lts && nvm alias default 'lts/*'
  ok "node $(node -v)"
fi

step 'Claude Code'
export PATH="$HOME/.local/bin:$PATH"
if has_linux claude; then
  ok "Claude Code already installed ($(claude --version))"
else
  echo '    installing Claude Code (official installer) ...'
  curl -fsSL https://claude.ai/install.sh | bash
  if has_linux claude; then ok 'Claude Code installed'
  else warn 'Installed, but "claude" is not on PATH yet: open a new WSL terminal (expected in ~/.local/bin).'; fi
fi

step 'Git identity'
name=$(git config --global user.name || true)
email=$(git config --global user.email || true)
[ -n "$name" ]  || { read -rp '    Your name for git commits: ' name;   git config --global user.name "$name"; }
[ -n "$email" ] || { read -rp '    Your email for git commits: ' email; git config --global user.email "$email"; }
git config --global init.defaultBranch main
git config --global core.autocrlf input   # keep LF in repos, even if a file came from Windows
ok "git user: $name <$email>"

step 'GitHub sign-in'
if gh auth status >/dev/null 2>&1; then ok 'already signed in to GitHub'
else
  echo '    Sign in to GitHub (opens a device code you enter in your Windows browser).'
  gh auth login --web --git-protocol https --scopes 'repo,workflow'
fi
gh auth setup-git >/dev/null 2>&1 || true

step 'Claude sign-in'
echo '    If you have not used Claude Code in WSL yet, start it once with:  claude'
echo '    and pick "Claude account" to log in with your subscription.'

step 'Factory plugin (agents + /factory:ship)'
FACTORY_ROOT=$(cd "$(dirname "$0")" && pwd)
repo=${FACTORY_REPO:-$(git -C "$FACTORY_ROOT" remote get-url origin 2>/dev/null | sed -E 's#^(https://github\.com/|git@github\.com:)##; s#\.git$##' || true)}
if ! has_linux claude; then
  warn 'Claude Code not on PATH yet: run setup.sh again in a new terminal to install the plugin.'
elif claude plugin list 2>/dev/null | grep -q 'factory@software-factory'; then
  ok 'factory plugin already installed'
else
  # GitHub repo if the factory has been pushed; otherwise the local folder (works on this machine only).
  src=${repo:-$FACTORY_ROOT}
  if claude plugin marketplace add "$src" && claude plugin install factory@software-factory; then
    ok "factory plugin installed from $src"
  else
    warn "plugin install failed; try: claude plugin marketplace add $src && claude plugin install factory@software-factory"
  fi
fi

printf '\n\033[32mSetup done.\033[0m Next:\n'
echo "    bash $(cd "$(dirname "$0")" && pwd)/new-project.sh --name my-app --type nextjs   (web | nextjs | script | mobile | blank)"
echo "    bash $(cd "$(dirname "$0")" && pwd)/new-project.sh --add-kit-only --path ~/code/my-app --type nextjs"
