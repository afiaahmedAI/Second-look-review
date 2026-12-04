---
paths:
  - "**/*.rs"
  - "**/*.ts"
  - "**/*.sh"
  - "**/*.yaml"
---

# Review cues

Defect classes a general reading of a diff reliably misses. Check every PR against these, in addition to the
standards in the sibling rule files.

These are deliberately shaped as **failure modes, not rules**. A rule tells a reviewer what to forbid; a
failure mode tells it what the bug looks like, which is what lets it recognize the next instance. Each cue
below names the shape and the evidence that it happens.

The cues shipped here are the generic ones. **The valuable cues are yours**, see "Writing your own cue" at
the end, and [`docs/writing-a-reviewer.md`](../../docs/writing-a-reviewer.md).

## A hand-written fake of a dependency's error or response type

Flag a test that hand-constructs a fake of a _dependency's_ error or response type when a non-test code path
branches on a field of that fake. Ask what proves the fake's shape matches what the dependency actually emits.
A generic or otherwise unconstrained field on the real type is **not** proof, because the type system
accepts whatever shape the fake declares for it.

That is the trap, and it is why "type the fake properly" does not catch this class. A client library that
declares an error body as a generic parameter will happily type-check a fake declaring that body as a
structured object, while the real client hands back a plain string. Every test using the fake passes, review
sees typed code, and the predicate guarding the real path never matches a real error in production.

The class is not language-specific. The same bug appears when a branch matches on a string built from an
error's display formatting rather than on the error type itself. Both arms are then dead for the same
underlying reason.

State the remedy as a property to satisfy, not a prescribed framework: either derive the fixture from the real
type, or certify it once with a contract test that drives the real dependency against a stub and asserts **the
predicate itself**, not merely that the fixture's shape matches. A shape-only check still passes the wrong
fake and still misses a later predicate regression.

## A list read whose result set scales with the fleet

Flag a read of a remote collection that scales with production size and is issued as a single unpaginated
request. Memory for such a call scales with the collection, and the collection grows monotonically, so the
call works for a year and then starts failing, at a size nobody chose.

Two properties to check on any paged replacement:

- every request carries the page limit, and the continuation token is drained to exhaustion;
- a mid-drain failure surfaces as an **error**, never as a silently partial result. A caller that uses the
  drain to prove *absence*: "this record is not in the remote set, so it is an orphan, so delete it", turns
  a truncated read served as success into data loss.

A fleet-scale caller should also fold pages into its projection as it goes rather than materialising the full
list, or retained memory scales with the collection even though each response is bounded. A narrow selector
that matches a bounded set, one user, one record, is not this finding.

## Network downloads are bounded, and retry into a file

Flag a download (in an install script, a build step, or spawned from code) that has no transfer bound, or
that retries while writing into a pipe, a shell redirect, or a captured command substitution.

Most HTTP clients have no default transfer timeout, so one stalled connection hangs its caller for as long as
the peer keeps the socket open. A client truncates a partial output **file** before a retry, but it cannot take
back bytes it already wrote anywhere else, so a retried pipe hands its consumer the failed attempt's bytes
followed by the whole body. A key processed that way is corrupt, and a retried download piped to a shell can
execute part of a script twice.

Size the bound to the download instead of copying a neighbour's numbers:

- a few kilobytes (a key, a script, a manifest): a connect timeout plus a total timeout, and a retry count;
- a multi-megabyte binary: a connect timeout plus a **minimum-speed** bound, and no total timeout. The
  download may cross a slow network, where any total cap either kills a transfer that is still progressing or
  lets a stall hang just as long; a speed bound ends only an attempt that receives nothing.

Either way, write to a file and read the file afterwards.

## A nearest-wins config file that silently drops an inherited ban

Flag a new or rewritten tool config file that does not carry forward the bans the parent config set.

Many linters read only the **nearest** config file and never merge it with an ancestor. So a config added for
an unrelated rule switches off every ban the parent file was enforcing, and nothing fails. The subtree stays
lint-clean while the banned pattern passes review.

Evidence: this recurs. A config written to ban one thing drops the ban on blocking sleeps; another, added for
a client-type restriction, drops the same; a third carries a header saying it mirrors the parent and then
omits half of it. A subtree with no config at all is not this finding, inheritance works. A subtree that
gains its first config is.

## An identifier literal that only the server validates

Flag a hand-written identifier or field literal on a resource whose schema constrains it (a maximum length, a pattern, an enum) when the project's pre-merge checks only render and assert against the project's own
output.

Template linting, unit tests and rendering all operate on what the project produces. None of them loads the
*consuming system's* schema, so a literal that violates it renders clean through every gate and fails at
apply time, in the environment, after merge.

Where a project also routes an identifier class through its own render-time helper, check that a new literal
actually **calls** the helper rather than being written as a bare string beside it, a guard only protects the
call sites that use it.

Where a project validates against a general schema catalog rather than the exact deployed version, record that
as an accepted limitation: such a catalog can both under- and over-validate a given field, and it does not
cover a resource the validation loop skips.

## A routing label on something that does not serve the route

Flag a change that puts a service's or availability budget's selector labels on a workload that does not serve
it: a batch job's pod template, a test pod, anything outside the selecting deployment.

Nothing fails. The workload renders, deploys and runs clean, and every template test passes. But the service
now selects it, so it joins the service's endpoints and counts as healthy in the availability budget. On a
load-balanced service the platform may also inject its readiness gate into the pod, and once that gate turns
true the service routes live connections to a workload that serves nothing.

Ask for the label shape the project's other batch templates use. Labels on the job object itself are not this
finding (nothing selects those) and neither is a selector that names the serving pods on purpose, such as a
network-policy peer.

## A privileged process running what a lower-privileged user can write

Flag a process started as root, inside an environment a less-privileged user also writes to, that invokes a
program by **bare name** rather than through a sanctioned wrapper or an absolute path outside the writable
tree. Flag equally a privileged process invoking an absolute path that resolves *into* a writable tree, a
version manager's `node` or `npm`, for instance.

If the image's `PATH` begins with directories the unprivileged user can write, then the runtime resolves a
bare `test`, `sh` or `curl` started as root to whatever that user saved under that name, and so does every
shell script the privileged process then runs. The same applies to a shell file root sources from a writable
path.

Evidence: a privileged `test -f ...` in a container resolved to a `test` the unprivileged user had saved in a
version manager's `bin`, and a readiness probe ran that same bare name every two seconds.

## Private content in the public docs corpus

Flag a change to a published documentation tree that adds an internal hostname or estate inventory, a cluster
or project identifier, a service account, an internal ticket link, or an internal process runbook.

Apply the test in [`docs-confidentiality.md`](docs-confidentiality.md): imagine hackers will read the docs you
added (would you still add them? "It's behind the login" is never a defense) a docs sign-in hides the
rendered page from an anonymous browser, not the underlying Markdown, the search index, or an LLM-oriented
text export, which stay unauthenticated by design.

## Judgment a string-matching lint cannot encode

Flag the decisions a deterministic check structurally cannot arbitrate, and do not assume a green build
settled them.

Two recurring shapes:

- **A literal check can only match a fact it has already been told about.** A lint that compares page text
  against a table of known values cannot see a fact that has no entry yet, or one phrased differently from the
  value on file: an abbreviation, a paraphrase, a fact split across the lines of a code fence.
- **A hygiene check tuned not to flag every legitimate case will miss the illegitimate ones.** A check that
  only catches a file byte-identical to the one it overrides passes any override that differs by a sentence,
  including one that a variable or a conditional could have expressed instead. Loosening it to "differs from
  the shared file" would flag every legitimate override, including the ones that must exist.

Both gaps are structural, not bugs to fix. Telling the cases apart is a judgment call, and that is what a
reviewer is for.

## Writing your own cue

A cue earns its place when a general read of the diff **reliably** misses the class. Test it: would a careful
reviewer with no special knowledge catch this? If yes, it belongs in a language rule file, not here.

The shape that works:

1. **Flag a PR that...**, the trigger, concrete enough to evaluate against a diff.
2. **Nothing fails**, say explicitly which gates stay green, because that is why the class survives review.
3. **The mechanism**: why it breaks, in terms of the system, not in terms of a rule.
4. **The evidence**, what shipped and what it cost. An incident is what makes the reviewer believe the cue
   and recognize a variation of it. Strip ticket keys, internal names and hostnames before publishing.
5. **What a compliant change looks like**, or the reviewer flags every touch of the subsystem.

Delete a cue once a deterministic gate covers it. A cue is the record of a class that no gate can catch yet;
once a script catches it, a reviewer repeating it just adds noise to the report.
