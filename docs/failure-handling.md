# What happens when the model returns something wrong

Every reviewer in this kit is a language model, so none of them is trusted. The protocol assumes wrong output
and contains it. This document is the complete account: how output is validated, what retries, what gets
logged, and what a human sees.

## 1. The things that are not judged at all

The first defence is to take as much as possible out of the model's hands.

Linters, formatters, type checkers, test runs and guard scripts run **inline in the orchestrating session**,
in Phase 2, before any agent is dispatched. Their output enters the report as **facts**, not as findings to
adjudicate. They are never sent to a reviewer for an opinion.

The reason is the same one that puts the reviewers in fresh contexts, pointed the other way: a deterministic
tool computes a fixed result from the artifact, so the authoring context cannot rationalize a number it did
not produce. Running it inline costs nothing in bias.

> Calling the analyzer is not judgment. Deciding that its verdict does not count is.

A red gate does **not** stop the fan-out. The agents are reviewing the same diff either way, and a review
withheld because the formatter is unhappy is a review that never happens.

Your project declares these in `.claude/review-gates.sh`. If it does not exist, the report says so once, a
review with no deterministic floor is a weaker review and the reader should know that.

## 2. The hard gate: a wrong input is worse than an error

```bash
git fetch origin "$REVIEW_BASE_BRANCH" --quiet
```

This runs as its own command and its exit status is checked. On non-zero exit the run **stops** and reports
that the review did not run.

This is the most important five lines in the protocol, and it is not about the network. A stale base ref from
an earlier day still resolves. So a failed fetch does not produce an error. It produces the **wrong
changed-file set**, and a review of three files instead of thirty reads exactly like a clean review of
thirty. The output is indistinguishable from success.

There is no fallback to the cached ref. A review that cannot establish what changed does not degrade
gracefully; it lies.

The general principle, worth porting to any agent pipeline: **find the inputs whose silent corruption is
indistinguishable from success, and make those the only hard gates.** Everything else can degrade.

## 3. Retries: deliberately absent

| Situation | Response |
| --- | --- |
| A reviewer agent fails or times out | Report **which files went unreviewed**, continue with the rest |
| A gate command fails | Record it as a fact, continue |
| `review-gates.sh` missing | Note it in the report, continue |
| Base ref cannot be fetched | Stop the run |
| An applier cannot locate its anchor | Report `skipped`, do not guess |
| An applier's fix fails a gate | Revert **that fix only**, continue with the others |

Nothing is re-rolled hoping for a better answer. A second sample from the same model on the same input is not
a correction, it is a different draw from the same distribution, and the operator cannot tell which draw they
are reading.

The one thing that is "retried" is narrow and bounded: a fix whose anchor cannot be found is skipped, and
surfaced to the human, who can re-run after the tree settles.

**Partial coverage is reported, never hidden.** This is the rule that makes the absence of retries safe: an
incomplete review that announces which files it did not reach is useful. One that quietly covers less than it
claims is worse than no review.

## 4. False positives are filtered inside the reviewer

Each reviewer must try to **refute its own finding** against the surrounding code before reporting it: look
for the guard, the caller, or the type that already prevents the failure, and drop the finding if one exists.

The orchestrator may **not** cull findings it disagrees with. It has been reasoning about this change, which
makes it the worst available judge of what counts as a false positive, the same bias that makes inline
review useless, reappearing at the consolidation step.

If two findings directly contradict each other, both surface with the conflict noted. The human arbitrates.

This is a real cost: some noise reaches the report that a smart filter would have removed. Accepted, because
the filter cannot be trusted to remove only noise.

## 5. Applying a fix: anchored, narrow, individually reversible

Writing to the tree happens only under `-y`, and only for eligible findings (CRITICAL, HIGH, or any severity
marked `mechanical: true`).

- **Anchored by quote, not by line number.** Every finding carries a verbatim quote of the offending line, and
  the applier locates by that quote. Line numbers drift the moment a concurrent batch edits a file.
- **No anchor, no fix.** If the quote is not in the file, the finding is reported `skipped, anchor not
  found`. A misapplied edit in the wrong place costs far more than a skipped finding.
- **File-disjoint batches.** Two appliers never hold the same file.
- **The applier has no review authority.** It does not judge whether a finding is correct, does not look for
  additional problems, and does not improve code it was not sent to change.
- **It may not weaken a test, loosen an assertion, delete a case, or add a lint suppression** to make
  something pass. If a fix cannot be made without one of those, it is reported `skipped` with the reason.
- **Gates re-run afterwards.** A failure reverts **that one fix**, leaves the others, and excludes it from the
  commit as `reverted` with the failure output attached.
- **Ambiguity is a skip, not a guess.** If a finding's fix is a direction that two reasonable implementations
  would read differently, it is reported `skipped` with the ambiguity stated.

## 6. What gets logged

- **The diff slices.** Each agent's batch is written to a file in a scratch directory outside the repository,
  and the agent is given the path. The diff never passes through the orchestrator's context, which is also
  why the protocol costs the same on an 8,000-line branch as on an 80-line one. The directory is removed after
  consolidation.
- **Gate results**, one line each, carried into the report verbatim.
- **Per-finding provenance**: which agent reported it, `file:line`, the verbatim quote, the standard named.
- **A closing table** under `-y`: fixed by severity, mechanical fixes applied, skipped (no anchor or
  ambiguous), reverted (gate failure), and reported-only. Rows are disjoint, so the numbers add up, a
  CRITICAL that was also mechanical is counted once, under its severity.

That last table is the audit trail. "Twelve findings, nine applied" is not an outcome; "nine applied, one
skipped for a missing anchor, two reverted by the test suite" is.

## 7. What a human sees

**Nothing is written without `-y`.** The default run is read-only.

The report, in order:

1. **Files reviewed**, count and list, so under-coverage is visible immediately
2. **Gate results** from Phase 2, one line each
3. **Findings summary** (a severity count table 4. **Roadmap**) a checklist grouped Must Fix / Should Fix / Consider / Minor
5. **Detailed findings**, each with `file:line`, the **verbatim quote**, the standard violated, and the fix

Two properties of that output matter more than its shape:

- **Every finding is anchored in a quote from the diff.** The reader can confirm the finding is about real
  code without opening the file, which is the fastest way to spot a hallucinated finding.
- **Every finding names a standard or a concrete failure.** "This could be cleaner" is not a finding. The
  rubric is a file in the repo the reader can go read and disagree with.

And the explicit non-claim: a clean review is reported as a clean review. An agent is told, in as many words,
not to manufacture findings to look thorough.

## Summary table

| Concern | Mechanism |
| --- | --- |
| Validation | Deterministic gates inline, treated as fact; never adjudicated by an agent |
| Hard stop | `git fetch` exit status, a stale base ref produces a wrong review that looks clean |
| Retries | None. Failures are reported as unreviewed coverage, never re-rolled |
| False positives | Refuted inside the reviewer; the orchestrator may not cull |
| Writes | Only under `-y`; anchored by verbatim quote; no anchor means skipped |
| Reversibility | Gates re-run; a failure reverts that one fix and excludes it from the commit |
| Logging | Slices to scratch files; gate lines; per-finding provenance; a disjoint outcome table |
| Human | Read-only by default; severity table, prioritized checklist, quote + rule per finding |
