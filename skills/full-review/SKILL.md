---
name: full-review
description: "Thorough review of the current branch's changes before opening a PR. Fans the diff out to parallel reviewer agents in
  fresh contexts, consolidates findings by severity, and optionally applies them. Trigger phrases: 'review my changes',
  'full review', 'review before PR', 'check my code'."
argument-hint: "[path] [-y]"
---

# Full Review

Line-by-line review of everything this branch changes, against the repo's written standards.

## Why this is an orchestrator and not an inline pass

Judgment about already-written work runs in a **fresh context that has never seen the authoring session**. A review run
inside the session that produced the code finds almost nothing: that context has already justified every choice to
itself, so it reads its own decisions as settled. See
[ADR-001](../../docs/decisions/adr-001-review-judgment-in-isolated-contexts.md).

Two consequences bind this skill:

1. Every judgment step runs in a fresh context. A single-session implementation of this skill is non-compliant.
2. This session does **mechanical work only**: dispatch, merge, dedupe, sort, present. It must not re-judge or cull
   what those contexts return.

**Deterministic tools are exempt and run inline here.** A linter, a type checker, a test run, or a guard script computes
a fixed result from the artifact; the authoring context cannot rationalize a number it did not produce. Calling the
analyzer is not judgment. Deciding its verdict does not count is.

## Flags

| Flag | Behavior                                                                                                                                             |
| ---- | ----------------------------------------------------------------------------------------------------------------------------------------------------- |
| `-y` | After presenting, apply every **eligible** finding, validate, and commit. Eligible = CRITICAL or HIGH, **or** any severity marked `mechanical: true`. |

Without `-y`, nothing is written. `[path]` narrows the review to a subtree.

## Phase 1: Establish the diff

Resolve the base branch once, in this order: `$REVIEW_BASE` if set, else the remote's default branch
(`git symbolic-ref refs/remotes/origin/HEAD`), else `origin/main`. Then fetch it:

```bash
git fetch origin "${REVIEW_BASE_BRANCH}" --quiet
```

**This fetch is a hard gate.** Run it as its own command and check its exit status. A stale base ref from an earlier day
still resolves, so a failed fetch does not produce an error. It produces a **wrong** changed-file set, and an
under-review reads exactly like a clean one. On non-zero exit, stop and say the review did not run. Never fall back to
the cached ref.

Then collect committed and uncommitted changes, merge and dedupe:

```bash
git diff --name-only "$REVIEW_BASE"...HEAD
git diff --name-only HEAD
```

Drop non-reviewable files: images, lockfiles, generated sources, and anything under a fixtures or snapshots directory.
If nothing remains, say so and stop. If more than 30 files remain, warn and ask whether to proceed or narrow, skip that
question under `-y`.

## Phase 2: Run the deterministic gates inline

These are not judgment and do not need a fresh context. Run them now, in this session, and carry their output into
the report as facts rather than findings:

```bash
[ -f scripts/check-comment-noise.sh ] && bash scripts/check-comment-noise.sh "$REVIEW_BASE"
[ -f scripts/check-review-config.sh ] && bash scripts/check-review-config.sh
```

Those two ship with the kit. A project that installed it as a plugin rather than copying the files in
will not have them; skip each one that is absent rather than reporting a failure.

Then the project's own gates, if the repo defines them:

```bash
[ -x .claude/review-gates.sh ] && .claude/review-gates.sh $CHANGED_FILES
```

`review-gates.sh` is where a repo declares its lint, format and type-check commands; it receives the changed files and
is expected to run only what they touch. If it does not exist, say so once in the report, a review with no
deterministic floor is weaker, and the reader should know.

A failure here is a fact about the change, not an opinion. Do not send it to a reviewer for adjudication, and do not let
a red gate stop the fan-out, the agents are reviewing the same diff either way.

## Phase 3: Fan out, in fresh contexts

Dispatch **concurrently**, one Task per batch, each handed its own slice of the diff. Batch by review cost, not file
count: one 800-line service and twelve 5-line config edits are not equal work.

Give each agent its slice as a file, never pasted into the prompt. Write it with
`git diff "$(git merge-base "$REVIEW_BASE" HEAD)" -- <batch paths> > "$REVIEW_DIR/<batch>.diff"`, which covers
committed and uncommitted changes together. `REVIEW_DIR` is a new directory from `mktemp -d`, and never inside the
repository. Remove it after Phase 4. Pass the path, telling the agent to read it in full and not regenerate or widen
it. The diff then never passes through this session's context, however large the diff is. Never give an agent
instructions to reconstruct the diff, and never any narrative about why the change was made.

Route by what actually changed:

| Agent                | Dispatch when                                                                                                                 |
| -------------------- | ----------------------------------------------------------------------------------------------------------------------------- |
| `reviewer`           | Always. Batch across all changed files.                                                                                       |
| `comment-reviewer`   | The diff adds or edits any comment line.                                                                                      |
| `test-reviewer`      | Any test changed, **or** any behavior changed, it also hunts untested new branches.                                          |
| `security-reviewer`  | Paths touching auth, tokens, sessions, credentials, secrets, egress, permissions, or any new outbound HTTP call.              |
| `migration-reviewer` | Anything under a database migrations directory.                                                                               |
| `domain-reviewer`    | Only if this repo has defined one. See `.claude/templates/domain-reviewer.md`.                                          |

When in doubt about a conditional agent, dispatch it. A specialist returning "no findings" is cheap; the defect class it
owns is not.

## Phase 4: Consolidate

Merge every finding into one list, dedupe findings reported by more than one agent, and sort CRITICAL first, then HIGH, then MEDIUM, then
LOW.

**Do not re-judge or discard anything here.** Each finding already survived refutation inside its reviewer's fresh
context. This session has been reasoning about the change, so it is precisely the wrong place to decide what counts as a
false positive. The single exception: if two findings directly contradict each other, surface both and note the conflict
rather than silently dropping one.

## Phase 5: Present

1. Files reviewed, count and list
2. Deterministic gate results from Phase 2, one line each
3. Findings summary (a severity count table 4. Roadmap) a prioritized checklist grouped Must Fix / Should Fix / Consider / Minor
5. Detailed findings, each with `file:line`, the verbatim quote, the standard violated, and the suggested fix

Relocate a finding by its quoted anchor, never by the line number. If there are no findings, report a clean review. Stop
here unless `-y`.

## Phase 6: Apply (only with `-y`)

Group eligible findings into **file-disjoint** batches and dispatch `fix-applier` (never a general-purpose agent) one
per batch. A finding with no quoted anchor is reported `skipped`, never applied against a possibly-stale line.

When the appliers return, re-run Phase 2's deterministic gates plus the affected tests. If a gate or test fails, revert
only the failing fix and exclude it from the commit.

## Phase 7: Commit (only with `-y`, only if anything was applied)

Branch first if on the base branch. Stage only the files this run touched, a tree carrying unrelated work in progress
is not yours to commit. Follow `.claude/rules/commit-conventions.md` for the subject and trailers.

Report a final table: fixed by severity, mechanical fixes applied, skipped (no anchor or ambiguous), reverted (gate
failure), and reported-only. Rows are disjoint, a CRITICAL that was also mechanical counts once, under its severity.

## Error handling

| Error                      | Action                                                                                  |
| -------------------------- | --------------------------------------------------------------------------------------- |
| `git fetch` fails          | Stop. Say the base ref is stale and the review did not run. Never diff a cached ref     |
| No changed files           | Say so and stop                                                                         |
| A reviewer agent fails     | Report which files went unreviewed, continue with the rest                              |
| `review-gates.sh` missing  | Note it in the report; continue                                                         |
| More than 30 files         | Warn and ask, unless `-y`                                                               |
