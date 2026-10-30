---
name: autonomous-issue-loop
description: Deliver one tracked issue end to end without stopping — detect human-needed blockers, create an isolated worktree, detect platform tooling, implement with real tests, validate, commit, self-review, open a PR, and merge with bounded CI retries. Use as the per-issue engine inside an autopilot loop. Tracker-agnostic; the calling skill owns the work queue and status updates.
requires:
  - git-add-commit-push
  - make-pr
---

# Autonomous Issue Loop

## Overview

The delivery engine for one issue. A tracker-specific autopilot skill owns the queue,
the ordering, and the status transitions; this skill owns everything between "here is
the next issue" and "the change is merged".

Do **not** stop between steps unless a human-needed blocker is detected or a hard limit
is hit.

## Inputs

- One issue: key, title, description, and acceptance criteria.
- The branch name to use, if the caller or tracker supplies one.
- The repository's base branch.

## Workflow

### Step 1: Detect human-needed blockers before starting

Read the issue description carefully. If the issue requires ANY of these, stop
immediately and hand control back to the caller:

- Obtaining an API key or secret from an external service.
- Configuring a webhook, OAuth app, or integration in an external dashboard.
- Manual DNS, domain, or infrastructure setup.
- Purchasing or subscribing to a third-party service.
- Any action that requires logging into a service the agent cannot access.

When stopping, print:

```
## PAUSED — Human action needed

**Issue:** <identifier> — <title>
**What's needed:** <specific description of the manual action>
**Instructions:** Complete this step, then say "continue" to resume.
```

Then wait for the user to say "continue".

### Step 2: Create an isolated worktree

After the branch exists, create a worktree and work inside it:

```bash
git worktree add ".claude/worktrees/<branch-name>" <branch-name>
```

Change working directory to the worktree for all subsequent work on this issue.

### Step 3: Detect platform and tooling

On the first issue, inspect the project to understand what you are working with and
what quality tooling exists or needs to be set up.

| Signal files | Platform | Test framework | Type/compile check | Linter | Formatter |
|---|---|---|---|---|---|
| `package.json` | JS/TS (Node, Next.js, etc.) | vitest, jest, mocha | `tsc --noEmit` | eslint, biome | prettier, biome |
| `build.gradle.kts` / `pom.xml` | Kotlin/Java (JVM) | JUnit 5, kotest | `./gradlew compileKotlin` / `mvn compile` | ktlint, detekt | ktfmt, spotless |
| `Package.swift` / `*.xcodeproj` | Swift | XCTest, swift-testing | `swift build` | swiftlint | swift-format |
| `Cargo.toml` | Rust | built-in (`cargo test`) | `cargo check` | `cargo clippy` | `cargo fmt` |
| `pyproject.toml` / `setup.py` | Python | pytest | mypy, pyright | ruff, flake8 | ruff format, black |
| `go.mod` | Go | built-in (`go test`) | `go vet` | golangci-lint | `gofmt` |

For each quality dimension, check whether tooling exists. If not, set it up:

- **Testing** — every project needs a test framework. If none exists, install the
  idiomatic one for the platform.
- **Compilation and type checking** — if the language has a compile step or static type
  checker, ensure it runs cleanly.
- **Linting** — if no linter is configured, install the standard one with a minimal config.
- **Formatting** — if no formatter is configured, install the standard one.

Use whatever is already in the project. Do not replace existing tools — augment what is
missing. All tooling setup is part of the first issue's commit.

### Step 4: Implement with tests

1. **Implement the feature or fix** as described in the issue.

2. **Write unit tests that provide real value:**
   - Test actual behavior, not implementation details.
   - Cover edge cases and error paths.
   - Test the contract (inputs to outputs), not internals.
   - For API endpoints, test request validation, success responses, and error responses.
   - For data mutations, test state transitions.
   - Do NOT write tests that merely assert the code exists, or that mock everything away.

3. **Run all validation checks** using the commands appropriate to the detected platform:
   tests, compile or type check, lint with zero-warning tolerance, and format in check mode.

4. If any check fails, fix it:
   - Test failures become implementation fixes, not test edits — unless the test is wrong.
   - Type and compile errors become code fixes.
   - Lint errors prefer auto-fix, otherwise manual fixes.
   - Format errors auto-fix with the formatter.

   Loop until all checks pass.

### Step 5: Commit and push

Invoke `git-add-commit-push` to stage all changes, generate a commit message from the
diff, commit, and push.

### Step 6: Self-review

Review your own changes critically:

```bash
git diff <base-branch>...HEAD
```

Evaluate the diff for:

- **Bugs** — logic errors, off-by-one, null or undefined issues, race conditions.
- **Security** — injection, exposed secrets, missing auth checks.
- **Missing edge cases** — empty input, invalid input, concurrent access.
- **Code quality** — is this the simplest correct implementation?

If you find critical issues: fix them, re-run all validation checks, and invoke
`git-add-commit-push` again. Otherwise proceed.

### Step 7: Create the PR

Invoke `make-pr`. The PR description should reference the issue key.

### Step 8: Merge

```bash
gh pr merge <pr-number> --squash --delete-branch
```

If merge fails due to CI:

1. Check failures with `gh pr checks <pr-number>`.
2. Read the failure logs.
3. Fix the issue in the worktree.
4. Run all validation checks locally.
5. Commit, push, wait for CI.
6. Retry the merge.
7. **Maximum 3 CI-fix attempts.** After 3 failures, stop and report the CI issue.

If merge fails due to conflicts:

1. Attempt `git rebase <base-branch>`.
2. If the rebase succeeds, force-push and retry the merge.
3. If the rebase fails, stop and report the conflict.

### Step 9: Clean up

1. Change working directory back to the main repository.
2. Remove the worktree:
   ```bash
   git worktree remove ".claude/worktrees/<branch-name>"
   ```
3. Update the base branch:
   ```bash
   git checkout <base-branch>
   git pull origin <base-branch>
   ```
4. Hand back to the caller so it can mark the issue done in the tracker and advance
   the queue.

## Guardrails

- Never skip unit tests. Every issue gets tests.
- Never skip type checking, linting, or formatting if the project has them configured.
- Never merge if any validation check is failing.
- Never continue past a human-needed blocker — stop and wait.
- Never modify tests just to make them pass if the underlying code is wrong.
- The 3-attempt CI fix limit is absolute.
- If an issue's description is empty or too vague to implement, stop and ask rather
  than guessing.
