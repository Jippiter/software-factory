---
description: Split an app idea or feature into small GitHub issues (asks before creating them).
argument-hint: <idea or feature description>
model: sonnet
---

Turn this into a backlog of small GitHub issues: $ARGUMENTS

1. Read `CLAUDE.md`, the README and the existing open issues (`gh issue list --state open`) so you do not duplicate work.
2. Split the idea into issues that are each one small PR (roughly under 400 changed lines), in a sensible build order.
3. For each issue draft: a title, a short description, acceptance criteria as a checklist, and a guess at complexity (`simple` / `standard` / `hard`). Mark dependencies ("after #...").
4. Show me the whole list and **wait for my OK** before creating anything.
5. After my OK, create them with `gh issue create` and the label `backlog`; add the label `hard` to issues rated hard. Reply with the issue numbers and titles.
