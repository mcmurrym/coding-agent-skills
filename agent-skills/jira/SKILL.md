---
name: jira
description: Manage issues, projects & workflows in Jira. Use when the user wants to read, create, update, transition, or search Jira issues via an Atlassian MCP server.
---

# Jira

## Overview

A structured workflow for managing Jira issues, projects, and workflows through an
Atlassian MCP server. It supports any AI coding agent that can connect to MCP servers.

**MCP Server URL:** `https://mcp.atlassian.com/v1/mcp` (Atlassian Rovo, Streamable HTTP)

Authentication is OAuth in the browser on first use.

## Prerequisites

- An Atlassian MCP server connected and authenticated.
- Access to the relevant Jira site, projects, and issue types.

## Setup

### Step 0: Connect an Atlassian MCP (if not already configured)

If any MCP call fails because no Atlassian server is connected, pause and help the user
set it up.

#### Claude Code (CLI)
```sh
claude mcp add --transport http atlassian https://mcp.atlassian.com/v1/mcp
```
Then run `/mcp` in a session to authenticate via OAuth.

#### Claude Desktop
- **Team & Enterprise (claude.ai):** Settings → Connectors → Add custom connector →
  Name: "Atlassian", URL: `https://mcp.atlassian.com/v1/mcp`
- **Free & Pro:** edit `~/Library/Application Support/Claude/claude_desktop_config.json`:
```json
{
  "mcpServers": {
    "atlassian": {
      "command": "npx",
      "args": ["-y", "mcp-remote", "https://mcp.atlassian.com/v1/mcp"]
    }
  }
}
```

#### Codex CLI
```sh
codex mcp add atlassian --url https://mcp.atlassian.com/v1/mcp
```
Enable remote MCP: set `[features] rmcp_client = true` in `config.toml` or run
`codex --enable rmcp_client`. Then authenticate with `codex mcp login atlassian`.

#### VS Code
Command palette → "MCP: Add Server" → Command (stdio) → enter:
`npx mcp-remote https://mcp.atlassian.com/v1/mcp`

#### Other Agents
Universal settings:
- **Command:** `npx`
- **Arguments:** `-y mcp-remote https://mcp.atlassian.com/v1/mcp`

After setup, the user may need to restart their agent or editor.

### Do not hardcode server prefixes

The same Atlassian service may be connected through different surfaces — a plugin, a
desktop connector, or a direct MCP entry — and each exposes the **same tools under
different fully-qualified names**. Refer to tools by their bare names (`getJiraIssue`,
`transitionJiraIssue`) and use whichever Atlassian server is connected.

If two Atlassian servers are connected at once, the tool list will contain duplicates.
They are usually the same upstream service; either will work, but say which one you used
if the result is surprising.

## Resolving `cloudId`

Nearly every tool requires `cloudId`. Resolve it in this order:

1. **From the issue URL.** Pass the site hostname directly — for example
   `yoursite.atlassian.net` — as `cloudId`. This works without an extra call.
2. **From `getAccessibleAtlassianResources`** when there is no URL to read it from. This
   lists accessible sites with their UUID `id` and `url`.

Do not hardcode a site UUID into the skill or into saved config. Derive it per request.

## Required Workflow

### Step 1: Clarify goal
Clarify the user's goal and scope. Confirm project, issue type, priority, labels,
sprint, and due dates as needed.

### Step 2: Plan
Select the workflow and identify the tools you need. Confirm required identifiers
(issue key, project key, `cloudId`) before calling tools.

### Step 3: Execute
- Read first (`getJiraIssue`, `searchJiraIssuesUsingJql`) to build context.
- Create or update next, with all required fields.
- For bulk operations, explain the grouping logic before applying changes.

### Step 4: Summarize
Summarize results, call out gaps or blockers, and propose next actions.

## Available Tools

### Issues
| Tool | Description | Key Parameters |
|------|-------------|----------------|
| `getJiraIssue` | Get issue details | `cloudId`, `issueIdOrKey`, `fields`, `responseContentFormat` |
| `createJiraIssue` | Create an issue | `cloudId`, `projectKey`, `issueTypeName`, `summary`, `description` |
| `editJiraIssue` | Update an issue | `cloudId`, `issueIdOrKey`, `fields` |
| `searchJiraIssuesUsingJql` | Search with JQL | `cloudId`, `jql`, `fields`, `maxResults` |
| `getTransitionsForJiraIssue` | List available transitions | `cloudId`, `issueIdOrKey` |
| `transitionJiraIssue` | Move an issue to a new status | `cloudId`, `issueIdOrKey`, `transition` |
| `addCommentToJiraIssue` | Add a comment | `cloudId`, `issueIdOrKey`, `commentBody` |
| `addWorklogToJiraIssue` | Log work | `cloudId`, `issueIdOrKey` |
| `getJiraIssueRemoteIssueLinks` | List remote links | `cloudId`, `issueIdOrKey` |
| `createIssueLink` | Link two issues | `cloudId`, `inwardIssue`, `outwardIssue`, `type` |
| `getIssueLinkTypes` | List link types | `cloudId` |

### Projects & Metadata
| Tool | Description | Key Parameters |
|------|-------------|----------------|
| `getVisibleJiraProjects` | List accessible projects | `cloudId`, `action` |
| `getJiraProjectIssueTypesMetadata` | List a project's issue types | `cloudId`, `projectIdOrKey` |
| `getJiraIssueTypeMetaWithFields` | Required fields for an issue type | `cloudId`, `projectIdOrKey`, `issueTypeId` |
| `lookupJiraAccountId` | Resolve a user to an accountId | `cloudId`, `searchString` |
| `atlassianUserInfo` | Current user | — |
| `getAccessibleAtlassianResources` | List sites and `cloudId`s | — |

## Jira-Specific Semantics

These differ meaningfully from other trackers. Getting them wrong causes silent,
plausible-looking errors.

### Status is a transition, not a field

You cannot set status directly. Call `getTransitionsForJiraIssue` first, pick a
transition, then call `transitionJiraIssue` with its id.

**Match on `to.statusCategory.key`, not on the transition name.** The three category
keys are stable across every workspace:

| `statusCategory.key` | Meaning |
|---|---|
| `new` | Not started |
| `indeterminate` | In flight |
| `done` | Terminal |

Three traps:

1. **Several transitions usually share `indeterminate`.** A workspace may expose
   In Progress, In Review, In Test, and more, all in that category. Prefer an exact
   name match for the status you want; fall back to the first `indeterminate` only when
   no name matches.
2. **Cancelled and Won't Do carry `statusCategory.key: "done"`.** Selecting "the first
   transition with category `done`" can cancel an issue instead of completing it.
   Always prefer a transition named `Done`, `Closed`, or `Resolved`, and explicitly
   exclude names matching cancelled, rejected, won't do, or duplicate.
3. **Filter on `isAvailable: true`.** Transitions can be listed but unavailable under
   the current conditions. A transition with `hasScreen: true` requires additional
   fields to be supplied.

### Issue type names are workspace-specific

Do not hardcode `Story`, `Bug`, or `Subtask`. Workspaces rename and replace these
freely — `User Story`, `Defect`, `Enhancement`, `Sighting`, and custom types are all
common. Fetch `getJiraProjectIssueTypesMetadata` and select by `hierarchyLevel` and the
`subtask` flag, treating the name as a hint only.

### Hierarchy is deeper than two levels, and varies

`hierarchyLevel` is the reliable signal:

| Level | Typical meaning |
|---|---|
| `-1` | Sub-task |
| `0` | Story, Task, Bug — the standard work item |
| `1` | Epic |
| `2`+ | Custom tiers above Epic (Advanced Roadmaps: initiatives, milestones, workplans) |

Do not assume the hierarchy stops at Epic. To gather ancestor context, walk the
`parent` field upward until an issue has no parent, rather than assuming a fixed depth.

Requesting `fields: ["parent"]` returns the immediate parent **fully nested** — summary,
status, priority, and issue type — so one level up costs no extra call. Each further
level does cost a call.

### Content format

Jira stores rich text as ADF (Atlassian Document Format, JSON), but the tools accept
`responseContentFormat`:

- `markdown` — simplified plain text. Prefer this for reading.
- `adf` — full programmatic fidelity. Needed when round-tripping structured content.

For writes, call `getContentFormatGuide` when you need the exact accepted shape.

### Assignees are account ids

There is no assign-by-name. Resolve with `lookupJiraAccountId` first, then set the
`assignee` field to the returned `accountId`.

### Search is JQL

`searchJiraIssuesUsingJql` takes a JQL string, for example:

```
project = PROJ AND statusCategory != Done ORDER BY priority DESC, created ASC
```

Prefer `statusCategory` over status names in JQL for the same reason as transitions.

## Confluence and other products

An Atlassian MCP server may expose Confluence tools alongside Jira. **Those tools reach
Atlassian Cloud Confluence only.** An organization running Confluence self-hosted (Data
Center / Server) needs a separate connection; the cloud tools cannot see that content
and may return unrelated cloud pages instead.

When resolving documentation linked from an issue, use `linked-doc-resolution`, which
routes each URL by hostname and verifies the result came from the host that was
requested.

## Practical Workflows

- **Bug Triage:** JQL for open defects by priority, rank by impact, transition top items.
- **Sprint Planning:** Query the backlog for a project, pick by priority, assign.
- **Status Updates:** Find issues with stale `updated` timestamps and comment with state.
- **Dependency Mapping:** Use `createIssueLink` and `getIssueLinkTypes` to express
  blocks and relates-to relationships.
- **Workload Balance:** Group active issues by assignee and suggest redistribution.

## Troubleshooting

- **Connection errors:** Clear cached auth with `rm -rf ~/.mcp-auth`, then retry.
- **Authentication:** Re-run OAuth, verify site permissions.
- **`cloudId` errors:** Try the site hostname first; fall back to
  `getAccessibleAtlassianResources`.
- **Transition rejected:** Re-fetch transitions — availability is conditional and
  changes with issue state. Check `hasScreen` for required fields.
- **Create rejected for missing fields:** Call `getJiraIssueTypeMetaWithFields` for the
  project and issue type to see what is required.
- **Duplicate tools:** More than one Atlassian server is connected. Either works.
