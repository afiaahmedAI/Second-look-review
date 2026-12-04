# ADR-001: Review judgment runs in isolated subagent contexts

**Status**: Accepted
**Applies to**: `skills/full-review/`, `agents/`, and any future skill that judges
already-written work

## Context

A review pipeline is layered by cost of feedback: standards loaded as context while writing, deterministic
gates before commit, agentic review before the pull request, bot review and CI at the merge, and automated
application of the feedback. This ADR governs one property of the third and fifth layers.

A review pass that runs in the same conversation that produced the code surfaces very little. The authoring
context has already justified each choice to itself (the decision is not re-examined, it is recalled as settled) so the pass reads as thorough while checking almost nothing. The same failure applies to any
judgment made after authorship: whether a finding is real, whether a test earns its place, whether a comment
should exist, whether a divergence is acceptable.

Clearing the context removes the bias, but discards the working state the user is mid-task on, which is too
disruptive to be the routine path.

## Decision

**Post-authorship judgment executes in a subagent with a fresh context window, never inline in the session
that authored the change.**

- The subagent receives only the artifact under review (the diff, the file list) and the standards. Never
  the narrative of why the code was written.
- The orchestrating session is limited to mechanical work: dispatch, merge, dedupe, sort, present. It **must
  not re-judge or cull** the subagents' findings; doing so reintroduces exactly the bias the subagents exist
  to remove.
- False positives are filtered _inside_ the reviewing subagent, by having it attempt to refute its own
  finding against the surrounding code, not by the orchestrator second-guessing afterwards.
- One narrow agent per repeated job, each carrying its own rubric and its own model tier by stakes. A single
  general reviewer under-catches the defect classes that require knowing where this codebase actually breaks.

**Deterministic analyzers are out of scope and run inline.** A tool that computes a fixed result from the
artifact (a linter, a formatter check, a test run, a guard script) carries no authorship bias, because the
authoring context cannot rationalize a number it did not produce. Run those where the feedback is cheapest,
including inside a write-test-fix loop. Calling the analyzer is not judgment. Deciding that its verdict does
not count is.

## Consequences

- Judgment is unbiased by authorship without requiring a context clear or a new session.
- A skill that judges work must be written as an orchestrator that fans out. A single-session implementation
  of `/full-review` is non-compliant with this ADR, and should be rejected in review on that basis alone.
- Each reviewer needs its rubric written down and loadable, which is why `.claude/rules/` exists as files
  rather than as prose inside the root instruction file. A rubric that lives only in the root instruction
  file is in every authoring context by construction, and therefore cannot be withheld from the reviewer.
- Higher token cost and latency per run than an inline pass. Accepted: the alternative measurably does not
  work.

## Alternatives considered

- **Inline review with a "be objective" instruction.** The prior behavior. Under-catches, because the bias
  is structural rather than a matter of instruction.
- **Clearing the context, or a fresh session.** Effective, but discards in-flight context; too disruptive to
  be routine.
- **Relying on a PR review bot alone.** It reviews in a genuinely fresh context, but it fires after the PR
  exists, which is the more expensive moment, and where it is mention-triggered it is not guaranteed to run
  at all. Pre-PR review complements it rather than duplicating it.
- **A headless subprocess per reviewer.** A clunkier subagent with no advantage over an in-session task, and
  it complicates billing and credential paths.
