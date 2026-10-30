---
name: create-jira-issue
description: Research, shape, and create Jira issues from rough feature, bug, or planning prompts. Use when the user invokes /create-jira-issue or asks to create a Jira issue after doing repository/backlog research, deciding whether the work is one issue or a parent with sub-tasks, preserving concrete requirements, and setting blocking relationships.
requires:
  - issue-shaping
  - jira
---

# Create Jira Issue

## Overview

Turn a rough product prompt into real Jira issue records. Shaping is handled by
`issue-shaping`; this skill owns the Jira-specific creation.

## Workflow

### 1. Shape the issue

Invoke `issue-shaping`. It will research the repository, search the backlog for
duplicates, decide single issue versus parent with children, and draft the body.

For the duplicate search, use `searchJiraIssuesUsingJql` with text matching on the main
nouns, for example:

```
project = PROJ AND text ~ "invoice preview" AND statusCategory != Done
```

If `issue-shaping` reports an exact duplicate, stop and recommend updating it.

### 2. Resolve the target project and issue type

- Derive `cloudId` from the site hostname, or from `getAccessibleAtlassianResources`.
- Confirm the project key. Use `getVisibleJiraProjects` if the user did not supply one.
- Call `getJiraProjectIssueTypesMetadata` for the project.

**Do not hardcode issue type names.** Workspaces rename them freely — `User Story`
instead of `Story`, `Defect` or `Sighting` instead of `Bug`, and custom tiers above
Epic. Select by `hierarchyLevel` and the `subtask` flag, using the name only as a hint:

| Need | Select |
|---|---|
| Standard work item | `hierarchyLevel: 0`, `subtask: false` |
| Child of a work item | `subtask: true` (`hierarchyLevel: -1`) |
| Epic | `hierarchyLevel: 1` |

If several types match, prefer a name matching the work (defect for bugs, story for
features) and state the choice.

### 3. Check required fields

Call `getJiraIssueTypeMetaWithFields` for the chosen project and issue type. Jira
projects commonly require fields that other trackers do not — components, fix versions,
team, or custom selects. Gather these before attempting the create, rather than
discovering them through a rejection.

If a required field has no safe default and the user did not supply it, ask.

### 4. Resolve people

Assignees and reporters are account ids, not names. Call `lookupJiraAccountId` with the
name or email, then set the `assignee` field to the returned `accountId`.

### 5. Create the issue(s)

Use `createJiraIssue` with at least `cloudId`, `projectKey`, `issueTypeName`, and
`summary`.

- Pass the body as `description`. Jira stores rich text as ADF; call
  `getContentFormatGuide` if you need the exact accepted shape for structured content.
- For a parent with children: create the parent first, then create each child with
  `parent` set to the parent's key. Children must use a `subtask: true` issue type.
- Apply `labels`, `priority`, `components`, and `assignee` when known.

### 6. Set relationships

Jira expresses dependencies as issue links, created separately from the issue itself.

- Call `getIssueLinkTypes` to find the workspace's link type names. These vary —
  `Blocks`, `Dependency`, and custom types are all common.
- Call `createIssueLink` for each relationship, with `inwardIssue`, `outwardIssue`, and
  the chosen `type`.
- Parent-child nesting (`parent` on create) is separate from blocking links. Set both
  when both apply.

### 7. Verify and report

- Re-read each created issue to confirm its key, type, parent, and links.
- Verify every child has the correct `parent`, and every dependency link was created.
- Report created issue keys and titles, the parent-child and dependency structure, and
  the main assumptions or open questions left in the tickets.

## Quality Bar

- Create the real Jira record unless blocked by missing access, missing required field
  values, or an exact duplicate.
- Preserve the user's exact constraints more than polished abstraction.
- Distinguish discovered facts from assumptions.
- Keep parent issues outcome-focused and children delivery-focused.
