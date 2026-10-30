---
name: linked-doc-resolution
description: Resolve documentation links found in issues, tickets, PRs, or code comments by routing each URL to whichever connected tool can actually reach that host, verifying the returned document matches the host that was requested, and recording unreachable links as explicit blockers instead of guessing. Use when loading context that references external docs such as Confluence, Notion, Google Docs, or SharePoint.
---

# Linked Doc Resolution

## Overview

Issues routinely link to documentation that holds the real requirements. Resolving those
links is a correctness problem, not a convenience: fetching the *wrong* document is worse
than fetching none, because the wrong document still reads like an answer.

Route by **host**, not by assuming which server is connected.

## Why host routing matters

The same product can live at different hosts reachable by different tools. A single
vendor's MCP server usually reaches only that vendor's cloud instance, while a
self-hosted or enterprise instance of the same product needs a different connection
entirely. A tool that cannot reach the requested host may still return a confident,
plausible, similarly-titled page from the instance it *can* reach.

Never present such a result as the linked document.

## Workflow

### 1. Collect candidate links

Gather documentation URLs from every place the context exposes them:

- The issue or ticket description.
- Comments on the issue.
- Structured link fields when the tracker has them (for example, Jira's
  `getJiraIssueRemoteIssueLinks`, or a Linear issue's attachments and documents).
- Linked parent or child issues, when their context is in scope.

Do not assume structured link fields are populated. Many workspaces put doc links
inline in description or comment text instead, so always scan the body text as well.

### 2. Route each URL by hostname

Take the hostname of each URL and find a connected tool that can reach **that host**:

| URL shape | Route to |
|---|---|
| `*.atlassian.net/wiki/*` | Atlassian Cloud Confluence (`getConfluencePage`) |
| Any other Confluence host | A separately connected Confluence MCP (self-hosted or Data Center) |
| `docs.google.com/*` | A connected Google Workspace tool |
| `*.notion.so/*` | A connected Notion tool |
| `*.sharepoint.com/*` | A connected SharePoint or Microsoft Graph tool |
| Anything else | A connected tool for that host, if one exists |

To find the tool, search available tool names for the product (`confluence`, `wiki`,
`notion`, `drive`, `sharepoint`), the same way other skills discover optional tooling.

If a workspace-specific routing or scope skill is available, follow it for host-to-server
mapping before falling back to tool-name discovery. Organizations that run a mix of
cloud and self-hosted instances usually document that mapping in one place.

### 3. Verify the result's host

**Check that the returned page's URL host matches the host you requested.** If it
differs, discard the result. It came from a different instance and is not the linked
document, however well the title matches.

Also discard a result when the tool returns a search hit rather than the specific page
that was linked.

### 4. Record what could not be resolved

When no connected tool can reach a host, record it as an explicit unresolved dependency:

- The full URL.
- The hostname.
- The kind of tool or connection that would be needed.

Do not infer the document's contents from its title or URL slug. Do not substitute a
similarly-named page from a reachable instance.

### 5. Report

For each resolved document, summarize in 1-3 bullets: the title, the URL, and the
decisions or constraints that bear on implementation.

For each unresolved document, decide whether it is:

- **A blocker** — the issue cannot be scoped or implemented without it. Stop and say so.
- **An explicit assumption** — the work can proceed, but the gap is stated up front and
  carried into the preflight assumptions.

Never silently proceed as though an unresolved link did not exist.

## Notes

- Treat linked documents as required context, not optional references.
- A link that 404s or returns a permission error is unresolved, not empty. Report the
  difference — a permission error usually means the document exists and matters.
- When a document is large, summarize rather than quoting it wholesale.
