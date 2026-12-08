# Second Look Review

A Claude Code plugin that gives your branch a second look before the pull request. The review is done
by agents that never saw the session in which the code was written.

```
/full-review              # review the branch, report, write nothing
/full-review -y           # review, then apply the eligible findings and commit
/full-review src/api      # narrow the review to a subtree
```

## How a review runs

Run `/full-review` on a branch and it works through seven phases:

1. **Establishes the diff.** Fetches your base branch, checks that the fetch succeeded, then collects
   committed and uncommitted changes together and drops the files nobody reviews (images, lockfiles,
   generated sources, fixtures).
2. **Runs your deterministic gates.** Your linters, formatters, type checks and tests run first, in the
   main session. Their output enters the report as fact, never as something an agent gets to argue with.
3. **Fans the diff out.** Up to six reviewer subagents start in parallel, each in a **fresh context
   window**, each handed one slice of the diff as a file and the rubric for it. A general reviewer always
   runs; specialists are dispatched by what changed (a migration, a test, a comment, anything touching
   credentials).
4. **Consolidates.** Merges, dedupes across agents, sorts by severity. It does not re-judge the findings.
5. **Reports.** Files reviewed, gate results, a severity table, a Must Fix / Should Fix / Consider
   checklist, then every finding with `file:line`, the offending line quoted verbatim, the standard it
   violates, and the fix.
6. **Applies, only if you passed `-y`.** A separate applier agent makes the edits, anchored to the quoted
   line rather than a line number. Gates re-run; a failure reverts that one fix.
7. **Commits, only if something was applied.** Staging only the files the run touched.

Without `-y` nothing is written. It is a read-only review by default.

## The reasoning behind it

A review pass that runs inside the conversation that produced the code finds almost nothing.

That context has already justified every choice to itself. Ask it to review its own diff and it does not
re-examine the decisions, it recalls them as settled, so the pass reads as thorough while checking almost
nothing. This is structural, not a matter of instruction. "Now review your work critically" does not fix
it, because the bias is in the context rather than in the prompt.

Clearing the context removes the bias but throws away the working state you are mid-task on, so it cannot
be the routine path. So judgment runs in subagents with fresh context windows instead. Each one receives
the diff and the rubric, and never the story of why the code was written. The orchestrating session is
demoted to mechanical work: dispatch, merge, dedupe, sort, present.

Full reasoning, alternatives considered, and consequences:
[ADR-001](docs/decisions/adr-001-review-judgment-in-isolated-contexts.md).

## Install

Four ways, depending on who should get it and who should own the files.

| Way | Who it suits | Files live in | Updates |
| --- | --- | --- | --- |
| [1. Plugin from a git host](#1-install-as-a-plugin-recommended) | you, on every repo | plugin cache | `claude plugin update` |
| [2. Declared in settings](#2-declare-it-in-settingsjson-team-wide) | a whole team or repo | plugin cache | on the next session |
| [3. Sibling clone and copy in](#3-sibling-clone-and-copy-the-files-in) | one repo you want to customize | your repo, committed | you edit them |
| [4. Load a local directory](#4-load-a-local-directory-development) | trying it out, or hacking on it | wherever you cloned | instant, on reload |

### 1. Install as a plugin (recommended)

Register this repository as a marketplace, then install the plugin from it. Works in your shell or inside
a session.

```bash
# from a GitHub repository
claude plugin marketplace add afiaahmedAI/Second-look-review
claude plugin install second-look-review@second-look-review

# or from any git URL, on any host
claude plugin marketplace add https://git.example.com/second-look-review.git
claude plugin install second-look-review@second-look-review
```

Inside a session, the same thing:

```
/plugin marketplace add afiaahmedAI/Second-look-review
/plugin install second-look-review@second-look-review
```

Confirm it loaded:

```bash
claude plugin details second-look-review     # Component inventory: Skills (1), Agents (6)
```

### 2. Declare it in settings.json (team-wide)

Put the marketplace in a settings file instead of asking everyone to run commands. In a project's
`.claude/settings.json` it reaches everyone who clones the repo; in `~/.claude/settings.json` it reaches
every project you work on.

```json
{
  "extraKnownMarketplaces": {
    "second-look-review": {
      "source": {
        "source": "github",
        "repo": "afiaahmedAI/Second-look-review"
      }
    }
  },
  "enabledPlugins": {
    "second-look-review@second-look-review": true
  }
}
```

Three details that are easy to get wrong:

- `extraKnownMarketplaces` is an **object keyed by marketplace name**, not an array. The key must match the
  `name` field in that marketplace's `.claude-plugin/marketplace.json`, which is not necessarily the
  repository name. For this repo the name is `second-look-review`.
- The source object nests a second `source` key, which names the type. `repo` takes `owner/repo`
  together in one string.
- An `enabledPlugins` key is `<plugin-name>@<marketplace-name>`, so the plugin loads without anyone
  opening the `/plugin` panel.

For a host other than GitHub, let the CLI write the entry rather than hand-writing one:

```bash
claude plugin marketplace add https://git.example.com/second-look-review.git
```

It resolves the source, names the marketplace from its manifest, and records it in your user settings in
the shape that version of Claude Code expects. `claude plugin marketplace list` then shows it.

Both keys are read from any settings scope, so a project file, a user file and a managed file can each
contribute.

### 3. Sibling clone and copy the files in

Take this route when you want the skill, the agents and the rubrics **committed in your own repo**, so
your team can read and edit them in review like any other file. Clone beside your project and run the
installer:

```bash
cd ~/code
git clone <repo-url> second-look-review     # now a sibling of your project
./second-look-review/scripts/install.sh ./my-project
```

It copies `.claude/` and `scripts/` in without overwriting anything you already have, and prints what it
skipped. Two flags:

```bash
./second-look-review/scripts/install.sh ./my-project --rules-only   # just the rubrics and guards
./second-look-review/scripts/install.sh ./my-project --force        # overwrite existing files
```

`--rules-only` is the companion to install path 1 or 2: the plugin brings the skill and the agents, and
this brings your repo its own copy of the rubrics they read.

### 4. Load a local directory (development)

No install, no marketplace. Point a session at a clone:

```bash
git clone <repo-url>
claude --plugin-dir ./second-look-review
```

Edits take effect at the next session start, or on `/reload-plugins` inside a session. This is the loop
to use while you are writing your own reviewers.

## What you need to set up before the first run

The plugin works out of the box, but two things make the difference between a generic review and one that
knows your codebase. Neither is specific to any language or project type.

**1. Your deterministic gates (strongly recommended).** Phase 2 looks for `.claude/review-gates.sh` in
your project and runs it with the changed files. That is where your real lint, format and type-check
commands go. Without it the review still runs, and says once in the report that the project declared no
gates.

```bash
cp .claude/review-gates.example.sh .claude/review-gates.sh
chmod +x .claude/review-gates.sh
# then edit it: the example has blocks for TypeScript, Rust and Python to copy from
```

Put only commands that compute a fixed result from the tree in there. Anything needing judgment belongs
in a rule file instead.

**2. Your rubrics (optional, and where the value compounds).** The reviewers read `.claude/rules/*.md` in
your project. A rule file you do not have is simply skipped, so the review degrades to a general one
rather than failing. The starter set here is meant to be edited:

| File | What to do with it |
| --- | --- |
| `review-cues.md` | **The one worth your time.** Delete the cues that do not apply and write your own, one per defect class that keeps recurring in your codebase. |
| `rust.md` | An example language file. Replace it with one for your language, or delete it. |
| `tests.md` | Edit to match how your project actually tests. |
| `comments.md` | A strict no-comments policy. Keep, soften, or delete, but read it before deciding. |
| `commit-conventions.md`, `docs-confidentiality.md` | Adjust or drop. |

Then link every rule file from your root `CLAUDE.md` or `AGENTS.md` and run the config guard:

```bash
./scripts/check-review-config.sh
```

It fails on a rule file nothing links, an agent no skill dispatches, and a dispatch to an agent that does
not exist. All three are invisible at runtime: the review still produces a confident report, with one
fewer reviewer in it.

Requires Claude Code with subagent support. No other dependencies, everything is Markdown and bash.

## Structure

```
second-look-review/
|-- .claude-plugin/
|   |-- plugin.json                   plugin manifest: points at the skill and the six agents
|   `-- marketplace.json              lets this repo serve as its own marketplace
|-- skills/full-review/SKILL.md       the 7-phase protocol, procedure only
|-- agents/                           5 reviewers + 1 applier, own rubric and model tier each
|   |-- reviewer.md                   general; routes each file to the standards that govern it
|   |-- test-reviewer.md              grades changed tests, hunts changed behavior with no test
|   |-- comment-reviewer.md           judges only comments, against one rule file
|   |-- security-reviewer.md          credential handling, authorization, secret exposure
|   |-- migration-reviewer.md         rolling-deploy safety, locking, reversibility
|   `-- fix-applier.md                applies decided findings, carries no review authority
|-- .claude/
|   |-- templates/domain-reviewer.md  scaffold for your own highest-cost defect class
|   |-- rules/                        the rubrics, read by the subagents and not by the orchestrator
|   |   |-- comments.md               when a comment is allowed to exist
|   |   |-- tests.md                  what earns a test, and the isolation constraints
|   |   |-- rust.md                   example language rule file, replace with yours
|   |   |-- review-cues.md            defect classes a general read of a diff misses
|   |   |-- commit-conventions.md     subjects, scopes, breaking changes
|   |   `-- docs-confidentiality.md   what must never enter a public docs corpus
|   `-- review-gates.example.sh       your project's deterministic gates, copy and edit
|-- scripts/
|   |-- check-comment-noise.sh        deterministic gate: comment violations in added lines
|   |-- check-comment-noise_test.sh   its paired test
|   |-- check-review-config.sh        guard: no dangling dispatch, orphan agent, or unlinked rule
|   |-- check-review-config_test.sh   its paired test
|   |-- install.sh                    copy the kit into another repo, non-destructively
|   `-- install_test.sh               its paired test
|-- docs/
|   |-- design.md                     the protocol phase by phase, and why each phase is shaped so
|   |-- failure-handling.md           validation, retries, logging, what a human sees
|   |-- writing-a-reviewer.md         adding a reviewer, and wording a description that triggers
|   `-- decisions/adr-001-*.md        the isolated-context decision record
`-- AGENTS.md                         this repo's own root guide
```

`skills/` and `agents/` sit at the plugin-standard locations, which is where Claude Code scans for them.
Install path 3 maps them into `.claude/` in your project, because that is where a project keeps its own.
Everything under `.claude/` here is what a project needs a copy of: the rubrics, the gates example, and
the reviewer template.

Verify a clone:

```bash
claude plugin validate .                  # plugin and marketplace manifests
./scripts/check-review-config.sh          # config consistency
./scripts/check-review-config_test.sh     # the guard's own tests
./scripts/check-comment-noise_test.sh
```

Both guards ship with a paired test, because `tests.md` in this very kit says a guard script does. A kit
that breaks its own rules is not worth installing.

## How triggering works

The skill fires two ways, and the second is the one that took tuning.

```yaml
name: full-review
description: "Thorough review of the current branch's changes before opening a PR. Fans the diff out to
  parallel reviewer agents in fresh contexts, consolidates findings by severity, and optionally applies
  them. Trigger phrases: 'review my changes', 'full review', 'review before PR', 'check my code'."
argument-hint: "[path] [-y]"
```

You can always type `/full-review`. But a skill nobody remembers to invoke does not get used, so the
description ends with the phrases people **actually type**. Before those were in there it essentially
never fired on its own.

Two rules came out of that:

- **Describe the trigger, not just the capability.** The first sentence is for a human skimming a list of
  skills. The trigger phrases are for the model deciding whether this is the moment.
- **For a skill that over-fires, add the negative boundary.** A closing `Not for ...` sentence stops more
  false invocations than any amount of rewording the positive case.

The subagents are the mirror image. Each description ends with *"Dispatched by `/full-review`; not for
direct use."*, written to keep the model from picking a specialist up ad hoc, outside the protocol that
gives it its diff and its rubric.

## What stays in the skill, and what goes in a rule file

SKILL.md holds **only the procedure**: the seven phases, the dispatch routing table, the error table.
About 160 lines. The standards live in `.claude/rules/*.md` and are read by the reviewing subagents.

That split is not about token budget. It is the mechanism:

> A rubric that lives in the root instruction file is in every authoring context by construction, and
> therefore cannot be withheld from the reviewer.

The reviewer has to read the rubric in a context that never saw the code being written. So the rubrics
have to be *files a subagent loads*, not prose in `CLAUDE.md`. The orchestrator never loads them at all.
It is not the one judging.

The practical test for where a line goes: **if the orchestrator needs it to dispatch, it belongs in
SKILL.md; if a reviewer needs it to judge, it belongs in a rule file.**

## When the model is wrong

Every reviewer here is a language model, so none of them is trusted. The design assumes wrong output and
contains it. Full detail in [docs/failure-handling.md](docs/failure-handling.md); the shape:

| Concern | Mechanism |
| --- | --- |
| **Validation** | Linters, type checks and guard scripts run **inline, not in an agent**, and enter the report as facts. A deterministic tool carries no authorship bias: the authoring context cannot rationalize a number it did not produce. Calling the analyzer is not judgment; deciding its verdict does not count is. |
| **The hard gate** | `git fetch` runs as its own command and its exit status is checked. A stale base ref still resolves, so a failed fetch does not error, it produces the **wrong** changed-file set, and an under-review reads exactly like a clean one. Non-zero exit stops the run. It never falls back to the cached ref. |
| **Retries** | Deliberately absent. A reviewer that dies gets its files reported as unreviewed and the run continues. Nothing is re-rolled hoping for a better answer. |
| **False positives** | Filtered *inside* the reviewer, which must try to refute its own finding against the surrounding code before reporting. Never by the orchestrator second-guessing afterwards. |
| **Applying a fix** | Findings carry a verbatim quote and relocate by it, never by line number. No anchor means skipped, never applied to a possibly-stale line. Gates re-run after; a failure reverts **that one fix** and drops it from the commit. |
| **Logging** | Each diff slice written to a scratch file outside the repo, so it never passes through the orchestrator's context. Gate results one line each. A closing table of fixed-by-severity / skipped / reverted / reported-only, rows disjoint. |
| **What a human sees** | Nothing is written without `-y`. Default output: files reviewed, gate results, a severity count table, a Must Fix / Should Fix / Consider / Minor checklist, then every finding with `file:line`, the quoted line, the standard violated, and the fix. |

The constraint that does the most work is the smallest one: **the orchestrator may not cull findings it
disagrees with.** It is the context that just reasoned about the change, which makes it the worst
available judge of what counts as a false positive. If two findings contradict, both surface with the
conflict noted.

## Design notes worth stealing, even if you do not use this

- **One narrow agent per repeated job**, each with its own rubric and its own model tier by stakes. The
  cheap model grades comments; the expensive one reviews migrations and security. A single general
  reviewer under-catches the defect classes that require knowing where your codebase actually breaks.
- **Pass the diff as a file path, never pasted into the prompt.** The diff then never enters the
  orchestrator's context, so the protocol costs the same on an 8,000-line branch as on an 80-line one.
- **Separate the reviewer from the applier.** `fix-applier` has no review authority: it does not judge
  whether a finding is correct, does not look for more problems, and does not improve code it was not
  sent to change. Mixing the two roles produces an agent that fixes what it feels like.
- **Keep a config guard.** This whole kit is prose in Markdown files, with no compiler. Without a guard it
  rots silently, and the first symptom is a reviewer that never ran.

## License

MIT. See [LICENSE](LICENSE).
