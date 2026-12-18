# Software Factory

An AI agent production line for your projects, built on [Claude Code](https://claude.com/claude-code). You write what you want; agents plan, build, test and review it; you merge.

```
  idea ──/factory:backlog──▶ GitHub issues
                         │  label "factory"  (cloud)   or   /factory:ship 12  (local)
                         ▼
   ┌─────────┐   ┌─────────┐   ┌────────┐   ┌──────────┐
   │ planner │ ▶ │ builder │ ▶ │ tester │ ▶ │ reviewer │ ──▶ Pull request ──▶ you merge
   └─────────┘   └─────────┘   └────────┘   └──────────┘
        ▲                                        │
        └────── changes requested (max 2x) ──────┘
                         │
                   CI (lint + typecheck + tests) runs on every PR
```

## How it is split: one plugin, a thin layer per project

```
software-factory/    this repo: a Claude Code plugin marketplace
  plugins/factory/   the plugin, installed once per machine:
                     agents + /factory:ship, /factory:plan, /factory:review, /factory:backlog
  kit/               the thin per-project layer, copied into each repo:
                     CLAUDE.md rules + stack, .claude/settings.json, GitHub workflows
```

- Improve an agent or command in `plugins/factory/` and push: every project picks it up (`autoUpdate`), nothing to copy around.
- Each project only keeps what is about that project: its stack commands, permissions, default model, and the GitHub workflows (GitHub Actions can only read those from the repo itself).
- A project's `.claude/settings.json` names the plugin (`extraKnownMarketplaces` + `enabledPlugins`). In the cloud, the workflow installs the plugin on every run.

Only want the agents and commands, without the scripts?

```bash
claude plugin marketplace add Jippiter/software-factory
claude plugin install factory@software-factory
```

## Models: Sonnet first, Opus for hard work

| Station | Agent | Model |
|---|---|---|
| main session (`claude` in the project) | – | Sonnet (`.claude/settings.json`) |
| the `/factory:*` commands themselves | – | Sonnet (pinned in the command) |
| plan | `planner` | Sonnet; rates the work `simple` / `standard` / `hard` |
| plan, hard work | `architect` | **Opus** |
| build | `builder` | Sonnet |
| build, hard work | `senior-builder` | **Opus** |
| test | `tester` | Sonnet |
| review | `reviewer` | Sonnet |

Opus is only used when you ask for it or the work needs it:
- `/factory:ship 12 --hard` or `/factory:plan 12 --hard`;
- the issue has the label **`hard`** (in the cloud, the whole run then starts on Opus);
- the planner rates the plan `hard` (large refactor, migration, auth, subtle bug, unclear approach);
- the Sonnet builder fails review twice: one last round goes to `senior-builder`.

For a one-off interactive session on Opus: `/model opus` inside Claude Code, `/model sonnet` to go back.

## 1. One-time setup

### Linux / WSL (recommended)

```bash
git clone https://github.com/Jippiter/software-factory ~/software-factory
bash ~/software-factory/setup.sh
```

`setup.sh` installs whatever is missing (git, a recent GitHub CLI, Node.js LTS via nvm, Python 3, Claude Code), sets your git name/email, signs you in to GitHub and installs the factory plugin. Run `claude` once and log in with your Claude account, then run `setup.sh` again if the plugin step was skipped.

On WSL, keep projects in the Linux filesystem (`~/...`), not under `/mnt/c`: npm and git are much faster there.

### Windows (PowerShell)

Double-click **`setup.cmd`** (or run `powershell -ExecutionPolicy Bypass -File .\setup.ps1`). It installs Git, GitHub CLI, Node.js LTS, Python 3.12 and Claude Code, sets your git name/email and signs you in to GitHub. Then run `claude` once and log in, and install the plugin with the two commands above.

## 2. Start a project

### Linux / WSL

```bash
F=~/software-factory
bash $F/new-project.sh --name shop      --type nextjs   # Next.js + TS + Vitest
bash $F/new-project.sh --name todo-web  --type web      # Vite + React + TS + Vitest
bash $F/new-project.sh --name sync-tool --type script   # Python + pytest + ruff
bash $F/new-project.sh --name habit-app --type mobile   # Expo + React Native + Jest
bash $F/new-project.sh --name idea-x    --type blank    # planner proposes the stack
```

New projects go to `$FACTORY_PROJECTS_DIR` (default `~/code`; override per run with `--path`), are committed, and pushed to a new private GitHub repo. Options: `--no-github`, `--public`, `--yes`.

Add the factory to an existing repo:

```bash
bash $F/new-project.sh --add-kit-only --path ~/code/my-app --type nextjs
```

This cuts a `factory/setup-kit` branch from `origin/main` in a separate worktree (your checkout, its branch and uncommitted work are not touched), keeps any existing file of yours (it warns which ones), appends the factory rules to your `CLAUDE.md`, pushes the branch and offers to open a PR.

### Windows (PowerShell)

```powershell
.\new-project.ps1 -Name todo-web  -Type web      # Vite + React + TS + Vitest
.\new-project.ps1 -Name sync-tool -Type script   # Python + pytest + ruff
.\new-project.ps1 -Name habit-app -Type mobile   # Expo + React Native + Jest
.\new-project.ps1 -Name idea-x    -Type blank    # planner proposes the stack
.\new-project.ps1 -AddKitOnly -Path ..\my-app -Type nextjs   # existing repo
```

Projects are created next to this folder. Options: `-NoGitHub`, `-Public`, `-Path <folder>`. Next.js scaffolding is only in `new-project.sh`.

## 3. Connect the cloud agent (once per repo)

The script offers to do this; manually it's:

1. Install the Claude GitHub app on the repo: https://github.com/apps/claude
2. `claude setup-token` (creates a token from your Claude subscription)
3. In the project folder: `gh secret set CLAUDE_CODE_OAUTH_TOKEN` and paste it

Prefer pay-per-use API billing? Use `gh secret set ANTHROPIC_API_KEY` and swap the commented auth line in `.github/workflows/factory.yml`.

The label-triggered workflow runs the version on the default branch, so merge the kit PR before labelling issues.

## 4. Run the line

**Local (interactive, you watch):** `cd` into the project, run `claude`, then:

| Command | What it does |
|---|---|
| `/factory:backlog <app idea>` | splits the idea into small GitHub issues (asks before creating) |
| `/factory:ship <issue # or idea> [--hard]` | full line: plan → build → test → review → PR |
| `/factory:plan <issue # or idea>` | only writes the plan in `docs/plans/` |
| `/factory:review` | strict review of the current branch |

> First time in a repo: accept the "trust this folder" question once (in the main checkout, not a worktree). Until you do, Claude Code ignores the `permissions` in `.claude/settings.json`, and agents get blocked on `git commit` and other commands, in headless `claude -p` runs too.

**Cloud (unattended, from your phone too):**
- Add the label **`factory`** to an issue → the agent runs the whole line in GitHub Actions and opens a PR (or comments with questions if the issue is unclear). Add **`hard`** as well to run it on Opus.
- Comment **`@claude <request>`** on any issue or PR → it answers or pushes a fix, e.g. `@claude the reviewer is right, fix the null check`.

## What's in the box

```
setup.sh                        one-time setup (Linux / WSL)
new-project.sh                  scaffold + wire a project (Linux / WSL)
setup.ps1 / setup.cmd           one-time setup (Windows)
new-project.ps1 / .cmd          scaffold + wire a project (Windows)
.claude-plugin/marketplace.json this repo as a plugin marketplace ("software-factory")
plugins/factory/                the plugin
  agents/                       planner, builder, tester, reviewer (Sonnet)
                                architect, senior-builder (Opus, hard work only)
  commands/                     /factory:ship, :plan, :review, :backlog
kit/                            thin layer copied into every project
  CLAUDE.md                     factory rules all agents follow
  stacks/*.md                   per-stack commands appended to CLAUDE.md
  .claude/settings.json         default model Sonnet, plugin reference, safe permissions
  .github/workflows/factory.yml cloud agent (label + @claude)
  .github/workflows/ci.yml      lint + typecheck + tests on every PR
  .github/ISSUE_TEMPLATE/       feature + bug "work orders"
```

## Safety rails

- Agents work on `factory/...` branches and **never merge**: you're the last station.
- `settings.json` blocks force-push, pushing to `main`, `gh pr merge`, `rm -rf` and reading `.env` files; pushes, PR creation and installs ask first when you run locally.
- The reviewer is a separate agent with read-only tools, so code isn't grading itself.
- Tip: turn on branch protection for `main` (require a PR and passing CI).

## Customize

Change the line for **all** projects in `plugins/factory/` (e.g. add a `designer` or `security` agent in `agents/`), check it with `claude plugin validate .`, commit and push; projects pick it up on their next session. Change `kit/` for the per-project layer of future projects, or edit a project's own `.claude/settings.json` and `CLAUDE.md` to tune just that one.

## License

[MIT](LICENSE)
