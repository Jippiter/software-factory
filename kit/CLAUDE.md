# Project rules (Software Factory)

This repo is built by an AI agent pipeline with a human as final reviewer.
Every change flows through the same stations:

1. **Plan** – `planner` agent turns an issue/request into a short spec + task list in `docs/plans/`.
2. **Build** – `builder` agent implements the plan in small, focused commits.
3. **Test** – `tester` agent writes/extends tests and runs the full suite until green.
4. **Review** – `reviewer` agent checks the diff against this file and the plan.
5. **Ship** – a pull request is opened; a human merges. Agents never merge to `main`.

Run the whole line with `/factory:ship <issue number or description>` (from the `factory` plugin, installed once per machine).

## Models (cost first)
- **Sonnet** is the default for everything: the main session (`.claude/settings.json`), the factory commands, and the planner, builder, tester and reviewer agents.
- **Opus** is only for hard work: the `architect` (sharpens the plan) and the `senior-builder` (builds it). `/factory:ship` uses them when you pass `--hard`, when the issue has the label `hard`, when the planner rates the plan `hard`, or when the Sonnet builder fails review twice.
- Do not switch to Opus for routine work. If a task turns out harder than rated, say so and let the human decide, or escalate as `/factory:ship` describes.

## Ground rules for every agent
- Work on a branch named `factory/<issue>-<short-slug>`. Never commit to `main`.
- Read the plan before writing code. If no plan exists, make one first.
- Keep PRs small: one feature or fix per PR. If a plan grows beyond ~400 changed lines, split it.
- Tests are not optional. New behaviour needs a test; a bug fix needs a test that failed before.
- Run the project's test + lint commands (see "Commands" below) before saying anything is done.
- Never commit secrets. Config goes in `.env` (git-ignored) with a documented `.env.example`.
- Don't add dependencies without saying why in the PR description.
- If requirements are unclear, write the open questions into the plan and the PR instead of guessing silently.
- Prefer boring, well-known libraries and simple code over clever code.

## Commit & PR style
- Conventional commits: `feat:`, `fix:`, `test:`, `refactor:`, `docs:`, `chore:`.
- PR description: what changed, why, how it was tested, open questions. Link the issue (`Closes #N`).

## Commands
<!-- new-project.ps1 appends the stack-specific section below -->
