---
description: Strict read-only review of the current branch against CLAUDE.md and its plan.
model: sonnet
---

Run the `factory:reviewer` subagent on the current branch (`git diff main...HEAD`). Pass it the matching plan from `docs/plans/` if there is one.

Report its verdict and findings as they are. Do not fix anything unless I ask.
