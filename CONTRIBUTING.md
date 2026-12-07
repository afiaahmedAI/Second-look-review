# Contributing

This repository is the review kit itself: Markdown configuration plus a few guard scripts. There is no
application code to build.

## Before you commit

```bash
./scripts/check-review-config.sh          # config consistency
./scripts/check-comment-noise.sh          # the comment rule, on added lines
./scripts/check-review-config_test.sh     # the guard's own tests
./scripts/check-comment-noise_test.sh
./scripts/install_test.sh                 # the installer's tests
```

## Ground rules

- **Link every rule file.** Each file in `.claude/rules/` must be linked from the table in `AGENTS.md`.
  The config guard fails on one that is not, because an unlinked rule is a rubric nothing loads.
- **Give a new guard script a paired test.** See [`tests.md`](.claude/rules/tests.md).
- **Do not write comments** beyond the permitted forms in [`comments.md`](.claude/rules/comments.md).
- **Follow the commit conventions** in [`commit-conventions.md`](.claude/rules/commit-conventions.md).

## Adding a reviewer

Start from [`.claude/templates/domain-reviewer.md`](.claude/templates/domain-reviewer.md) and read
[`docs/writing-a-reviewer.md`](docs/writing-a-reviewer.md). A reviewer that no skill dispatches is dead
configuration, and the guard says so.
