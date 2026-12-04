#!/usr/bin/env bash
#
# Enforces .claude/rules/comments.md on the comment lines a branch adds or edits.
#
# A file whose first 20 lines carry a `comment-noise-disable` comment is skipped entirely.
# It exists for files that must quote the patterns they ban.
#
# Usage: check-comment-noise.sh [base_ref] [repo_root]
#   base_ref  defaults to $REVIEW_BASE, then origin/HEAD, then origin/main
#   repo_root defaults to the directory above this script
#
# Environment:
#   TICKET_PREFIXES      pipe-separated project keys to treat as ticket references, e.g. "ABC|XYZ".
#                        Default: two or more uppercase letters followed by -digits. The default
#                        avoids an interval quantifier ({2,6}) because the awk shipped on macOS
#                        rejects those in an ERE and silently matches nothing.
#   FAIL_ON_VIOLATION=1  exit 1 on a violation instead of exiting 0 (advisory default).
#
# Exit status: 0 clean, or violations in advisory mode. 1 on a violation when
# FAIL_ON_VIOLATION=1. 2 on an operational error in either mode.

set -uo pipefail

FAIL_ON_VIOLATION="${FAIL_ON_VIOLATION:-0}"
TICKET_RE="${TICKET_PREFIXES:+(${TICKET_PREFIXES})-[0-9]+}"
TICKET_RE="${TICKET_RE:-[A-Z][A-Z]+-[0-9]+}"

script_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
root="${2:-$script_dir/..}"

default_base() {
    local ref
    ref=$(git -C "$root" symbolic-ref --quiet refs/remotes/origin/HEAD 2>/dev/null) &&
        { echo "${ref#refs/remotes/}"; return 0; }
    echo "origin/main"
}
base_ref="${1:-${REVIEW_BASE:-$(default_base)}}"

LANG_GLOBS=('*.rs' '*.ts' '*.tsx' '*.js' '*.mjs' '*.cjs' '*.go' '*.py' '*.sh' '*.yml' '*.yaml')

if ! git -C "$root" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    echo "ERROR: not a git work tree: $root" >&2
    exit 2
fi

if [ "${GITHUB_ACTIONS:-}" = "true" ]; then
    error_prefix="::error::"
else
    error_prefix="ERROR: "
fi

if ! git -C "$root" rev-parse --verify --quiet "$base_ref" >/dev/null; then
    echo "${error_prefix}base ref '$base_ref' cannot be resolved in $root." >&2
    echo "  CI must check out enough history for the merge base to exist" >&2
    echo "  (fetch-depth: 0, or an explicit fetch of the base)." >&2
    exit 2
fi

changed=$(git -C "$root" diff --name-only --diff-filter=ACMR "${base_ref}...HEAD" -- "${LANG_GLOBS[@]}")

scanned=()
while IFS= read -r f; do
    [ -n "$f" ] || continue
    if [ -f "$root/$f" ] &&
        head -n 20 "$root/$f" | grep -qE '^[[:space:]]*(#|//)[[:space:]]*comment-noise-disable\b'; then
        continue
    fi
    scanned+=("$f")
done <<<"$changed"

if [ ${#scanned[@]} -eq 0 ]; then
    echo "OK: no code changed against ${base_ref}. Nothing to check"
    exit 0
fi

diff_out=$(git -C "$root" diff --unified=0 --diff-filter=ACMR "${base_ref}...HEAD" -- "${scanned[@]}")

if [ -z "$diff_out" ]; then
    echo "OK: no code changed against ${base_ref}. Nothing to check"
    exit 0
fi

violations=$(printf '%s\n' "$diff_out" | awk -v ticket_re="$TICKET_RE" '
/^\+\+\+ b\// { file = substr($0, 7); next }
/^@@/ {
    match($0, /\+[0-9]+/)
    line = substr($0, RSTART + 1, RLENGTH - 1) + 0
    next
}
/^\+/ {
    text = substr($0, 2)
    lineno = line++

    c = ""
    if (file ~ /\.(sh|ya?ml|py)$/) {
        if (text ~ /^[ \t]*#/ && text !~ /^#!/) c = text
    } else {
        if (match(text, /(^|[ \t(){};,])\/\/+/)) {
            c = substr(text, RSTART)
            sub(/^[ \t(){};,]/, "", c)
        }
        if (c == "" && match(text, /\/\*/)) c = substr(text, RSTART)
        if (c == "" && text ~ /^[ \t]*\*/)  c = text
    }
    if (c == "") next

    lc = tolower(c)
    allowed_marker = (c ~ /(TODO|FIXME)\([A-Z]+-[0-9]+\)/)

    v = ""
    if (c ~ ticket_re && !allowed_marker)                            v = "ticket reference"
    else if (lc ~ /\/browse\/|\/issues\/[0-9]|\/ticket[s]?\// && !allowed_marker) v = "tracker link"
    else if (lc ~ /prd *§|prd section|per the prd|see prd|see spec §/) v = "spec reference"
    else if (c ~ /(TODO|FIXME|HACK|XXX)/ && !allowed_marker)         v = "TODO without a ticket"
    else if (lc ~ /placeholder for|will be (done|added|implemented) in/) v = "placeholder prose"
    else if (lc ~ /^[^a-z]*(renamed|moved) (here)?from[^a-z]/)      v = "diff narration"

    if (v != "") printf "%s:%d|%s|%s\n", file, lineno, v, c
}
')

if [ -z "$violations" ]; then
    echo "OK: no comment-noise violations in the lines changed against ${base_ref}"
    exit 0
fi

echo "${error_prefix}Comment noise in added/edited lines (see .claude/rules/comments.md):" >&2
printf '%s\n' "$violations" | while IFS='|' read -r loc kind text; do
    printf '  %s\n    %s\n    %s\n' "$loc" "$kind" "$(echo "$text" | sed 's/^[[:space:]]*//')" >&2
done
cat >&2 <<'HINT'

  A comment states the constraint itself. If a ticket key is carrying weight the prose
  is not, write the constraint out and drop the key, ticket linkage belongs in the PR
  body and the commit message.

  The only permitted ticket form is the quarantine marker TODO(<KEY>) / FIXME(<KEY>),
  which exists to be grepped when the quarantine is reverted.
HINT

if [ "$FAIL_ON_VIOLATION" = "1" ]; then
    echo "${error_prefix}comment noise: failing because FAIL_ON_VIOLATION=1" >&2
    exit 1
fi
echo "  (advisory, set FAIL_ON_VIOLATION=1 to fail on these)" >&2
exit 0
