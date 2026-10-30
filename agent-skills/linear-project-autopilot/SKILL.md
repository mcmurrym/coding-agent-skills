---
name: linear-project-autopilot
description: "Take a Linear project URL, work through all issues autonomously in milestone/priority order. For each issue: implement with unit tests, commit, self-review, create PR, auto-merge, mark done. Stops only when human action is needed (API keys, external service config, etc)."
requires:
  - autonomous-issue-loop
  - linear
  - linear-start-work
---

# Linear Project Autopilot

Autonomously work through all issues in a Linear project. Implement, test, review, PR,
merge, repeat.

The per-issue delivery engine is `autonomous-issue-loop`. This skill owns project
resolution, queue ordering, and Linear status updates.

## Input

A Linear project URL, plus optional stop conditions.

**Examples:**
- `https://linear.app/teamname/project/project-slug-abc123/overview`
- `https://linear.app/teamname/project/project-slug-abc123 stop after milestone M2`
- `https://linear.app/teamname/project/project-slug-abc123 stop after MCM-148`

**Stop conditions (optional, parsed from the user's message):**
- **`stop after milestone <name>`** — Complete all issues in the named milestone (and
  earlier milestones), then stop. Match on milestone name prefix (e.g., "M2" matches
  "M2: Weather API").
- **`stop after <issue-key>`** — Complete issues up to and including the named issue,
  then stop.
- **No stop condition** — Work through all issues until done or blocked.

## Workflow

### Phase 1: Initialize

1. Extract the project slug from the URL (the segment after `/project/`, before any
   trailing path like `/overview`).
2. Fetch the project via Linear MCP: `get_project` with `includeMilestones: true`.
3. Fetch all project issues via Linear MCP: `list_issues` with the project ID,
   `limit: 250`.
4. If more than 250 issues, paginate with cursor until all are fetched.
5. Filter out issues with status type `completed` or `cancelled`.
6. Build the **work queue** — sort remaining issues by:
   - **Milestone order**: Parse milestone names for ordering (e.g., "M0: ..." before
     "M1: ..."). If milestones don't have numeric prefixes, use their position in the
     milestones array. Issues without milestones go last.
   - **Priority within milestone**: Urgent (1) > High (2) > Medium (3) > Low (4) >
     None (0).
   - **Unblocked first**: If issues have Linear blocking relations (`blockedBy`), push
     blocked issues after their blockers.
   - **Creation date** as final tiebreaker (oldest first).
7. Print a summary table and immediately begin working:

```
## Project: <name>
## Milestones: <count> | Issues: <count> remaining

| # | Issue | Milestone | Priority | Status |
|---|-------|-----------|----------|--------|
| 1 | MCM-140 Initialize Next.js + Convex project | M0 | Urgent | Backlog |
| 2 | MCM-141 Define Convex schema | M1 | Urgent | Backlog |
| ... | ... | ... | ... | ... |

Starting work on issue #1...
```

### Phase 2: Issue Loop

For each issue in the work queue:

1. **Start work on the issue.** Invoke `linear-start-work` with the issue URL or key.
   This fetches full issue context, creates a git branch, and moves the issue to
   In Progress.

2. **Invoke `autonomous-issue-loop`** with the issue, the branch name, and the base
   branch. It handles blocker detection, worktree, platform tooling, implementation,
   tests, validation, commit, self-review, PR, and merge.

3. **Move the Linear issue to Done** when the loop returns successfully.
   - Use `list_issue_statuses` to find the team's "Done" status (type: `completed`).
   - Update the issue status via `save_issue`.

4. **Print a progress update:**
   ```
   ## Completed: <identifier> — <title>
   ## Progress: <completed>/<total> issues done
   ## Next: <next-identifier> — <next-title>
   ```

5. **Check the stop condition.** If a stop condition was specified:
   - **`stop after milestone <name>`**: If the just-completed issue was the last issue
     in the target milestone, stop the loop and go to Phase 3.
   - **`stop after <issue-key>`**: If the just-completed issue matches the target key,
     stop the loop and go to Phase 3.

6. Continue to the next issue in the queue.

If `autonomous-issue-loop` pauses for a human-needed blocker, leave the issue In
Progress, report it, and wait for the user to say "continue".

### Phase 3: Completion

When all issues are processed (or all remaining issues are blocked on human actions),
print a final summary:

```
## Project Autopilot Complete

| Status | Count |
|--------|-------|
| Completed | N |
| Skipped (human needed) | N |
| Failed | N |

### Completed Issues
- MCM-140: Initialize Next.js + Convex project (PR #1)
- MCM-141: Define Convex schema (PR #2)
- ...

### Pending (human action needed)
- MCM-150: Implement Stripe webhook handler — needs Stripe webhook secret configured
- ...
```

## Guardrails

- Inherit every guardrail from `autonomous-issue-loop`.
- Never continue past a human-needed blocker — stop and wait.
- If an issue's description is empty or too vague to implement, stop and ask the user
  for clarification rather than guessing.
