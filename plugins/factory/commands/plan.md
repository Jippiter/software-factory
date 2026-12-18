---
description: Only write the plan for an issue or idea in docs/plans/ (no code). Add --hard to have the Opus architect sharpen it.
argument-hint: <issue number or idea> [--hard]
model: sonnet
---

Run the `factory:planner` subagent for: $ARGUMENTS

If the arguments contain `--hard`, the issue has the label `hard`, or the planner rates it `Complexity: hard`, then run the `factory:architect` subagent on the resulting plan as well. Otherwise do not use the architect.

Reply with the plan path, its complexity rating, and the open questions. Do not write product code.
