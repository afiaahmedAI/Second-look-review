---
paths:
  - "**/*.rs"
  - "**/*.ts"
  - "**/*.sh"
---

# Comment rules

**Do not write comments.**

The what and the why belong in the code: a precise name, a type that makes the wrong state unrepresentable, a
function small enough to read at once, a test whose name states the constraint. Code that needs a comment gets
rewritten, not annotated.

## The permitted form in source code

A doc-comment block carrying a constraint or rationale the code cannot state itself. For a public API that is
the contract (what a caller must pass, what it gets back, what it must not do) and there it describes the
contract, never the implementation.

**Visibility is not the test.** A non-public item takes a block on the same terms, a test function included,
where what it carries is why the code is shaped the way it is or what regression the test pins. On a test it
adds what the name cannot hold; it never excuses a name that fails [`tests.md`](tests.md)'s "state the WHY in
the test name".

**If deleting the block costs the next editor nothing, delete it.** `/// Returns the session ID.` above
`fn session_id()` is not documentation at any visibility.

A doc comment is not an escape from **Never** below. Every item on that list binds inside a doc block too,
except the first, which is about the inline form itself. The quarantine marker is not an exception inside a doc
block: it is defined as the reason string of an ignore attribute (a tooling directive, not a comment) so a
ticket key written in prose above the signature is still a violation.

Anything longer than a contract goes in the module's `AGENTS.md`, a guide under `docs/`, or a decision record
under `docs/decisions/`.

## Never

- An inline comment explaining what the code does or why it was written that way
- A ticket key, spec section, or tracker link, in any form
- A `TODO`, `FIXME`, `HACK`, or `XXX`, the quarantine marker is an attribute, not a comment, so there is no
  exception here
- Commented-out code
- Diff narration: "renamed from", "moved here from", "added for"
- A restatement of the symbol, or a summary of the function body

## The quarantine marker

A quarantined test carries `TODO(<KEY>)` and the ticket URL in its ignore-attribute reason string. That marker
is an index, not prose: the un-quarantine checklist finds the quarantined tests by grepping the key. It is the
only permitted ticket reference in code. See [`tests.md`](tests.md).

## The gate comment in a configuration file

Beside a flag that switches a feature on (a boolean, or a value that disables the feature when left blank), a
deployment values file may carry one comment. It may hold these and nothing else:

- the rollback instruction the deployment process requires;
- where and when the flag is armed, with a pointer to the in-repo document, by file and section, that holds the
  arming procedure and its reasoning;
- once the flag is armed, the dated readings it was armed on, when its arming procedure asks for them in this
  comment.

Every item on the **Never** list binds the comment too, except the first.

## Scope

The ban binds on lines a change adds or edits. Do not strip comments from lines your change does not touch.

## Not comments

Tooling directives are never rewritten: lint-suppression justification text, the ignore-attribute reason string
carrying a quarantine marker, conditional-compilation conditions, `prettier-ignore`, `eslint-disable`, license
and shebang lines, generated files, and test fixtures.
