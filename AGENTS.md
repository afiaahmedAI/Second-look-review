# second-look-review

This repository **is** the review kit. There is no application code here; the artifact is the
configuration under `.claude/` plus the guard scripts under `scripts/`.

## Coding standards (`.claude/rules/`)

Path-scoped rule files, loaded on demand rather than every session. Read the one that covers what you
are touching; reviewer subagents read them in full.

| File                                                               | Covers                                                          |
| ------------------------------------------------------------------ | --------------------------------------------------------------- |
| [`comments.md`](.claude/rules/comments.md)                         | Do not write comments; the few permitted forms and their limits |
| [`tests.md`](.claude/rules/tests.md)                               | What earns a test; the hard isolation constraints               |
| [`rust.md`](.claude/rules/rust.md)                                 | Example language file, structure, errors, escape hatches       |
| [`review-cues.md`](.claude/rules/review-cues.md)                   | Defect classes a general read of the diff misses                |
| [`commit-conventions.md`](.claude/rules/commit-conventions.md)     | Subjects, scopes, and what `!` costs pre-1.0                    |
| [`docs-confidentiality.md`](.claude/rules/docs-confidentiality.md) | Never put private info in a public docs corpus                  |

Every rule file must be linked from this table. `scripts/check-review-config.sh` fails on one that
is not, an unlinked rule file is a rubric nothing loads.

## Review workflow

`/full-review` is the entry point. It fans the branch diff out to the agents in `agents/`,
each in a fresh context, then consolidates. See
[`docs/design.md`](docs/design.md) for the protocol and
[`docs/decisions/adr-001-review-judgment-in-isolated-contexts.md`](docs/decisions/adr-001-review-judgment-in-isolated-contexts.md)
for why it is an orchestrator rather than an inline pass.

## Before committing a change to this repo

```bash
./scripts/check-review-config.sh          # config consistency
./scripts/check-comment-noise.sh          # the comment rule, on added lines
```
