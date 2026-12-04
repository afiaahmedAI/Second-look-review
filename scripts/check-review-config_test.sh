#!/usr/bin/env bash
#
# Paired test for check-review-config.sh. Each case builds a throwaway repo with a deliberate
# break and asserts the guard catches that specific break: the guard reporting a different
# failure would still exit 1, so the message is asserted, not just the status.
#
# Usage: check-review-config_test.sh

set -uo pipefail

script_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
guard="$script_dir/check-review-config.sh"
failures=0

scaffold() {
    local d="$1"
    mkdir -p "$d/.claude/agents" "$d/.claude/skills/demo" "$d/.claude/rules" "$d/scripts"
    git -C "$d" init -q
    printf '%s\n' '---' 'name: demo-agent' 'description: An agent.' '---' 'Body.' \
        > "$d/.claude/agents/demo-agent.md"
    printf '%s\n' '---' 'name: demo' 'description: A skill.' '---' \
        'Dispatch `demo-agent` always.' > "$d/.claude/skills/demo/SKILL.md"
    printf '%s\n' '---' 'paths:' '  - "**/*.md"' '---' '# Demo rule' \
        > "$d/.claude/rules/demo.md"
    printf '%s\n' '# Guide' '' '| [`demo.md`](.claude/rules/demo.md) | demo |' \
        > "$d/CLAUDE.md"
    git -C "$d" add -A >/dev/null 2>&1
}

expect() {
    local label="$1" want_status="$2" want_text="$3" dir="$4"
    local out status
    out=$("$guard" "$dir" 2>&1)
    status=$?
    if [ "$status" != "$want_status" ]; then
        echo "FAIL $label: exit $status, want $want_status"
        echo "$out" | sed 's/^/      /'
        failures=$((failures + 1))
        return
    fi
    if ! grep -qF -- "$want_text" <<<"$out"; then
        echo "FAIL $label: output does not mention '$want_text'"
        echo "$out" | sed 's/^/      /'
        failures=$((failures + 1))
        return
    fi
    echo "ok   $label"
}

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

scaffold "$tmp/clean"
expect "a consistent config passes" 0 "review config consistent" "$tmp/clean"

scaffold "$tmp/name-mismatch"
sed -i'' -e 's/^name: demo-agent$/name: other-name/' "$tmp/name-mismatch/.claude/agents/demo-agent.md"
git -C "$tmp/name-mismatch" add -A >/dev/null 2>&1
expect "an agent name not matching its filename fails" 1 "does not match filename" "$tmp/name-mismatch"

scaffold "$tmp/dangling"
printf '%s\n' 'Dispatch `ghost-agent` always.' >> "$tmp/dangling/.claude/skills/demo/SKILL.md"
git -C "$tmp/dangling" add -A >/dev/null 2>&1
expect "a dispatch to a missing agent fails" 1 "does not exist" "$tmp/dangling"

scaffold "$tmp/orphan"
printf '%s\n' '---' 'name: unused-agent' 'description: Nobody dispatches me.' '---' 'Body.' \
    > "$tmp/orphan/.claude/agents/unused-agent.md"
git -C "$tmp/orphan" add -A >/dev/null 2>&1
expect "an agent no skill references fails" 1 "referenced by no skill" "$tmp/orphan"

scaffold "$tmp/unlinked"
printf '%s\n' '---' 'paths:' '  - "**/*.md"' '---' '# Orphan rule' \
    > "$tmp/unlinked/.claude/rules/orphan.md"
git -C "$tmp/unlinked" add -A >/dev/null 2>&1
expect "a rule nothing links fails" 1 "not linked from the root guide" "$tmp/unlinked"

scaffold "$tmp/no-globs"
printf '%s\n' '---' 'name: demo-rule' '---' '# No paths' > "$tmp/no-globs/.claude/rules/demo.md"
git -C "$tmp/no-globs" add -A >/dev/null 2>&1
expect "a rule with no paths globs fails" 1 "no paths globs" "$tmp/no-globs"

scaffold "$tmp/plugin-layout"
mkdir -p "$tmp/plugin-layout/agents" "$tmp/plugin-layout/skills/demo"
mv "$tmp/plugin-layout/.claude/agents/demo-agent.md" "$tmp/plugin-layout/agents/"
mv "$tmp/plugin-layout/.claude/skills/demo/SKILL.md" "$tmp/plugin-layout/skills/demo/"
rmdir "$tmp/plugin-layout/.claude/agents" "$tmp/plugin-layout/.claude/skills/demo" \
      "$tmp/plugin-layout/.claude/skills" 2>/dev/null
git -C "$tmp/plugin-layout" add -A >/dev/null 2>&1
expect "the plugin-standard agents/ and skills/ layout is found too" 0 "review config consistent" "$tmp/plugin-layout"

expect "a directory that is not a git work tree is an operational error" 2 "not a git work tree" "$tmp"

echo
if [ "$failures" = 0 ]; then
    echo "OK: all cases passed"
    exit 0
fi
echo "FAIL: $failures case(s) failed"
exit 1
