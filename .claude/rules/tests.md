---
paths:
  - "**/tests/**"
  - "**/*.rs"
---

# Testing rules

## What earns a test

A test earns its place when it would catch a realistic regression in behavior, a public contract, a data
mapping, or an integration boundary.

Delete or rewrite a test that pins implementation detail, re-asserts framework behavior, or asserts on a value
the test fed to a mock. A test that cannot fail for any plausible change is worse than no test.

**Deleting is the default.** Rewrite only when there is behavior underneath that nothing else covers; a test
kept alive for its name costs more than the gap it hides.

A literal the source already defines (user-facing copy, a label, a fixed path) is not behavior. Asserting it
pins a constant against itself and fails only when someone changes it deliberately. Assert the logic that
selects, branches on, or escapes it.

A lookup table is the exception: test it when a wrong entry would go **unnoticed**. A fallback arm swallows a
missing entry quietly, and a value sent to another system misbehaves there without telling us: `"png" =>
"image/png"`, handed to an upload API, earns its test. A match the compiler keeps complete, whose result never
leaves this program, does not.

State the WHY in the test name.

Set a coverage floor and hold it. Never add assertions to move the number.

## Cover the changed behavior

Every new branch, error path, and boundary condition introduced by a change gets a test. A change that adds a
fallible path and tests only the happy path is incomplete.

## Test the contract, not the internals

Test what the module exposes. A test calling a private helper pins the _how_, so a behavior-preserving refactor
breaks it. A private that seems to need its own test should be its own module with its own seam.

**Never widen visibility to make a test legal.** That launders the breach: the coupling stays and becomes
permanent surface. An item is exposed because callers need it, never because a test does.

**Nor add a seam to make a test legal.** A new private for the test to call is the same breach with no paper
trail. Nothing widened, the test still reaches past the contract. If the entry point builds its own
dependencies, change _it_ to take them and let the composition root supply them; a wrapper beside it in the
same module is not the composition root.

This binds on the fix, not only on the test under review. A pass that rewrites tests against this rule and
leaves a fresh private seam behind has moved the violation, not removed it.

## A test asserts behavior, never absence

Assert the state or output that results. The set of things that do not happen is infinite, so asserting an
absence is an arbitrary pick from it and the next reader cannot tell what else belonged in the list.

```rust
assert_eq!(repo.find(id).await?.status, Refused);   // the row, in the state it should be in
assert!(!repo.was_deleted(id));                     // the same fact as an absence: not this
```

A failing input is not an absence. A bad token, a malformed payload, a missing row each have a positive
expected outcome (a 403, an error variant, a specific enum) and those are required.

**Never assert on source text.** Reading a source file in and asserting on the words in it pins formatting
rather than behavior. If the constraint is real it is a lint.

## Tests do not live in the source file

Declare the test module in the source file; put the body in a sibling file. Not a separate top-level test
directory. That is a separate compilation unit, losing private access and adding a test binary.

## A test never decides for itself whether it can run

No probing for a container runtime, a database, a cluster or a binary and returning early. A test that returns
early passes, so a broken probe reports green. Declare the requirement to the runner (profile filter, binary boundary, required feature) and fail loudly once selected.

Delete placeholder tests that exist only so a self-skipping file reports something.

Quarantine is not an exception to this. It is the ignore attribute, which never enters the body at all, so a
quarantined test reports as skipped rather than green.

## A test binary is for integration tests only

A separate test binary needs something the unit job cannot give it: another process, a real external tool, a
service. An in-process mock, a temporary directory or a fake clock is not that, a test using only those
belongs beside the source file.

A binary that cannot run in the job selecting it gets a job that installs its dependency, or it stops being a
binary. Not a probe, and not an ignore attribute.

## The ignore attribute marks a quarantine, nothing else

It means "do not run this test", and the quarantine below is its only sanctioned use: a ticketed, deliberate
decision to stop running a test that otherwise would.

It is not a routing mechanism. It does not mean "run this test elsewhere". Suite membership belongs to the
binary, and a profile filter selects binaries per job. A job therefore never passes a run-ignored flag: it
names the binaries it owns and runs what they contain, so an ignore means the same thing everywhere in the
tree.

## A tested private with an untested caller means the caller is untestable

The private got tested because it was reachable; the caller went untested because its dependencies and clock
cannot be substituted. The test landed on the easy part, not the part carrying the behavior.

**This is a design finding.** Put the dependencies behind interfaces and test the caller. So do not simply
delete a tested private, check the caller first, or you convert wrong coverage into no coverage.

## Environment is an argument, not a constant

A `deploy()` that bakes in a production endpoint and a private `deploy_at(base)` that tests call: **the private
seam is not a testability pattern, it is the defect.** Take the base URL, client or clock as a parameter and let
production supply it at the composition root.

Not an exception to the contract rule. Reaching a private is a violation whether or not it was built to be
reachable.

## Isolation

No hardcoded absolute path in a test that reads, writes, or probes it. Inject the directory as a constructor
field or argument, resolve the default at the outermost layer, and give tests a temporary directory.

The exception is a container-mount contract, a path inside a managed container, a fixed socket path, which
has a single source of truth.

A test asserting a resolved default runs inside the hermetic fixture, or it is green on CI forever and red for
any developer whose global config sets that key.

**Never mutate process environment directly.** Use the project's env fixture, holding a shared lock, so
parallel tests cannot observe each other's mutations. A helper library that takes its own private lock bypasses
the shared one and must not become a dependency.

## Quarantine

Quarantine with the ignore attribute, carrying the ticket key and its URL in the reason string:

```rust
#[ignore = "TODO(ABC-1234) races a sibling test under -j8 https://tracker.example.com/browse/ABC-1234"]
```

The body is left exactly as it was. Nothing returns early, so the run reports the test as skipped, a guard
that returns green instead hides the quarantine in a passing suite, which is the shape "a test never decides
for itself whether it can run" forbids.

This covers a database-backed test too, including the case an in-body guard could not: when the database itself
cannot be provisioned (a broken migration) the harness fails before any body runs, and only the attribute
stops it starting.

Quarantine requires a ticket recording what is quarantined and why. Never weaken an assertion to go green, and
never force-merge past red CI.

## A deliberate violation is still a violation

That the existing shape was chosen on purpose does not make it correct, and explaining why it happened is not
the same as justifying it. Applies to the reviewer, not the code.

## Guard scripts

A new guard script ships with a paired test for it.
