#!/usr/bin/env bash
#
# Paired test for check-comment-noise.sh. Builds a throwaway repo with a base commit and a
# branch commit, so the guard sees a real added-lines diff.
#
# Pins the two properties that are easy to regress: a violation is detected on lines the branch
# ADDS, and an identical violation on a line the branch does not touch is left alone.
#
# Usage: check-comment-noise_test.sh

set -uo pipefail

script_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
guard="$script_dir/check-comment-noise.sh"
failures=0

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

repo="$tmp/repo"
mkdir -p "$repo"
git -C "$repo" init -q
git -C "$repo" config user.email "test@example.invalid"
git -C "$repo" config user.name "test"

printf '%s\n' 'fn pre_existing() {' '    // ABC-1 pre-existing violation on an untouched line' '}' \
    > "$repo/lib.rs"
git -C "$repo" add -A
git -C "$repo" commit -qm base
git -C "$repo" branch -q base-ref

run() {
    local label="$1" want_text="$2"
    local out
    out=$(cd "$repo" && "$guard" base-ref "$repo" 2>&1)
    if grep -qF -- "$want_text" <<<"$out"; then
        echo "ok   $label"
    else
        echo "FAIL $label: output does not mention '$want_text'"
        echo "$out" | sed 's/^/      /'
        failures=$((failures + 1))
    fi
}

run "a branch with no changes reports nothing to check" "Nothing to check"

cat >> "$repo/lib.rs" <<'SRC'
fn added() {
    // ABC-123 see the ticket for why
    let x = 1;
}
SRC
git -C "$repo" commit -qam "add a ticket reference"
run "a ticket reference on an added line is caught" "ticket reference"
run "the report names the offending key" "ABC-123"

out=$(cd "$repo" && "$guard" base-ref "$repo" 2>&1)
if grep -qF 'pre-existing violation' <<<"$out"; then
    echo "FAIL an untouched line must not be reported"
    failures=$((failures + 1))
else
    echo "ok   an untouched line is not reported"
fi

if (cd "$repo" && FAIL_ON_VIOLATION=1 "$guard" base-ref "$repo" >/dev/null 2>&1); then
    echo "FAIL FAIL_ON_VIOLATION=1 must exit non-zero on a violation"
    failures=$((failures + 1))
else
    echo "ok   FAIL_ON_VIOLATION=1 exits non-zero on a violation"
fi

if (cd "$repo" && "$guard" base-ref "$repo" >/dev/null 2>&1); then
    echo "ok   advisory mode exits zero on a violation"
else
    echo "FAIL advisory mode must exit zero"
    failures=$((failures + 1))
fi

printf '%s\n' '// comment-noise-disable' 'const S: &str = "ABC-999";' > "$repo/quoting.rs"
git -C "$repo" add -A
git -C "$repo" commit -qm "add a file that must quote the banned pattern"
out=$(cd "$repo" && "$guard" base-ref "$repo" 2>&1)
if grep -qF 'quoting.rs' <<<"$out"; then
    echo "FAIL a comment-noise-disable file must be skipped entirely"
    failures=$((failures + 1))
else
    echo "ok   a comment-noise-disable file is skipped entirely"
fi

out=$(cd "$repo" && "$guard" no-such-ref "$repo" 2>&1)
if [ "$?" != 0 ] && grep -qF 'cannot be resolved' <<<"$out"; then
    echo "ok   an unresolvable base ref is an operational error"
else
    echo "FAIL an unresolvable base ref must be an operational error"
    failures=$((failures + 1))
fi

echo
if [ "$failures" = 0 ]; then
    echo "OK: all cases passed"
    exit 0
fi
echo "FAIL: $failures case(s) failed"
exit 1
