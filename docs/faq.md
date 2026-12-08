# Frequently asked questions

## Does `/full-review` change my files?

Not unless you pass `-y`. Without it the run is a read-only review: it reports and writes nothing. With
`-y`, a separate applier agent makes the eligible fixes, the gates run again, and a fix that breaks a gate
is reverted on its own.

## Why not just ask the session that wrote the code to review it?

That context has already justified each of its own choices, so it recalls them as settled instead of
re-examining them. The reasoning, the alternatives and the consequences are in
[the decision record](decisions/adr-001-review-judgment-in-isolated-contexts.md).

## What happens if `git fetch` fails?

The run stops. A stale base ref still resolves, so using it would not error: it would produce the wrong
set of changed files, and an under-review reads exactly like a clean one. The run never falls back to the
cached ref.

## What if a reviewer agent dies partway?

Its files are reported as unreviewed and the run continues. Nothing is retried in the hope of a better
answer. See [failure handling](failure-handling.md).

## Can the orchestrating session drop a finding it disagrees with?

No. It is the context that just reasoned about the change, which makes it the worst judge of what counts as
a false positive. Reviewers filter their own false positives before reporting. When two findings
contradict, both are shown and the conflict is noted.

## Do I have to write rule files first?

No. A rule file that does not exist is skipped, and the review falls back to a general one. The rubrics are
where the value builds up over time, so `review-cues.md` is the file worth editing first.

## What if my project has no `.claude/review-gates.sh`?

The review still runs, and the report says once that no gates were declared.

## How do I add my own reviewer?

Follow [writing a reviewer](writing-a-reviewer.md), and run `./scripts/check-review-config.sh` afterwards to
confirm a skill actually dispatches it.
