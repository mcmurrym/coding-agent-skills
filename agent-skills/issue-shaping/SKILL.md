---
name: issue-shaping
description: Turn a rough feature, bug, or planning prompt into a well-scoped issue draft — research the repo and backlog, check for duplicates, decide single issue versus parent with children, and write a body with concrete acceptance criteria. Use before creating a tracked issue. Tracker-agnostic; the calling skill performs the actual create.
---

# Issue Shaping

## Overview

Produce the content and structure of an issue, so that a tracker-specific skill only has
to perform the create call. This skill does the thinking: research, duplicate detection,
structure, and body.

This skill is tracker-agnostic. It does not create records.

## Workflow

### 1. Capture the request

- Treat the user's prompt as source requirements.
- Preserve concrete user language for product behavior, UI entry points, data contracts,
  workflow states, and "must not" constraints.
- If the user provided an explicit project, team, priority, labels, assignee, or due
  date, carry those through to the calling skill.
- Ask only when creating the issue would otherwise be materially wrong — for example, no
  plausible target project, or mutually exclusive requirements.

### 2. Research the repository

- Inspect the current repository before shaping the issue. Use `rg` first for named
  modules, functions, routes, schemas, jobs, tests, product copy, and related
  terminology from the prompt.
- Read the most relevant files enough to identify current behavior, ownership
  boundaries, and likely implementation areas.
- If the prompt references external docs, SDKs, APIs, CLIs, or cloud services, follow
  the workspace documentation policy for fetching current docs before relying on memory.
- Keep research proportional: gather enough evidence for a useful ticket, not a full
  implementation plan.

### 3. Search the backlog for duplicates and adjacency

- Search existing issues for the main nouns, module names, and user-facing concepts.
- If search or list tools are not currently exposed, use tool discovery for the tracker
  before skipping this step.
- If an existing issue is an exact duplicate, do not shape a new one. Summarize the
  match and recommend updating it instead.
- If related issues exist but this request is distinct, reference them in the new issue
  description or link them when appropriate.

### 4. Decide the structure

- Prefer **one issue** when the work has one coherent user-facing outcome and can be
  implemented and reviewed as a single feature.
- Create a **parent with children** only when there are genuinely separable
  deliverables, cross-team ownership, staged rollout gates, or dependencies that would
  make one issue too broad to execute.
- Do not split merely because the prompt is detailed. When the user says they think it
  is one issue, default to one unless research shows clear independent workstreams.
- For parent and child structures:
  - The parent is the product umbrella: final outcome, scope, and non-goals.
  - Children are siblings under that parent, each independently testable.
  - Express dependencies as real relationships in the tracker, not just prose.

Report the chosen structure explicitly so the calling skill knows how many records to
create and how to link them.

### 5. Draft the body

Use a title that names the product area and the outcome.

Include the sections that fit the work:

- `Context`
- `Problem`
- `Goal`
- `Proposed Scope`
- `Acceptance Criteria`
- `Implementation Notes`
- `Out of Scope`
- `Open Questions`
- `Research Notes`

Guidance:

- Acceptance criteria must be concrete and testable. Include negative criteria for "do
  not create or mutate data yet", permission boundaries, preview and confirmation flows,
  and state transitions when relevant.
- Implementation notes should reference discovered files, functions, schemas, routes,
  jobs, and tests, but should not over-prescribe code unless the existing code path
  makes it obvious.
- Capture unresolved ambiguity as open questions. Do not erase it by inventing certainty.

## Quality Bar

- Preserve the user's exact constraints more than polished abstraction. Product nuance
  is usually the point of the prompt.
- Distinguish discovered facts from assumptions.
- Avoid broad "investigate" issues when the prompt asks for a shippable feature. Include
  research notes inside the implementation issue instead.
- Keep parent issues outcome-focused and child issues delivery-focused.

## Output

Hand the calling skill:

- The chosen structure (single, or parent plus the list of children).
- For each record: title, body, and any carried-through field values.
- Any dependency relationships to set after creation.
- Duplicate findings, if the recommendation is to update rather than create.

## Example Shape

For a prompt like "turn `modules/payments/schedule/devBackfill:backfillPastPeriodScheduledPayments`
into a UX that previews a historical invoice before creating a payment":

- Research the referenced function, payment schedule states, invoice and payment
  creation flow, preview UI patterns, permission boundaries, and tests.
- Search the backlog for existing backfill, invoice preview, and scheduled payment
  issues.
- Usually shape one issue, if the flow can be delivered as one feature.
- Preserve requirements such as selecting a past collection period from a dropdown,
  generating a visual invoice preview before creating a payment, supporting schedule,
  complete, and processing structures, and allowing collect or approval-needed payment
  creation from the preview.
- If a split is justified, likely children would be data and preview generation, admin
  UX, and the collection or approval mutation — with UX blocked by preview generation,
  and mutation blocked by the preview contract.
