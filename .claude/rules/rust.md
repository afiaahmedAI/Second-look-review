---
paths:
  - "**/*.rs"
---

# Language conventions (example: Rust)

> This file is the **example** of what a language rule file looks like. Replace it with one for your
> language, keeping the shape: structure, control flow, errors, then the short list of hard requirements.
> The value is in being specific enough that a reviewer can cite a line and name the rule.

## Structure: the main function reads like pseudocode

The top-level function is a sequence of named steps, each a small call. A reader sees _what_ the code does
without scrolling and without reading any callee.

```rust
async fn execute_create_approval(...) -> AResult<CreateApprovalResult> {
    let (channel, owner_id) = resolve_approval_target(...).await?;
    let (channel_id, message_ts) = post_approval_message(...).await?;
    store_approval_record(...).await?;
    Ok(CreateApprovalResult { channel_id, message_ts })
}
```

Inlining the lookup, the fallback, and the store call into that function is the violation.

**Extract a function whenever you can name the step.** Size is irrelevant; three lines that are a logical step
get extracted. A single self-explanatory call is not a step. The function name replaces the comment
[`comments.md`](comments.md) forbids.

```rust
fn validate_message_text(text: &str) -> NResult<()> {
    if text.trim().is_empty() { return Err(NotificationError::EmptyMessage); }
    if text.len() > MAX_MESSAGE_LEN { return Err(NotificationError::MessageTooLong); }
    Ok(())
}
```

**One concern per function, named as a verb.** If the name needs an `and`, split it.

**One level of abstraction per function.** A function that decides _what_ to do does not also contain _how_.
A `match` that chooses an outcome calls `replace_message_with_decision(...)`; it does not inline the
block-building and the HTTP request.

## Control flow: `?` keeps the happy path linear

The success path runs top to bottom with no nesting; every error exit is a `?`. Matching on a `Result` only to
return `Err(e)` in the other arm is the violation. That is what `?` is.

```rust
let email = resolve_user_email(&*ctx.directory, &ctx.user_id).await?;
let session_id = find_latest_session(&*ctx.session_service, &email).await?;
execute_prompt(ctx, &email, &session_id).await
```

**Validation returns the parsed value, not `Ok(())`.** Returning unit leaves the caller holding the raw input
and free to use it by accident.

```rust
let session_id = validate_session_id(&request.session_id)?;
```

## Errors

**Each unit of work gets its own enum, carrying only the variants it can actually produce.** Never
`Result<T, String>`, and never `Result<T, anyhow::Error>` in handler-level code. Both erase the distinctions
a caller needs to branch on.

```rust
#[derive(Debug, thiserror::Error)]
enum NotificationError {
    #[error("session_id must be a valid UUID")]
    InvalidSessionId,
    #[error("notification transport is not configured")]
    TransportNotConfigured,
}
```

**Map into the enum with `From`, not `.map_err()` at the call site.** `#[from]` lets `?` convert, and the
business logic stays free of mapping noise. One `From<DomainError> for AppError` then translates domain
semantics to HTTP semantics in a single place, rather than at every handler.

Reach for `.map_err()` only when the source does not map 1:1. It needs context, or two call sites of the same
error type need different variants.

`anyhow` is legitimate in a binary's top-level plumbing and in internal chains that only propagate and are
never matched on. **The moment a caller needs to branch, it needs an enum.** Reaching for `anyhow` at a
boundary is the violation regardless of what the surrounding module does. When you do propagate `anyhow`, add
`.context(...)` where you know something the caller does not, a bare `?` chain yields an error naming a
syscall and nothing about the operation.

Never swallow a failure into a default, an empty vec, or a logged warning the caller reads as success.

## Additional requirements

- **No `unwrap` or `expect` on a production path.** An `expect` is acceptable only where the invariant is
  structural (a `OnceCell` set at boot, a literal regex) and the message states the invariant.
- **Build HTTP clients through the project's instrumented constructor**, never a bare client, a bare client
  drops tracing context and orphans the span. A module with no such constructor gets one before it takes a new
  outbound dependency.
- **A lint suppression states its justification.**
- **One logging interface per binary.** Structured tracing for services; direct stdout/stderr printing is the
  user-facing interface in a CLI and belongs nowhere else.
