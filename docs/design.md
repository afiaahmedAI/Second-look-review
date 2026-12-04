# Design

The protocol, phase by phase, and why each phase is shaped the way it is.

The one-line summary: **the session that wrote the code is allowed to dispatch, merge and sort. It is not
allowed to judge.** Everything below follows from that.

## The skill is an orchestrator

`skills/full-review/SKILL.md` is ~150 lines and contains no standards at all. It holds the procedure:
seven phases, a dispatch routing table, an error table. The judging happens in six subagents, each with its
own rubric file and its own model tier.

That shape is mandated by [ADR-001](decisions/adr-001-review-judgment-in-isolated-contexts.md), and the skill
says so in its own text: *a single-session implementation of this skill is non-compliant.* It is written that
way on purpose, the most likely way for this design to decay is for someone to "simplify" it into one inline
pass that reads identically and finds nothing.

## Phase 1: Establish the diff

Resolve the base branch (`$REVIEW_BASE`, else the remote's default branch, else `origin/main`), fetch it,
**check the exit status**, then collect committed and uncommitted changes together and dedupe.

The fetch is the protocol's only hard gate, for the reason given in
[failure-handling.md](failure-handling.md#2-the-hard-gate-a-wrong-input-is-worse-than-an-error): a stale ref
resolves, so the failure mode is a wrong file set that looks like a clean review.

Non-reviewable files are dropped: images, lockfiles, generated sources, fixtures. Over 30 files, it warns and
asks, because a review that large is usually a sign the branch should be split, and because fanning out across
it costs real money.

## Phase 2: Deterministic gates, inline

Comment-noise guard, config guard, then the project's own `review-gates.sh`.

These run in the orchestrating session deliberately. They carry no authorship bias (a formatter cannot be talked out of its verdict) so the usual reason to isolate a step does not apply, and running them inline
means their output is available to the report immediately and cheaply.

They enter the report as facts. They are not sent to an agent for adjudication, and a red gate does not block
the fan-out.

## Phase 3: Fan out

Dispatch concurrently, one task per batch, batched **by review cost rather than file count**, one 800-line
service and twelve 5-line config edits are not equal work.

Two mechanics matter:

**The diff goes as a file path, never pasted into the prompt.** Each batch is written to a scratch directory
outside the repo and the agent is told to read it in full and not to widen or regenerate it. The diff
therefore never enters the orchestrator's context, so the protocol's cost is flat in diff size. This is also
what makes it safe to dispatch six agents: the orchestrator holds file lists, not code.

**No narrative travels with the diff.** The agent is never told why the change was made. That is the whole
point, the narrative is the thing that makes the authoring context read its own decisions as settled.

Routing is conditional, and the instruction on ties is explicit: *when in doubt about a conditional agent,
dispatch it. A specialist returning "no findings" is cheap; the defect class it owns is not.*

| Agent | Dispatched when | Model |
| --- | --- | --- |
| `reviewer` | always | cheap |
| `comment-reviewer` | any comment line added or edited | cheap |
| `test-reviewer` | any test changed, or any behavior changed | cheap |
| `security-reviewer` | auth, tokens, credentials, egress, permissions | expensive |
| `migration-reviewer` | anything under a migrations directory | expensive |
| `domain-reviewer` | if the repo defines one | expensive |

Model tier tracks stakes, not difficulty. Grading comments is a cheap-model job; judging whether a migration
is safe against a rolling deploy is not.

## Phase 4: Consolidate

Merge, dedupe across agents, sort CRITICAL first, then HIGH, then MEDIUM, then LOW.

**No re-judging.** Each finding already survived refutation inside its reviewer's fresh context. The
orchestrator has been reasoning about the change and is the wrong place to decide what counts as a false
positive. Contradicting findings both surface, with the conflict noted.

This is the constraint most likely to feel wrong in practice, and the one most worth keeping. The moment the
orchestrator is allowed to filter, the fresh contexts become decorative.

## Phase 5: Present

Files reviewed, then gate results, then severity table, then prioritized checklist, then detailed findings, each with
`file:line`, the verbatim quote, the standard violated, and the fix.

Findings relocate by the **quote**, never the line number, because a concurrent edit shifts lines. The quote
doubles as the reader's fastest check that a finding is about real code.

Without `-y`, the run stops here. Nothing has been written.

## Phase 6: Apply, only under `-y`

Eligible findings (CRITICAL, HIGH, or `mechanical: true`) go to `fix-applier` in file-disjoint batches.

`fix-applier` is a separate role with **no review authority**: it does not judge findings, does not look for
more problems, does not improve code it was not sent to change, and may not weaken a test or add a
suppression to make something pass. Mixing reviewing and applying produces an agent that fixes what it feels
like, and the diff it leaves cannot be traced to a decision.

Gates re-run afterwards. A failure reverts that one fix and excludes it from the commit.

## Phase 7: Commit, only if something was applied

Branch first if on the base branch. Stage **only the files this run touched**, a tree carrying unrelated
work in progress is not the review's to commit. Then the closing outcome table, with disjoint rows.

## The guard that keeps this from rotting

All of the above is prose in Markdown files. There is no compiler.

`scripts/check-review-config.sh` is the substitute. It fails on:

- an agent whose frontmatter `name` does not match its filename, dispatch is by name, so this is a silent
  "agent not found";
- a skill dispatching an agent that does not exist;
- an agent that no skill references: dead config, or a dispatch someone forgot to wire;
- a rule file that nothing links from the root guide, a rubric nothing loads;
- a rule file with no `paths` globs, and with `--strict-globs`, a glob matching no tracked file.

`--strict-globs` is opt-in because this repo carries configuration and no source code, so a language glob
has nothing to match here. Turn it on in a repo with source: there, a glob matching nothing means a rule is
scoped to a path that no longer exists, and the rule has quietly stopped applying to anything.

Every one of those failures is invisible at runtime: the review still runs and still produces a confident
report, with one fewer reviewer in it. That is why the guard exists, and why it runs as one of the review's
own Phase 2 gates.
