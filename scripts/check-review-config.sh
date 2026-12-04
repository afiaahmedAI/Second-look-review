#!/usr/bin/env bash
#
# Checks the rules, agents and skills directories for broken references.
#
# This configuration is prose. Without a guard it rots silently, and the first symptom is a
# reviewer that never ran. Catches:
#   - an agent whose frontmatter name does not match its filename (dispatch is by name)
#   - a skill dispatching an agent that does not exist
#   - an agent no skill references: dead config, or a dispatch never wired
#   - a rule file nothing links from the root guide: a rubric nothing loads
#   - with --strict-globs, a rule file whose paths glob matches no tracked file
#
# --strict-globs is opt-in: a kit repo that carries configuration and no source code has nothing
# for a language glob to match, and failing on that would be noise. Turn it on in a repo with
# source, where a glob matching nothing means a rule scoped to a path that no longer exists.
#
# Usage: check-review-config.sh [--strict-globs] [repo_root]
#
# Looks for agents and skills at the plugin-standard agents/ and skills/, falling back to
# .claude/agents and .claude/skills for a project that copied the kit in.
#
# Exit status: 0 consistent, 1 on a broken reference, 2 on an operational error.

set -uo pipefail

strict_globs=0
args=()
for a in "$@"; do
    case "$a" in
        --strict-globs) strict_globs=1 ;;
        *) args+=("$a");;
    esac
done

script_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
root="${args[0]:-$script_dir/..}"

if ! git -C "$root" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    echo "ERROR: not a git work tree: $root" >&2
    exit 2
fi

if [ "${GITHUB_ACTIONS:-}" = "true" ]; then
    error_prefix="::error::"
else
    error_prefix="ERROR: "
fi

# Agents and skills live either at the plugin-standard location (agents/, skills/) or under
# .claude/ in a project that copied the kit in. Prefer whichever exists.
agents_dir="$root/.claude/agents"
[ -d "$root/agents" ] && agents_dir="$root/agents"
skills_dir="$root/.claude/skills"
[ -d "$root/skills" ] && skills_dir="$root/skills"
rules_dir="$root/.claude/rules"

status=0
fail() {
    echo "${error_prefix}$1" >&2
    status=1
}

frontmatter_value() {
    awk -v key="$2" '
        NR == 1 && $0 != "---" { exit }
        NR > 1 && $0 == "---"  { exit }
        NR > 1 {
            k = key ":"
            if (index($0, k) == 1) {
                v = substr($0, length(k) + 1)
                gsub(/^[ \t]+|[ \t]+$/, "", v)
                gsub(/^"|"$/, "", v)
                print v
                exit
            }
        }
    ' "$1"
}

collect_agent_names() {
    local f base name desc
    agent_names=()
    [ -d "$agents_dir" ] || return 0
    for f in "$agents_dir"/*.md; do
        [ -e "$f" ] || continue
        base=$(basename "$f" .md)
        name=$(frontmatter_value "$f" name)
        desc=$(frontmatter_value "$f" description)
        [ "$name" = "$base" ] || fail "agent $f: frontmatter name '$name' does not match filename '$base' (dispatch is by name)"
        [ -n "$desc" ] || fail "agent $f: empty or missing description"
        agent_names+=("$base")
    done
}

collect_skill_files() {
    skill_files=()
    [ -d "$skills_dir" ] || return 0
    while IFS= read -r f; do skill_files+=("$f"); done < <(find "$skills_dir" -name SKILL.md | sort)
}

check_skill_names() {
    local f dir name
    for f in ${skill_files[@]+"${skill_files[@]}"}; do
        dir=$(basename "$(dirname "$f")")
        name=$(frontmatter_value "$f" name)
        [ "$name" = "$dir" ] || fail "skill $f: frontmatter name '$name' does not match directory '$dir'"
    done
}

check_orphaned_agents() {
    local a
    [ ${#skill_files[@]} -gt 0 ] || return 0
    for a in ${agent_names[@]+"${agent_names[@]}"}; do
        grep -qF -- "\`$a\`" "${skill_files[@]}" ||
            fail "agent '$a' is referenced by no skill: dead config, or a dispatch that was never wired"
    done
}

check_dangling_dispatches() {
    local f t known
    [ ${#skill_files[@]} -gt 0 ] || return 0
    [ ${#agent_names[@]} -gt 0 ] || return 0
    known=$(printf '%s\n' "${agent_names[@]}"; printf '%s\n' general-purpose)
    for f in "${skill_files[@]}"; do
        grep -qE "\`($(printf '%s|' "${agent_names[@]}" | sed 's/|$//'))\`" "$f" || continue
        while IFS= read -r t; do
            [ -n "$t" ] || continue
            grep -qx "$t" <<<"$known" && continue
            fail "skill $f dispatches agent '$t', but $agents_dir/$t.md does not exist"
        done < <(grep -hoiE 'dispatch[^.]*' "$f" | grep -oE '`[a-z][a-z0-9-]*`' | tr -d '`' | sort -u)
    done
}

check_rule_path_globs() {
    local tracked f globs g path matched
    [ -d "$rules_dir" ] || return 0
    tracked=$(git -C "$root" ls-files --cached --others --exclude-standard)
    for f in "$rules_dir"/*.md; do
        [ -e "$f" ] || continue
        globs=$(awk '
            NR == 1 && $0 != "---" { exit }
            NR > 1 && $0 == "---"  { exit }
            /^paths:/ { inpaths = 1; next }
            inpaths && /^[a-z_]+:/ { inpaths = 0 }
            inpaths && /^[ \t]*-[ \t]*/ {
                v = $0
                sub(/^[ \t]*-[ \t]*/, "", v)
                gsub(/^"|"$/, "", v)
                print v
            }
        ' "$f")
        [ -n "$globs" ] || fail "rule $(basename "$f"): no paths globs in frontmatter. Nothing scopes it"
        [ "$strict_globs" = 1 ] || continue
        while IFS= read -r g; do
            [ -n "$g" ] || continue
            matched=0
            while IFS= read -r path; do
                # shellcheck disable=SC2053  # intentional glob match, not a literal compare
                if [[ "$path" == $g ]]; then
                    matched=1
                    break
                fi
            done <<<"$tracked"
            [ "$matched" = 1 ] || fail "rule $(basename "$f"): paths glob '$g' matches no tracked file"
        done <<<"$globs"
    done
}

check_rule_links() {
    local linked link f rel
    local root_guide="$root/CLAUDE.md"
    [ -f "$root/AGENTS.md" ] && root_guide="$root/AGENTS.md"
    linked=$(grep -oE '\(\.claude/rules/[a-z-]+\.md\)' "$root_guide" 2>/dev/null | tr -d '()' | sort -u)
    while IFS= read -r link; do
        [ -n "$link" ] || continue
        [ -f "$root/$link" ] || fail "the root guide links to '$link', which does not exist"
    done <<<"$linked"
    [ -d "$rules_dir" ] || return 0
    for f in "$rules_dir"/*.md; do
        [ -e "$f" ] || continue
        rel=".claude/rules/$(basename "$f")"
        grep -qx "$rel" <<<"$linked" ||
            fail "$rel is not linked from the root guide. Nothing loads it"
    done
}

collect_agent_names
collect_skill_files

[ ${#agent_names[@]} -gt 0 ] || fail "no agents found in $agents_dir"
[ ${#skill_files[@]} -gt 0 ] || fail "no skills found in $skills_dir"

check_skill_names
check_dangling_dispatches
check_orphaned_agents
check_rule_path_globs
check_rule_links

if [ "$status" = 0 ]; then
    echo "OK: review config consistent: ${#agent_names[@]} agents, ${#skill_files[@]} skills, $(ls -1 "$rules_dir"/*.md 2>/dev/null | wc -l | tr -d ' ') rules"
fi
exit "$status"
