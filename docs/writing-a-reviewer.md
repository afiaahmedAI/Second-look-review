# Writing a reviewer, and wording a description that triggers

Two things in this kit take real effort to get right: the `description` fields, and the rubric a specialist
reviewer reads. Everything else is mechanical.

## Part 1: Wording a description

A skill's `description` is not documentation. It is the **only** thing the model sees when deciding whether
this is the moment to invoke it. Treat it as a routing key.

### Describe the trigger, not just the capability

The first sentence is for a human skimming a list of skills. The last clause is for the model:

```yaml
description: "Thorough review of the current branch's changes before opening a PR. Fans the diff out to
  parallel reviewer agents in fresh contexts, consolidates findings by severity, and optionally applies
  them. Trigger phrases: 'review my changes', 'full review', 'review before PR', 'check my code'."
```

Those four phrases are the phrases people actually type. Before they were in the description, the skill
essentially never fired on its own and everyone had to remember the slash command, which meant it got used
on the days someone remembered, which is not a process.

Harvest the phrases rather than inventing them. The ones that work are the ones already in your team's chat
history.

### Add the negative boundary when it over-fires

A skill that fires too often is fixed faster by saying what it is **not** for than by rewording the positive
case:

```yaml
description: "... Use when the user asks how much a skill helps, whether a change made the agent better
  or worse, to write eval tasks, or to see an experiment's results. Not for reviewing, testing or grading
  code."
```

That final sentence does more work than any amount of tuning the preceding list.

### For a subagent, write the description to keep it from being picked up

Subagent descriptions are the mirror image of skill descriptions. Every one in this kit ends the same way:

```yaml
description: "Grades changed tests and finds untested changed behavior, against .claude/rules/tests.md.
  Dispatched by /full-review; not for direct use."
```

A specialist invoked outside the protocol arrives without its diff slice and without the instruction to read
its rubric in full. It will produce something. That is the problem. The description's job is to make the
orchestrator the only route in.

### The checklist

- Does it contain the words a person would type?
- Would a reader know when *not* to use it?
- If it should only ever run inside another skill, does it say so?
- Is the first sentence a capability, so a human skimming a list can tell what it is?

## Part 2: Writing a specialist reviewer

Add one when you can name a defect class that a general reviewer **reliably** misses. That is the whole test.
If a careful reader with no special knowledge would catch it, it belongs in a language rule file, not in a new
agent.

Start from `.claude/templates/domain-reviewer.md`, and save the new agent into `agents/`.

### Give it one job, and say what it is not

> You judge comments, and nothing else. Ignore the code's correctness, another reviewer owns that.

An agent with two jobs does the easier one. The sentence that denies it the other jobs is load-bearing.

### Make the rubric a file it reads, not prose in the prompt

> Read `.claude/rules/tests.md` in full before you start. It is the rubric, and it is deliberately kept out
> of the context of whoever wrote the comments you are judging.

This is not about token budget. A rubric that lives in the root instruction file is in every authoring
context by construction, and therefore **cannot be withheld from the reviewer**. Files can be withheld.
Prompts in the orchestrator cannot.

### Write failure modes, not rules

A rule tells the reviewer what to forbid. A failure mode tells it what the bug looks like, which is what
lets it recognize the next variation, including the one you did not anticipate.

The shape that works, for each cue:

1. **Flag a change that...** (the trigger, concrete enough to evaluate against a diff. 2. **Nothing fails**) name the gates that stay green. This is why the class survives review, and saying it
   stops the reviewer from assuming CI would have caught it.
3. **The mechanism** (why it breaks, in terms of the system rather than the rule. 4. **The evidence**) what shipped and what it cost. An incident is what makes the reviewer believe the cue.
   Strip ticket keys, internal names and hostnames before publishing.
5. **What a compliant change looks like**, without this, the reviewer flags every touch of the subsystem.

### Tell it what *not* to report

The highest-value section in a mature reviewer. Anything a linter, formatter or guard script already catches
should be excluded explicitly:

> Assume the project's linters and guard scripts already reject what they cover, and do not report those.
> They fail the build without you. What is left to you: ...

Without it, half the report is things the build already said, and the real findings get skimmed past.

### Require refutation before reporting

> Before you report, try to refute your own finding. Read the surrounding code and check whether a guard,
> caller, or type already prevents the failure you are describing. Drop it if it does.

This is where false positives are filtered, inside the agent that has the file open, not afterwards by an
orchestrator that does not.

### Require a quote

Every finding carries a verbatim quote of the offending line. It is the anchor an applier relocates by, and
it is the reader's fastest check that the finding is about real code rather than imagined code.

### Set the model tier by stakes

Cheap model for comments and style. Expensive model for migrations, security, and whatever your
highest-cost class is. Tier tracks the cost of missing the defect, not the difficulty of reading the diff.

### Wire it up

1. Add a dispatch row to the routing table in `skills/full-review/SKILL.md`.
2. Run `./scripts/check-review-config.sh`. It fails on an agent no skill references, and on a dispatch to an
   agent that does not exist.

### Retire it when a script can do the job

A cue is the record of a class no deterministic gate can catch *yet*. Once a guard script catches it, delete
the cue. A reviewer repeating what the build already said is noise, and noise is what makes people stop
reading the report.
