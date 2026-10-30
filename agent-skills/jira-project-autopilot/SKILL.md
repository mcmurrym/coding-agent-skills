---
name: jira-project-autopilot
description: "Take a Jira project, epic, sprint, fix version, or JQL query and work through all its issues autonomously in rank and priority order. For each issue: implement with unit tests, commit, self-review, create PR, auto-merge, transition to Done. Stops only when human action is needed (API keys, external service config, etc)."
requires:
  - autonomous-issue-loop
  - jira
---

# Jira Project Autopilot

Autonomously work through a set of Jira issues. Implement, test, review, PR, merge, repeat.

The per-issue delivery engine is `autonomous-issue-loop`. This skill owns scope
resolution, queue ordering, and Jira status transitions.

## Input

A scope, plus optional stop conditions. Jira has no single "project milestone" concept,
so accept any of:

| Input | Resolved via |
|---|---|
| Project key (`PROJ`) | `project = PROJ` |
| Project URL | Parse the key from the URL |
| Epic key (`PROJ-100`) | `parent = PROJ-100` |
| Sprint name | `sprint = "Sprint 14"` |
| Fix version | `fixVersion = "2.1.0"` |
| Raw JQL | Used directly |

**Examples:**
- `PROJ`
- `PROJ-100 stop after PROJ-118`
- `project = PROJ AND component = "Mobile" stop after sprint 14`

**Stop conditions (optional, parsed from the user's message):**
- **`stop after <issue-key>`** — complete issues up to and including that key, then stop.
- **`stop after epic <key>`** — complete all issues under that epic, then stop.
- **`stop after sprint <name>`** — complete all issues in that sprint, then stop.
- **No stop condition** — work through everything until done or blocked.

## Workflow

### Phase 1: Initialize

1. Derive `cloudId` from the site hostname, or `getAccessibleAtlassianResources`.
2. Build the scope JQL from the input, and always exclude finished work:

   ```
   <scope> AND statusCategory != Done ORDER BY Rank ASC
   ```

   Use `statusCategory != Done` rather than naming statuses — it correctly excludes
   both completed and cancelled issues regardless of workspace naming.

3. Fetch with `searchJiraIssuesUsingJql`, requesting
   `["summary", "status", "issuetype", "priority", "parent", "subtasks"]`.
   Paginate until all issues are fetched.

4. Build the **work queue**:
   - **Rank order first.** `ORDER BY Rank ASC` returns the team's curated backlog order
     and is the closest Jira equivalent to milestone sequencing. Trust it when present.
   - **Epic grouping.** If issues span multiple epics, group by epic and keep epics in
     the rank order of their first issue, so related work lands together.
   - **Priority within group** as a tiebreaker.
   - **Unblocked first.** Check `issuelinks` for blocking relationships and push blocked
     issues after their blockers.
   - **Created date** as the final tiebreaker.

5. Skip sub-tasks whose parent is also in the queue — they will be handled as part of
   the parent's work rather than as separate branches.

6. Print a summary table and begin immediately:

```
## Scope: <description>
## Issues: <count> remaining

| # | Issue | Epic | Priority | Status |
|---|-------|------|----------|--------|
| 1 | PROJ-101 Initialize project scaffolding | PROJ-100 | P1 | To Do |
| 2 | PROJ-102 Define data schema | PROJ-100 | P1 | To Do |

Starting work on issue #1...
```

### Phase 2: Issue Loop

For each issue in the queue:

1. **Transition to In Progress.**
   - Call `getTransitionsForJiraIssue`, filter to `isAvailable: true`.
   - Prefer the transition named exactly `In Progress`; otherwise the first with
     `to.statusCategory.key == "indeterminate"`, naming which one you chose.
   - Call `transitionJiraIssue`.

2. **Derive the branch name** as `<ISSUE-KEY>-<slug>` from the summary, so Jira's
   development panel links the branch back to the issue.

3. **Invoke `autonomous-issue-loop`** with the issue, the branch name, and the base
   branch. It handles blocker detection, worktree, platform tooling, implementation,
   tests, validation, commit, self-review, PR, and merge.

4. **Transition to Done** when the loop returns successfully.
   - Call `getTransitionsForJiraIssue` again — availability changes with issue state.
   - Prefer a transition named `Done`, `Closed`, or `Resolved`.
   - **Never select purely by `statusCategory.key == "done"`.** Cancelled, Won't Do,
     Rejected, and Duplicate all carry that same category key, so a category-only match
     can silently cancel completed work. Exclude those names explicitly.
   - If no clearly-completing transition is available, stop and ask rather than guessing.

5. **Print a progress update:**
   ```
   ## Completed: <key> — <summary>
   ## Progress: <completed>/<total> issues done
   ## Next: <next-key> — <next-summary>
   ```

6. **Check the stop condition.** If met, go to Phase 3. Otherwise continue.

If `autonomous-issue-loop` pauses for a human-needed blocker, leave the issue In
Progress, report it, and wait for the user to say "continue".

### Phase 3: Completion

```
## Project Autopilot Complete

| Status | Count |
|--------|-------|
| Completed | N |
| Skipped (human needed) | N |
| Failed | N |

### Completed Issues
- PROJ-101: Initialize project scaffolding (PR #1)
- PROJ-102: Define data schema (PR #2)

### Pending (human action needed)
- PROJ-110: Implement payment webhook — needs webhook secret configured
```

## Guardrails

- Inherit every guardrail from `autonomous-issue-loop`.
- Never select a Done transition by status category alone.
- Re-fetch transitions before each transition call; availability is conditional.
- If the scope JQL returns nothing, report the query rather than silently finishing.
