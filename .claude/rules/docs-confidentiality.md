---
paths:
  - "**/*.md"
---

# Docs confidentiality

Anything in a **public** documentation corpus is public. Not "public once we launch", public now, to anyone
who fetches it.

## The test

Imagine hackers will read the docs you are adding. Would you still add them?

## Never in the public corpus

- An internal hostname, or an inventory of the estate
- A cluster, project or account identifier
- A service account or principal name
- A link to an internal ticket, wiki page or dashboard
- An internal process runbook: who to page, how to break glass, how a gate is bypassed

## "It's behind the login" is not a defense

A docs site's sign-in hides the **rendered page** from an anonymous browser. It does not hide:

- the Markdown source in the repository,
- a generated `search.json` or similar index,
- an `llms.txt` / `llms-full.txt` export,
- a sitemap, an RSS feed, or a cached copy.

Those stay unauthenticated by design on most static docs stacks. Assume every one of them is readable.

## Where it goes instead

The internal wiki, a private runbook repository, or a decision record under `docs/decisions/` if that tree is
not published. Reference it from the public page by name only, never by link, and only when the name itself
carries no estate detail.
