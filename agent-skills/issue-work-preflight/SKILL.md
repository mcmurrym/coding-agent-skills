---
name: issue-work-preflight
description: Run a depth gate before writing code for a tracked issue — invariants, data-access semantics, failure handling, and reviewer-risk checks — then emit a structured preflight block with a go/ask decision. Use after issue context is loaded and the repository has been researched, and before implementation begins. Tracker-agnostic; works with Linear, Jira, GitHub Issues, or a plain written requirement.
---

# Issue Work Preflight

## Overview

A structured gate between research and implementation. It forces the questions that
reviewers ask later, while changing the answer is still cheap.

Run this **even for small tickets**. Keep it concise, but explicit. For work that
genuinely is small, compress the whole gate to 3-7 bullets total rather than skipping it.

This skill is tracker-agnostic. It assumes issue context and repository research are
already loaded, and it does not read or write the tracker itself.

## Inputs

- The issue's goal, acceptance criteria, and constraints.
- Repository research: the files, modules, queries, and tests the work touches.
- Any assumptions carried forward from ambiguous requirements.

## Workflow

### 1. Invariants checklist

For the planned changes, state:

- **Ownership and access boundaries** — org, tenant, portal, role, hidden visibility.
- **Cardinality and uniqueness** — one-to-one versus one-to-many expectations.
- **State and status semantics** — including fallback behavior and intermediate states
  such as "in review".
- **Null and unconfigured behavior** — what happens when the value was never set.

### 2. Data-access checklist

For **every** changed query or list endpoint:

- Caller intent and expected production volume. Trace the real production caller, not
  the test.
- Tenant and business filters, plus deterministic ordering.
- Pagination or cursor behavior, or an explicit bounded-complete-read justification.
- Cardinality and empty-result behavior.

Do not use an arbitrary row cap (for example, `100`) as a substitute for pagination or a
business rule. Do not read all rows unless the bounded dataset and the complete-read
requirement are both explicit.

### 3. Failure-handling checklist

For **every** changed external, asynchronous, or multi-step path:

- Essential failure modes: invalid input or missing prerequisite data; dependency,
  network, timeout, or invalid response; partial completion.
- The customer-safe UI or API response. No raw exception reaches the user.
- Retry policy — automatic, manual, or none — and who owns it.
- Propagation to the error-capture boundary.
- Atomicity and compensation when earlier steps must be undone after a later failure.

### 4. Reviewer-risk checklist

Confirm each item is either covered by code or intentionally deferred:

- Missing negative-path tests.
- Index exists but no logical uniqueness guard.
- Ambiguous status mapping that can mislead the UI.
- Cross-entity mismatch — a record exists but belongs to a different parent or org.
- Arbitrary query limit, missing pagination, or an unscoped full-table read.
- Swallowed dependency failure, raw exception exposure, or incomplete compensation
  after partial failure.

### 5. Acceptance-to-validation map

- Map each acceptance criterion to at least one validation step.
- Include at least one regression test for the most likely refactor break.
- Include focused tests for query boundaries (filters, pagination, ordering, empty
  results) and failure paths (safe response, error propagation, retry, compensation).
- Do not invent error tests for paths that cannot fail in the changed scope. State why
  they are not applicable instead.

### 6. Decide go or ask

- If any high-risk item is unclear, the decision is `ask`. Stop and ask before
  implementation.
- Otherwise the decision is `go`.
- Treat `go` as permission to proceed directly into code, not as a stopping point. Do
  not wait for further confirmation after emitting a `go`.

### 7. Emit the preflight block

Print the template below before writing code.

## Required Output Template

```md
**Preflight**
- `Issue`: <key + title>
- `Scope`: <what is in / out>
- `Files`: <likely files to touch>
- `Assumptions`: <explicit assumptions or "none">

**Invariants**
- `Access/ownership`: <checks>
- `Cardinality`: <one-to-one / one-to-many expectation>
- `Status semantics`: <state mapping + fallback behavior>
- `Null/unconfigured`: <intended behavior>

**Data Access**
- `Query intent/volume`: <caller need + expected scale>
- `Scope/order`: <tenant/business filters + deterministic ordering>
- `Result strategy`: <cursor/page | aggregate/existence check | bounded complete read + reason>
- `Empty result`: <intended behavior>

**Failure Handling**
- `Essential failures`: <missing data/input, dependency/timeout/invalid response, partial completion>
- `Customer-safe response`: <UI/API behavior; no raw exception>
- `Capture/retry`: <what is thrown/reported; automatic/manual/none + reason>
- `Atomicity/compensation`: <transaction/undo plan or not needed + reason>

**Reviewer-Risk Checklist**
- `Negative-path tests`: <planned test names>
- `Uniqueness guard`: <needed / not needed + reason>
- `Cross-entity mismatch`: <checked path(s)>
- `Potentially misleading status`: <decision + reason>
- `Query safety`: <pagination/filtering/bounded-read decision + planned test>
- `Failure safety`: <safe response, capture, retry/compensation decision + planned test>

**Acceptance -> Validation Map**
- `<criterion 1>` -> `<validation step>`
- `<criterion 2>` -> `<validation step>`

**Go/No-Go**
- `Decision`: <go | ask>
- `Open question(s)`: <none or list>
```

## Notes

- Treat data access and failure behavior as product behavior. Choose query scope,
  pagination, retry, and rollback based on how customers and production volume will
  actually use the feature, not on what makes a local test pass.
- Emitting this block is not the end of the task. Unless the user asked only for
  kickoff or planning, continue into implementation on a `go`.
