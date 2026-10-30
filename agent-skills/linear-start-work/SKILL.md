---
name: linear-start-work
description: Start and carry out coding work from a Linear issue link or key by loading full issue context (including comments, attachments, linked Linear documents/notes, parent issue, and child sub-issues), researching the codebase, creating a branch when appropriate, moving the issue to In Progress, then implementing and validating the issue unless blocked by a real open question. Use when a user says “start work”, “spin up a branch”, or provides a Linear issue to begin coding.
requires:
  - issue-work-preflight
  - linear
  - linked-doc-resolution
---

# Linear Start Work

## Workflow

Follow this sequence every time.

### 1. Resolve the issue

- Accept a Linear issue URL or key.
- Use the `linear` skill or Linear MCP to fetch the issue with full details, including
  relations.
- If the issue has a parent, read the parent issue context before branch creation
  (title, goal, acceptance criteria, constraints, open questions, and links) so the
  implementation is aligned with parent intent.
- List all comments and explicitly enumerate sub-issues (children) in a list.
- If attachments exist, load them when possible.

### 2. Resolve linked documentation

Invoke `linked-doc-resolution`. Collect candidate URLs from the documents returned in
the issue payload, and from Linear document URLs found in the issue description or
comments.

Also list comments on each linked document when the Linear tooling supports it, and
summarize any substantive document comments alongside the document.

Treat linked documents as required context, not optional references. If a document
cannot be fetched, carry it forward as an explicit blocker or stated assumption.

### 3. Summarize context

- Build a brief, actionable summary: title, goal, acceptance criteria, relevant links,
  and risks.
- If a parent issue is present, include a short parent context section (scope,
  dependencies, constraints).
- Include a linked documents section with each document title, URL when available, and
  the implementation-relevant decisions or constraints from its body.
- Summarize anything large in 1-3 bullets.

### 4. Research the implementation

- Inspect the repository to locate relevant code paths, configs, and tests tied to the
  issue.
- Identify what must change to satisfy acceptance criteria, including edge cases and
  dependencies.
- For every new or changed data read, trace the real production caller and volume.
- For every new or changed external, asynchronous, or multi-step operation, identify the
  essential failure modes.
- Produce a concrete work plan with:
  - files and components likely to be modified,
  - implementation steps,
  - test and validation steps.
- If requirements are ambiguous, call out assumptions and open questions before
  implementation.

### 5. Run the depth gate

Invoke `issue-work-preflight` and emit its output block before writing code. Do this
even for small tickets; for small work, compress the gate to 3-7 bullets total.

If the gate returns `ask`, stop. If it returns `go`, continue directly into
implementation without waiting for further confirmation.

### 6. Create and push the branch (unless the user opts out)

**Skip this step** if the user says “no branch”, “stay on current branch”, “don’t switch
branches”, or similar. In that case, proceed directly to step 8.

- Prefer the issue’s provided `branchName` or `branch` field when present.
- Otherwise derive a slug from the issue title: lowercase, hyphenated, remove punctuation.

```bash
branch="<issue-branch-or-slug>"
git checkout -b "$branch" || git checkout "$branch"
git push -u origin "$branch"
```

If the remote branch already exists:

```bash
git fetch origin "$branch":"$branch"
git checkout "$branch"
```

### 7. Move the issue to In Progress

- Use Linear statuses from the issue’s team.
- Prefer status type `started` or the name “In Progress”.
- Update the issue to that status after the branch is created (or after research if the
  branch was skipped).

### 8. Implement and validate the issue

- Make the smallest implementation that satisfies the acceptance criteria and preserves
  the existing contracts identified in preflight.
- Add or update focused tests for the acceptance-to-validation map, including the
  planned regression test.
- Implement the chosen query semantics rather than relying on default limits. Handle the
  essential failures identified in preflight: preserve error capture, return a
  customer-safe response, and apply retries or compensation only where the plan calls
  for them.
- Run the planned validation steps. If validation is too expensive or blocked, run the
  strongest targeted checks available and state the remaining risk.
- Stop before coding only when requirements, ownership, production safety, or high-risk
  behavior is genuinely unclear.

## Notes

- If any required data is missing (team, status, branch name), infer safely and note the
  assumption.
- Keep the context summary concise and skimmable.
- Keep the research output specific enough to implement without re-discovery.
- Treat data access and failure behavior as product behavior. Select query scope,
  pagination, retry, and rollback based on how customers and production volume will
  actually use the feature, not merely on what makes a local test pass.
- Do not treat branch creation, status updates, or preflight output as the end of the
  task unless the user explicitly asked only for kickoff/setup.
