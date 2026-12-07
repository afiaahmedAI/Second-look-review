#!/usr/bin/env bash
#
# Paired test for install.sh. Each case installs into a throwaway git repo and asserts the
# observable result: which files exist, what the summary line says, and the exit status.
#
# Usage: install_test.sh

set -uo pipefail

script_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
installer="$script_dir/install.sh"
failures=0

pass() { echo "ok   $1"; }
fail() {
    echo "FAIL $1"
    [ -n "${2:-}" ] && echo "$2" | sed 's/^/      /'
    failures=$((failures + 1))
}

new_target() {
    mkdir -p "$1"
    git -C "$1" init -q
}

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

new_target "$tmp/fresh"
out=$("$installer" "$tmp/fresh" 2>&1)
status=$?
if [ "$status" = 0 ] && [ -f "$tmp/fresh/.claude/skills/full-review/SKILL.md" ] &&
    [ -f "$tmp/fresh/.claude/agents/reviewer.md" ] && [ -f "$tmp/fresh/scripts/check-review-config.sh" ]; then
    pass "a fresh install puts the skill under .claude/ where a project keeps its own"
else
    fail "a fresh install puts the skill under .claude/ where a project keeps its own" "$out"
fi

out=$("$installer" "$tmp/fresh" 2>&1)
if grep -q '^0 copied, ' <<<"$out"; then
    pass "a second install copies nothing, so rerunning is safe"
else
    fail "a second install copies nothing, so rerunning is safe" "$out"
fi

new_target "$tmp/customized"
mkdir -p "$tmp/customized/.claude/rules"
printf '%s\n' 'mine' > "$tmp/customized/.claude/rules/rust.md"
"$installer" "$tmp/customized" >/dev/null 2>&1
if [ "$(cat "$tmp/customized/.claude/rules/rust.md")" = "mine" ]; then
    pass "an existing file is kept, so local edits survive an install"
else
    fail "an existing file is kept, so local edits survive an install"
fi

"$installer" "$tmp/customized" --force >/dev/null 2>&1
if [ "$(cat "$tmp/customized/.claude/rules/rust.md")" != "mine" ]; then
    pass "--force replaces an existing file"
else
    fail "--force replaces an existing file"
fi

new_target "$tmp/rules-only"
"$installer" "$tmp/rules-only" --rules-only >/dev/null 2>&1
if [ -f "$tmp/rules-only/.claude/rules/tests.md" ] && [ ! -e "$tmp/rules-only/.claude/agents" ] &&
    [ ! -e "$tmp/rules-only/.claude/skills" ]; then
    pass "--rules-only brings the rubrics but not the skill or agents the plugin supplies"
else
    fail "--rules-only brings the rubrics but not the skill or agents the plugin supplies"
fi

out=$("$installer" 2>&1)
status=$?
if [ "$status" = 2 ] && grep -qF 'usage:' <<<"$out"; then
    pass "no target prints usage and exits 2"
else
    fail "no target prints usage and exits 2" "$out"
fi

out=$("$installer" "$tmp/does-not-exist" 2>&1)
status=$?
if [ "$status" = 2 ] && grep -qF 'no such directory' <<<"$out"; then
    pass "a missing directory is an operational error"
else
    fail "a missing directory is an operational error" "$out"
fi

mkdir -p "$tmp/plain"
out=$("$installer" "$tmp/plain" 2>&1)
status=$?
if [ "$status" = 2 ] && grep -qF 'not a git work tree' <<<"$out"; then
    pass "a directory that is not a git work tree is an operational error"
else
    fail "a directory that is not a git work tree is an operational error" "$out"
fi

echo
if [ "$failures" = 0 ]; then
    echo "OK: all cases passed"
    exit 0
fi
echo "FAIL: $failures case(s) failed"
exit 1
