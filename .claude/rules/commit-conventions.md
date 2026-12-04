---
paths:
  - "**/*.md"
---

# Commit and PR conventions

## Format

```text
<type>(<scope>): <description> [TICKET-KEY]

[body]

[trailers]
```

The ticket key goes at the end. **Never prefix the subject with it**, changelog tooling parses the type as the
first token, so `[ABC-1234] fix(api): ...` is not a conventional commit and never reaches a changelog.
Squash-merge appends the PR number, never write it by hand.

## Types

| Type       | Use for                                            |
| ---------- | -------------------------------------------------- |
| `feat`     | New behavior a user or caller can observe         |
| `fix`      | Bug fix                                            |
| `refactor` | Change that alters neither behavior nor interface |
| `test`     | Adding or changing tests only                      |
| `docs`     | Documentation only                                 |
| `chore`    | Maintenance, dependency bumps, flag removal        |
| `infra`    | Infrastructure, cluster and registry changes       |
| `ci`       | Workflows, hooks, guard scripts                    |

Do not introduce a type outside this table.

## Scope

The component or area. Several may apply, `feat(api,ui):` is valid.

Scope is a label. Release tooling routes a commit to a package by the paths it touches, so an inaccurate scope
misleads readers without changing a version. Keep it accurate.

## Breaking changes

While a package is pre-1.0, a `!` suffix or a `BREAKING CHANGE:` footer is the only thing that moves the minor
version; `feat` and `fix` both move the patch.

Use `!` when a caller must change: a removed or renamed API field, a changed CLI flag, an environment variable
that stops being read, a migration that is not backward-compatible with the running server.

Deprecate before removing, never both in one change.

## Pull requests

- Squash merge only.
- Fill in the PR template. "Testing" means what you ran.
- Keep a removal, a refactor, and a feature in separate PRs.
