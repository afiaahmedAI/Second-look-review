#!/usr/bin/env bash
#
# Copies the review kit into another repository, non-destructively.
#
# Usage: install.sh <target_repo> [--force] [--rules-only]
#
# Never overwrites an existing file unless --force is given. Prints what it skipped and what to
# configure afterwards.
#
# --rules-only copies just .claude/rules/ and the guard scripts. Use it when the skill and the
# reviewer agents already reach the project some other way, such as an installed plugin, and all
# the project still needs is its own copy of the rubrics the reviewers read.

set -uo pipefail

kit_root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
target=""
force=0
rules_only=0
for a in "$@"; do
    case "$a" in
        --force) force=1 ;;
        --rules-only) rules_only=1 ;;
        *) [ -z "$target" ] && target="$a" ;;
    esac
done

if [ -z "$target" ]; then
    echo "usage: install.sh <target_repo> [--force] [--rules-only]" >&2
    exit 2
fi
if [ ! -d "$target" ]; then
    echo "ERROR: no such directory: $target" >&2
    exit 2
fi
if ! git -C "$target" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    echo "ERROR: not a git work tree: $target" >&2
    exit 2
fi

copied=0
skipped=0

copy_as() {
    local rel="$1" dst_rel="$2" src="$kit_root/$1" dst="$target/$2"
    if [ -e "$dst" ] && [ "$force" = 0 ]; then
        echo "  skip   $dst_rel (exists)"
        skipped=$((skipped + 1))
        return
    fi
    mkdir -p "$(dirname "$dst")"
    cp "$src" "$dst"
    echo "  copy   $dst_rel"
    copied=$((copied + 1))
}

copy() {
    local rel="$1" src="$kit_root/$1" dst="$target/$1"
    if [ -e "$dst" ] && [ "$force" = 0 ]; then
        echo "  skip   $rel (exists)"
        skipped=$((skipped + 1))
        return
    fi
    mkdir -p "$(dirname "$dst")"
    cp "$src" "$dst"
    echo "  copy   $rel"
    copied=$((copied + 1))
}

echo "Installing review kit into $target"

while IFS= read -r f; do
    copy "${f#"$kit_root"/}"
done < <(find "$kit_root/.claude" -type f | sort)

# The kit keeps skills and agents at the plugin-standard locations so the plugin loads them.
# A project that copies the kit in wants them under .claude/, so map them on the way over.
if [ "$rules_only" = 0 ]; then
    while IFS= read -r f; do
        copy_as "${f#"$kit_root"/}" ".claude/${f#"$kit_root"/}"
    done < <(find "$kit_root/skills" "$kit_root/agents" -type f | sort)
fi

for s in scripts/check-comment-noise.sh scripts/check-comment-noise_test.sh \
         scripts/check-review-config.sh scripts/check-review-config_test.sh; do
    copy "$s"
done
chmod +x "$target"/scripts/check-*.sh 2>/dev/null

mkdir -p "$target/docs/decisions"
copy docs/decisions/adr-001-review-judgment-in-isolated-contexts.md
copy docs/design.md
copy docs/failure-handling.md
copy docs/writing-a-reviewer.md

echo
echo "$copied copied, $skipped skipped."
cat <<'NEXT'

Next, in the target repo:

  1. cp .claude/review-gates.example.sh .claude/review-gates.sh
     Put your real lint / format / type-check commands in it, then chmod +x it.

  2. Replace .claude/rules/rust.md with a rule file for your language, or delete it.

  3. Strip the cues in .claude/rules/review-cues.md that do not apply, and write your own.
     See docs/writing-a-reviewer.md.

  4. Link every file in .claude/rules/ from your root CLAUDE.md or AGENTS.md.
     An unlinked rule file is a rubric nothing loads.

  5. ./scripts/check-review-config.sh

Then: /full-review
NEXT
exit 0
