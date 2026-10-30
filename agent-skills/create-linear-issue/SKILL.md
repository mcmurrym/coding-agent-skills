---
name: create-linear-issue
description: Research, shape, and create Linear issues from rough feature, bug, or planning prompts. Use when the user invokes /create-linear-issue or asks to create a Linear issue after doing repository/product research, deciding whether the work is one issue or a parent with sub-issues, preserving concrete requirements, and setting proper blocking or blocked-by relationships.
requires:
  - issue-shaping
  - linear
---

# Create Linear Issue

## Overview

Turn a rough product prompt into real Linear issue(s). Shaping is handled by
`issue-shaping`; this skill owns the Linear-specific creation.

## Workflow

### 1. Shape the issue

Invoke `issue-shaping`. It will research the repository, search the backlog for
duplicates, decide single issue versus parent with sub-issues, and draft the body.

For the duplicate search, use the Linear MCP tools to search existing issues for the
main nouns, module names, and user-facing concepts. If issue search or list tools are
not currently exposed, use tool discovery for Linear before skipping this step.

If `issue-shaping` reports an exact duplicate, stop and recommend updating it.

### 2. Carry through explicit field values

If the user provided an explicit team, project, priority, labels, assignee, or due date,
carry those through to creation.

Creating a normal issue requires at least `team` and `title`.

### 3. Create the Linear issue(s)

- Use `mcp__linear.save_issue` when available.
- Use `description` with literal Markdown newlines.
- Use `labels`, `project`, `priority`, `assignee`, `state`, `links`, `parentId`,
  `blocks`, and `blockedBy` when known.
- Treat `blocks` and `blockedBy` as append-only relationship updates.
- For parent and sub-issue structures:
  - Create the parent as the product umbrella with final outcome, scope, and non-goals.
  - Create sibling sub-issues with `parentId` set to the parent issue.
  - Set dependency relationships with `blocks` or `blockedBy` on the sub-issues, not
    just prose.
- If using the `linear` skill's generic MCP instructions instead, map to the equivalent
  issue creation and update fields.

### 4. Verify and report

- After creation, read or use the tool result to confirm identifiers and relationships.
- If parent and sub-issues were created, verify every child has the correct `parentId`,
  and every dependency relationship was set with `blocks` or `blockedBy`.
- Report created issue identifiers and titles, any parent-child or dependency structure,
  and the main assumptions or open questions left in the tickets.

## Quality Bar

- Create the real Linear record unless blocked by missing access, missing required
  team or project information, or an exact duplicate.
- Preserve the user's exact constraints more than polished abstraction.
- Distinguish discovered facts from assumptions.
- Keep parent issues outcome-focused and sub-issues delivery-focused.
