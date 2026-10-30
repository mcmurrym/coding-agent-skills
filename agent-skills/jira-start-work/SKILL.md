---
name: jira-start-work
description: Start and carry out coding work from a Jira issue link or key by loading full issue context (comments, remote links, linked documentation, the full ancestor chain, and sub-tasks), researching the codebase, creating a branch when appropriate, transitioning the issue to In Progress, then implementing and validating the issue unless blocked by a real open question. Use when a user says "start work", "spin up a branch", or provides a Jira issue to begin coding.
requires:
  - issue-work-preflight
  - jira
  - linked-doc-resolution
---

# Jira Start Work

## Workflow

Follow this sequence every time.

### 1. Resolve the issue

- Accept a Jira issue URL (`https://<site>.atlassian.net/browse/PROJ-123`) or a bare key.
- Derive `cloudId` from the URL hostname. See `jira` for resolution rules.
- Fetch the issue with `getJiraIssue`, requesting `responseContentFormat: "markdown"`
  and at least:

  ```
  fields: ["summary", "description", "status", "issuetype", "priority",
           "labels", "assignee", "parent", "subtasks", "comment"]
  ```

  Including `comment` returns comments in `fields.comment.comments` — no second call.

### 2. Walk the ancestor chain

Jira hierarchies are deeper than two levels and vary per workspace. Do not assume the
chain stops at Epic.

- `fields: ["parent"]` returns the immediate parent fully nested (summary, status,
  priority, issue type) at no extra cost.
- If that parent itself has a parent, fetch it, and continue upward until an issue has
  no parent.
- Record each ancestor's `issuetype.hierarchyLevel` so the summary describes real depth
  rather than guessing at names.

Read ancestor scope, goals, constraints, and open questions before branch creation, so
the implementation aligns with parent intent.

### 3. Enumerate children

- List `fields.subtasks` explicitly as a list.
- If the issue is itself a sub-task (`hierarchyLevel: -1`), say so — its siblings under
  the same parent are often relevant scope boundaries.

### 4. Resolve linked documentation

Invoke `linked-doc-resolution`. Collect candidate URLs from:

- The issue description and comments.
- `getJiraIssueRemoteIssueLinks`. Note that many workspaces leave this empty and put
  doc links inline in the description instead, so never rely on it alone.

Treat linked documents as required context. If a document cannot be reached, carry it
forward as an explicit blocker or stated assumption — never as if it did not exist.

### 5. Summarize context

Build a brief, actionable summary:

- Title, goal, acceptance criteria, relevant links, risks.
- An ancestor context section: scope, dependencies, constraints, with each level named.
- A linked documents section: title, URL, and implementation-relevant decisions.
- Sub-tasks as an explicit list.

Summarize anything large in 1-3 bullets.

### 6. Research the implementation

- Inspect the repository for code paths, configs, and tests tied to the issue.
- Identify what must change to satisfy acceptance criteria, including edge cases and
  dependencies.
- Produce a concrete work plan: files to modify, implementation steps, validation steps.
- If requirements are ambiguous, call out assumptions and open questions.

### 7. Run the depth gate

Invoke `issue-work-preflight` and emit its output block before writing code. Do this
even for small tickets.

If the gate returns `ask`, stop. If it returns `go`, continue directly into
implementation without waiting for further confirmation.

### 8. Create and push the branch (unless the user opts out)

**Skip this step** if the user says "no branch", "stay on current branch", or similar.

Jira has no branch-name field. Derive one as `<ISSUE-KEY>-<slug>`, where the slug is
the summary lowercased, hyphenated, and stripped of punctuation. This matches the
convention Jira's own development panel uses to link branches back to issues.

```bash
branch="<ISSUE-KEY>-<slug>"
git checkout -b "$branch" || git checkout "$branch"
git push -u origin "$branch"
```

If the remote branch already exists:

```bash
git fetch origin "$branch":"$branch"
git checkout "$branch"
```

### 9. Transition to In Progress

Status in Jira is a transition, not a field.

1. Call `getTransitionsForJiraIssue`.
2. Filter to `isAvailable: true`.
3. Prefer a transition whose name is exactly `In Progress`. Otherwise take the first
   whose `to.statusCategory.key` is `indeterminate` — but say which one you picked,
   since workspaces commonly expose several (In Review, In Test, and others).
4. Call `transitionJiraIssue` with that transition id.
5. If the transition has `hasScreen: true`, supply the required fields.

### 10. Implement and validate

- Make the smallest implementation that satisfies the acceptance criteria and preserves
  the contracts identified in preflight.
- Add or update focused tests for the acceptance-to-validation map, including the
  planned regression test.
- Implement the chosen query semantics rather than relying on default limits. Handle the
  failures identified in preflight.
- Run the planned validation steps. If validation is blocked or too expensive, run the
  strongest targeted checks available and state the remaining risk.
- Stop before coding only when requirements, ownership, production safety, or high-risk
  behavior is genuinely unclear.

## Notes

- If required data is missing (project, transition, branch name), infer safely and note
  the assumption.
- Keep the context summary concise and skimmable.
- Keep research specific enough to implement without re-discovery.
- Do not treat branch creation, the transition, or the preflight block as the end of the
  task unless the user asked only for kickoff.
