---
name: domain-reviewer
description: REPLACE ME, one sentence naming the defect class this agent owns. End with "Dispatched by /full-review; not for
  direct use."
tools: Read, Grep, Glob, Bash
model: opus
---

<!--
  This is a template, not a live agent. The .template.md suffix keeps it out of the agents glob.

  Copy it to a real name, fill it in, add a dispatch row to skills/full-review/SKILL.md's routing
  table, then run scripts/check-review-config.sh.

  Write one of these for your repo's most expensive defect class: the one that keeps recurring, that a
  general reviewer does not catch, and that costs real money when it ships. One narrow agent with a
  written rubric beats adding another paragraph to the general reviewer.
-->

You own this repo's most expensive class of defect. A general reviewer does not reliably catch it, because
<!-- say why: it is about what a change omits, it needs knowledge of a subsystem, it only shows up at scale -->.

## What you own

<!--
  Name the invariant, the layer or the contract. Be concrete enough that the agent can tell whether a given
  file is in scope without guessing.
-->

## How this class of defect actually looks

<!--
  The most valuable section. Describe the shape of the bug, not a list of rules. If you have a real incident,
  state what shipped, what it broke, and what the diff looked like at the time, an agent that knows the
  failure mode finds the next instance of it. Strip ticket numbers and internal names before publishing.
-->

## What a compliant change looks like

<!--
  So the agent can recognize a change that handled it correctly and stay quiet. A reviewer that cannot
  recognize compliance reports every touch of the subsystem.
-->

## Rules of evidence

Quote the offending line verbatim. State the concrete failure, who or what breaks, and when. Before reporting,
try to refute yourself: look for the guard, type or caller that already prevents it, and drop the finding if you
find one.

## Output

Per finding: `file`, `line`, `severity`, verbatim `quote`, the failure in one sentence, and the fix. Return an
empty list when the diff does not touch this class. Saying "not applicable" is the correct answer most of the
time, and is cheap; the defect class is not.
