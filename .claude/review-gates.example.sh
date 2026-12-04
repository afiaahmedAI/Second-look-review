#!/usr/bin/env bash
#
# Your project's deterministic gates. Copy to .claude/review-gates.sh and edit.
#
# /full-review runs this in Phase 2, in its own session, and treats the output as FACT rather than
# as a finding to adjudicate. Only put commands here that compute a fixed result from the tree:
# linters, formatters, type checkers, test runs, guard scripts. Nothing that needs judgment.
#
# Arguments: the changed file paths, space-separated. Run only what they touch: a review that
# triggers a full workspace build is a review nobody waits for.
#
# Exit status is advisory: /full-review reports a failure as a fact and still fans out, because the
# reviewers are reading the same diff either way. Print one line per gate so the report can quote it.

set -uo pipefail

changed=("$@")
status=0

has() { printf '%s\n' "${changed[@]}" | grep -qE "$1"; }
gate() {
    local label="$1"; shift
    if "$@" >/dev/null 2>&1; then
        echo "OK: $label"
    else
        echo "FAIL: $label, $*"
        status=1
    fi
}

# --- edit below ------------------------------------------------------------------

if has '\.ts$|\.tsx$'; then
    gate "eslint"      npx eslint "${changed[@]}"
    gate "prettier"    npx prettier --check "${changed[@]}"
    gate "tsc"         npx tsc --noEmit
fi

if has '\.rs$'; then
    gate "cargo fmt"   cargo fmt --check
    gate "clippy"      cargo clippy --all-targets -- -D warnings
fi

if has '\.py$'; then
    gate "ruff"        ruff check "${changed[@]}"
    gate "mypy"        mypy "${changed[@]}"
fi

# --- edit above ------------------------------------------------------------------

exit "$status"
