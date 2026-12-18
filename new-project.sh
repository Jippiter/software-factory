#!/usr/bin/env bash
# Software Factory - create a new project wired into the agent pipeline (WSL / Linux).
#
# Examples:
#   bash new-project.sh --name todo-web  --type web       # Vite + React + TS + Vitest
#   bash new-project.sh --name shop      --type nextjs    # Next.js + TS + Vitest
#   bash new-project.sh --name sync-tool --type script    # Python + pytest + ruff
#   bash new-project.sh --name habit-app --type mobile    # Expo + React Native + Jest
#   bash new-project.sh --name idea-x    --type blank     # planner proposes the stack
#   bash new-project.sh --add-kit-only --path ~/code/my-app --type nextjs
#
# Options: --path <dir> (parent folder for new projects, or the project with --add-kit-only)
#          --no-github  --public  --add-kit-only  --yes (no questions)
# New projects go to $FACTORY_PROJECTS_DIR (default ~/code).
set -euo pipefail

step() { printf '\n\033[36m==> %s\033[0m\n' "$*"; }
ok()   { printf '    \033[32m[ok]\033[0m %s\n' "$*"; }
warn() { printf '    \033[33m[!]\033[0m %s\n' "$*"; }
die()  { printf '\033[31merror:\033[0m %s\n' "$*" >&2; exit 1; }

FACTORY_ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
KIT_DIR="$FACTORY_ROOT/kit"

NAME='' TYPE='blank' TARGET='' NO_GITHUB=0 PUBLIC=0 ADD_KIT_ONLY=0 YES=0
while (($#)); do
  case "$1" in
    --name) NAME=${2:?}; shift 2 ;;
    --type) TYPE=${2:?}; shift 2 ;;
    --path) TARGET=${2:?}; shift 2 ;;
    --no-github) NO_GITHUB=1; shift ;;
    --public) PUBLIC=1; shift ;;
    --add-kit-only) ADD_KIT_ONLY=1; shift ;;
    --yes|-y) YES=1; shift ;;
    -h|--help) sed -n '2,14p' "$0"; exit 0 ;;
    *) die "unknown option: $1 (see --help)" ;;
  esac
done
case "$TYPE" in web|nextjs|script|mobile|blank) ;; *) die "--type must be web, nextjs, script, mobile or blank" ;; esac
[ -f "$KIT_DIR/.claude/settings.json" ] || die "kit is incomplete: $KIT_DIR/.claude/settings.json is missing"

# The agents and commands live in the factory plugin; projects point at its GitHub repo (owner/name).
factory_repo() {
  [ -n "${FACTORY_REPO:-}" ] && { echo "$FACTORY_REPO"; return; }
  git -C "$FACTORY_ROOT" remote get-url origin 2>/dev/null \
    | sed -E 's#^(https://github\.com/|git@github\.com:)##; s#\.git$##' | grep -E '^[^/]+/[^/]+$' || true
}
FACTORY_REPO=$(factory_repo)
if [ -z "$FACTORY_REPO" ]; then
  printf '\033[33m[!]\033[0m The factory has no GitHub remote yet, so projects cannot find the plugin.\n'
  printf '    Push %s to GitHub first, or set FACTORY_REPO=owner/name.\n' "$FACTORY_ROOT"
  FACTORY_REPO='__FACTORY_REPO__'
fi

confirm() { ((YES)) && return 1; local a; read -rp "    $1 (y/N) " a; [[ $a =~ ^[yY] ]]; }

# Node from nvm (non-interactive shells do not load ~/.bashrc). Never use Windows npm via /mnt/c.
export NVM_DIR="${NVM_DIR:-$HOME/.nvm}"
# shellcheck disable=SC1091
[ -s "$NVM_DIR/nvm.sh" ] && . "$NVM_DIR/nvm.sh"
export PATH="$HOME/.local/bin:$PATH"
need_node() {
  local p; p=$(command -v npm 2>/dev/null) || die "npm not found in WSL. Run setup.sh first."
  [[ $p == /mnt/* ]] && die "npm resolves to the Windows install ($p). Run setup.sh to install Node in WSL."
  return 0
}

# ---------- resolve target ----------
if ((ADD_KIT_ONLY)); then
  [ -n "$TARGET" ] || die 'with --add-kit-only, give --path to the existing project folder'
  [ -d "$TARGET" ] || die "folder not found: $TARGET"
  PROJECT_DIR=$(cd "$TARGET" && pwd)
  NAME=$(basename "$PROJECT_DIR")
else
  [ -n "$NAME" ] || read -rp 'Project name (letters, digits, dashes): ' NAME
  [[ $NAME =~ ^[A-Za-z0-9][A-Za-z0-9._-]*$ ]] || die "invalid project name '$NAME'"
  if [ -n "$TARGET" ]; then PARENT=$TARGET
  elif [ -n "${FACTORY_PROJECTS_DIR:-}" ]; then PARENT=$FACTORY_PROJECTS_DIR
  else PARENT=$HOME/code; fi
  mkdir -p "$PARENT"
  PROJECT_DIR="$(cd "$PARENT" && pwd)/$NAME"
  [ ! -e "$PROJECT_DIR" ] || die "folder already exists: $PROJECT_DIR (use --add-kit-only --path to add the factory to it)"
fi
[[ $PROJECT_DIR == /mnt/* ]] && warn "Project is on the Windows drive ($PROJECT_DIR). That works, but npm and git are much faster in the Linux filesystem (~/...)."

# In an existing git repo the kit goes on its own branch (factory/setup-kit), cut from the
# default branch in a separate worktree. Your checkout, its current branch and any
# uncommitted work are not touched.
if ((ADD_KIT_ONLY)) && git -C "$PROJECT_DIR" rev-parse --verify -q HEAD >/dev/null 2>&1; then
  REPO_DIR=$PROJECT_DIR
  KIT_BRANCH=factory/setup-kit
  step "Preparing branch $KIT_BRANCH in a separate worktree"
  if git -C "$REPO_DIR" remote get-url origin >/dev/null 2>&1; then
    git -C "$REPO_DIR" fetch -q origin || warn 'git fetch failed, using the local state'
    for b in origin/main origin/master; do
      git -C "$REPO_DIR" rev-parse -q --verify "$b" >/dev/null && { BASE=$b; break; }
    done
    [ -n "${BASE:-}" ] || BASE=$(git -C "$REPO_DIR" symbolic-ref -q --short refs/remotes/origin/HEAD 2>/dev/null || true)
  fi
  [ -n "${BASE:-}" ] || { git -C "$REPO_DIR" rev-parse -q --verify main >/dev/null && BASE=main || BASE=HEAD; }
  WORKTREE=$(mktemp -d)/$NAME
  cleanup_worktree() { git -C "$REPO_DIR" worktree remove --force "$WORKTREE" >/dev/null 2>&1 || true; }
  trap cleanup_worktree EXIT
  if git -C "$REPO_DIR" rev-parse -q --verify "refs/heads/$KIT_BRANCH" >/dev/null; then
    git -C "$REPO_DIR" worktree add -q "$WORKTREE" "$KIT_BRANCH" \
      || die "branch $KIT_BRANCH is checked out somewhere else; remove it there first"
  else
    git -C "$REPO_DIR" worktree add -q -b "$KIT_BRANCH" "$WORKTREE" "$BASE"
    git -C "$WORKTREE" branch -q --unset-upstream 2>/dev/null || true
  fi
  ok "branch $KIT_BRANCH from $BASE (your checkout stays on $(git -C "$REPO_DIR" branch --show-current))"
  PROJECT_DIR=$WORKTREE
fi

# ---------- scaffold ----------
if ((ADD_KIT_ONLY == 0)); then
  cd "$(dirname "$PROJECT_DIR")"
  case "$TYPE" in
    web)
      need_node; step 'Scaffolding web app (Vite + React + TypeScript)'
      npx --yes create-vite@latest "$NAME" --template react-ts --no-interactive
      cd "$PROJECT_DIR"
      npm install
      npm install -D vitest jsdom @testing-library/react @testing-library/jest-dom
      npm pkg set scripts.test=vitest
      cat > vitest.config.ts <<'EOF'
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
EOF
      echo "import '@testing-library/jest-dom/vitest'" > src/setupTests.ts
      cat > src/App.test.tsx <<'EOF'
import { render } from '@testing-library/react'
import App from './App'

describe('App', () => {
  it('renders without crashing', () => {
    const { container } = render(<App />)
    expect(container.firstChild).toBeInTheDocument()
  })
})
EOF
      ;;
    nextjs)
      need_node; step 'Scaffolding Next.js app (App Router + TypeScript)'
      npx --yes create-next-app@latest "$NAME" --ts --eslint --app --tailwind --use-npm --yes --disable-git
      cd "$PROJECT_DIR"
      npm install -D vitest @vitejs/plugin-react jsdom @testing-library/react @testing-library/jest-dom
      npm pkg set scripts.test="vitest run"
      cat > vitest.config.mts <<'EOF'
import { defineConfig } from 'vitest/config'
import react from '@vitejs/plugin-react'
import { fileURLToPath } from 'node:url'

export default defineConfig({
  plugins: [react()],
  resolve: { alias: { '@': fileURLToPath(new URL('./', import.meta.url)) } },
  test: {
    environment: 'jsdom',
    globals: true,
    setupFiles: ['./vitest.setup.ts'],
    exclude: ['node_modules', '.next'],
  },
})
EOF
      echo "import '@testing-library/jest-dom/vitest'" > vitest.setup.ts
      mkdir -p lib
      cat > lib/greet.ts <<'EOF'
export function greet(name: string): string {
  return `Hello, ${name}!`
}
EOF
      cat > lib/greet.test.ts <<'EOF'
import { greet } from './greet'

describe('greet', () => {
  it('greets by name', () => {
    expect(greet('Ada')).toBe('Hello, Ada!')
  })
})
EOF
      ;;
    mobile)
      need_node; step 'Scaffolding mobile app (Expo + React Native + TypeScript)'
      npx --yes create-expo-app@latest "$NAME" --template blank-typescript
      cd "$PROJECT_DIR"
      npx expo install jest-expo jest @types/jest @testing-library/react-native -- --save-dev
      npm pkg set scripts.test=jest jest.preset=jest-expo
      mkdir -p __tests__
      cat > __tests__/App.test.tsx <<'EOF'
import { render } from '@testing-library/react-native'
import App from '../App'

describe('App', () => {
  it('renders without crashing', () => {
    const screen = render(<App />)
    expect(screen.toJSON()).toBeTruthy()
  })
})
EOF
      ;;
    script)
      step 'Scaffolding Python project'
      mkdir -p "$PROJECT_DIR" && cd "$PROJECT_DIR"
      PKG=$(echo "$NAME" | tr '[:upper:]' '[:lower:]' | sed -E 's/[^a-z0-9]+/_/g; s/^_+|_+$//g')
      [[ $PKG =~ ^[0-9] ]] && PKG="app_$PKG"
      mkdir -p "src/$PKG" tests
      cat > pyproject.toml <<EOF
[project]
name = "$NAME"
version = "0.1.0"
requires-python = ">=3.11"
dependencies = []

[project.optional-dependencies]
dev = ["pytest>=8", "ruff>=0.6"]

[project.scripts]
$NAME = "$PKG.main:main"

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
EOF
      : > "src/$PKG/__init__.py"
      cat > "src/$PKG/main.py" <<EOF
import argparse


def greet(name: str) -> str:
    return f"Hello, {name}!"


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="$NAME")
    parser.add_argument("--name", default="world")
    args = parser.parse_args(argv)
    print(greet(args.name))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
EOF
      cat > tests/test_main.py <<EOF
from $PKG.main import greet, main


def test_greet():
    assert greet("Ada") == "Hello, Ada!"


def test_main_returns_zero(capsys):
    assert main(["--name", "test"]) == 0
    assert "Hello, test!" in capsys.readouterr().out
EOF
      printf '__pycache__/\n*.pyc\n.venv/\n*.egg-info/\n.pytest_cache/\n.ruff_cache/\ndist/\nbuild/\n' > .gitignore
      printf '# %s\n\nSetup:\n\n    python3 -m venv .venv\n    source .venv/bin/activate\n    pip install -e ".[dev]"\n    pytest\n' "$NAME" > README.md
      ;;
    blank)
      step 'Creating empty project (planner will propose a stack)'
      mkdir -p "$PROJECT_DIR"
      printf '# %s\n' "$NAME" > "$PROJECT_DIR/README.md"
      ;;
  esac
fi

# ---------- install the factory kit ----------
step 'Installing factory kit (agents, commands, workflows)'
cd "$PROJECT_DIR"
skipped=()
while IFS= read -r -d '' src; do
  rel=${src#"$KIT_DIR"/}
  if [ -e "$rel" ]; then skipped+=("$rel"); continue; fi
  mkdir -p "$(dirname "$rel")"
  sed "s#__FACTORY_REPO__#$FACTORY_REPO#g" "$src" > "$rel"
done < <(find "$KIT_DIR/.claude" "$KIT_DIR/.github" -type f -print0)
for f in "${skipped[@]}"; do warn "kept existing $f (compare with kit/$f by hand)"; done
if [[ " ${skipped[*]} " == *' .claude/settings.json '* ]] && ! grep -q '"model"' .claude/settings.json; then
  warn 'your .claude/settings.json has no "model": add "model": "sonnet" (and the extraKnownMarketplaces/enabledPlugins block from kit/.claude/settings.json)'
fi

if [ -f CLAUDE.md ] && grep -q 'Project rules (Software Factory)' CLAUDE.md; then
  warn 'CLAUDE.md already has the factory rules, left as is'
else
  [ -s CLAUDE.md ] && printf '\n\n' >> CLAUDE.md
  cat "$KIT_DIR/CLAUDE.md" "$KIT_DIR/stacks/$TYPE.md" >> CLAUDE.md
fi
mkdir -p docs/plans && touch docs/plans/.gitkeep
touch .gitignore
if ! grep -qx '.env' .gitignore; then
  printf '\n# secrets\n.env\n.env.*\n!.env.example\n' >> .gitignore
fi
grep -qx '.claude/settings.local.json' .gitignore || printf '.claude/settings.local.json\n' >> .gitignore
ok 'kit installed'

# ---------- factory plugin on this machine ----------
if command -v claude >/dev/null 2>&1 && [ "$FACTORY_REPO" != '__FACTORY_REPO__' ]; then
  step 'Factory plugin'
  if claude plugin list 2>/dev/null | grep -q 'factory@software-factory'; then
    ok 'factory plugin already installed'
  else
    claude plugin marketplace add "$FACTORY_REPO" >/dev/null 2>&1 || true
    if claude plugin install factory@software-factory >/dev/null 2>&1; then ok 'factory plugin installed'
    else warn "could not install the plugin; run: claude plugin marketplace add $FACTORY_REPO && claude plugin install factory@software-factory"; fi
  fi
fi

# ---------- git ----------
step 'Git'
git rev-parse --is-inside-work-tree >/dev/null 2>&1 || git init -b main -q
BRANCH=$(git branch --show-current)
git add -A
if ! git diff --cached --quiet; then
  if ((ADD_KIT_ONLY)); then git commit -q -m 'chore: add software factory kit'
  else git commit -q -m "chore: scaffold $TYPE project with software factory kit"; fi
fi
ok "committed on $BRANCH"

# ---------- GitHub ----------
if ((NO_GITHUB == 0)); then
  step 'GitHub'
  if ! gh auth status >/dev/null 2>&1; then
    warn 'Not signed in to GitHub (run setup.sh). Skipping GitHub - project is local only.'
  else
    if ! git remote get-url origin >/dev/null 2>&1; then
      vis=--private; ((PUBLIC)) && vis=--public
      gh repo create "$NAME" "$vis" --source . --push
    else
      git push -u origin HEAD
      if ((ADD_KIT_ONLY)) && confirm "Open a pull request for $BRANCH now?"; then
        gh pr create --fill --head "$BRANCH" || warn 'could not open the PR, open it on GitHub'
      fi
    fi
    # gh api instead of `gh label` so old gh versions work too; an existing label is left alone.
    add_label() { gh api 'repos/{owner}/{repo}/labels' -f name="$1" -f color="$2" -f description="$3" >/dev/null 2>&1 || true; }
    add_label factory 5319E7 'Cloud agent builds this issue'
    add_label backlog C5DEF5 'Planned work, not started'
    add_label hard    B60205 'Hard work: factory uses Opus'
    ok "repo ready: $(gh repo view --json url -q .url)"

    echo
    printf '    \033[33mConnect the cloud agent (once per repo):\033[0m\n'
    echo '      1. Install the Claude GitHub app on this repo: https://github.com/apps/claude'
    echo '      2. Create a token from your Claude subscription:   claude setup-token'
    echo '      3. Store it in the repo:                          gh secret set CLAUDE_CODE_OAUTH_TOKEN'
    if confirm 'Do steps 2+3 now?'; then
      claude setup-token
      echo '    Paste the token that was printed above:'
      gh secret set CLAUDE_CODE_OAUTH_TOKEN
    fi
  fi
fi

printf '\n\033[32mDone:\033[0m %s\n' "${REPO_DIR:-$PROJECT_DIR}"
cat <<EOF

How to use it:
  Local   cd "${REPO_DIR:-$PROJECT_DIR}" && claude          (runs on Sonnet)
          then:  /factory:backlog <describe the app> -> breaks it into issues
                 /factory:ship <issue or idea>      -> plan, build, test, review, PR
                 /factory:ship <issue> --hard       -> same, with Opus for plan + build
  Cloud   label a GitHub issue 'factory'           -> agent opens a PR (add 'hard' for Opus)
          comment '@claude ...' on any issue/PR     -> agent responds or fixes
EOF
