#!/usr/bin/env bash
# GH-109: exercise a standalone installation against both routers and a hand-edited copy.
set -uo pipefail

router_check_cases() (
    set -e
    plugin=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
    repo=$(cd "$plugin/../.." && pwd)
    tmp=$(mktemp -d)
    trap 'rm -rf "$tmp"' EXIT
    install="$tmp/installed sdlc"
    project="$tmp/consumer"
    mkdir -p "$install/bin" "$tmp/source/.claude"
    cp "$plugin/bin/router-check" "$install/bin/"
    cp -R "$plugin/commands" "$install/"
    cp "$repo/CLAUDE.md" "$tmp/source/"
    cp -R "$repo/.claude/playbooks" "$tmp/source/.claude/"
    cd "$tmp"
    fingerprint() { find "$1" -type f -print0 | sort -z | xargs -0 sha256sum | sha256sum; }
    check() {
        local before out rc=0
        before=$(fingerprint "$1")
        out=$("$install/bin/router-check" "$1" 2>&1) || rc=$?
        if [ "$rc" != "$2" ] || ! grep -Fq "$3" <<< "$out" || [ "$before" != "$(fingerprint "$1")" ] ||
            [ "$(grep -c '^MISSING' <<< "$out")" != "${4:-0}" ]; then
            printf 'Expected rc=%s, %s and no edits; got rc=%s:\n%s\n' "$2" "$3" "$rc" "$out" >&2
            exit 1
        fi
    }
    check "$tmp/source" 0 '12 rows · 7 files (0 missing) · 4 commands (0 unknown) · 1 fallback'
    make -C "$repo" templates TARGET="$project" >/dev/null
    [ -z "$(ls -A "$project/.claude/rules")" ]
    check "$project" 1 'MISSING  file      .claude/playbooks/<name>.md' 1
    router="$project/CLAUDE.md"
    awk '/<name>\.md/ {sub(/<name>/, ++i == 1 ? "api-endpoint" : "db-change")} {print}' "$router" > base
    cp base "$router"
    check "$project" 0 'ok       command   /sdlc:review'
    mv "$project/.claude/playbooks/testing.md" held
    check "$project" 1 'MISSING  file      .claude/playbooks/testing.md' 1
    mv held "$project/.claude/playbooks/testing.md"
    mkdir -p "$project/commands" "$project/docs"
    touch "$project/commands/reveiw.md"
    sed 's|/sdlc:review|/sdlc:reveiw|' base > "$router"
    check "$project" 1 'UNKNOWN  command   /sdlc:reveiw'
    sed 's|review <pr#>|review <pr#> --adversarial /sdlc:not-a-destination|' base > "$router"
    check "$project" 0 '6 commands (0 unknown)'
    sed 's|/sdlc:review <pr#>|/deploy|' base > "$router"
    check "$project" 0 'skipped  command   /deploy'
    sed 's|.claude/playbooks/testing.md|docs/runbook.md|' base > "$router"
    touch "$project/docs/runbook.md"
    check "$project" 0 'ok       file      docs/runbook.md'
    rm "$project/docs/runbook.md"
    check "$project" 1 'MISSING  file      docs/runbook.md' 1
    sed 's|run `/sdlc:review <pr#>`||' base > "$router"
    check "$project" 1 'NO-DEST  row       Review a pull request'

    # GH-109 regressions: the last position alone never makes a fallback.
    sed 's|this file plus the `.claude/rules/` file for the paths you touch||' base > "$router"
    check "$project" 1 'NO-DEST  row       Anything else'
    sed 's|this file plus the `.claude/rules/` file for the paths you touch|TODO|' base > "$router"
    check "$project" 1 'NO-DEST  row       Anything else'
    sed 's|Anything else|Forgotten task|' base > "$router"
    check "$project" 1 'NO-DEST  row       Forgotten task'
    sed 's|this file plus the `.claude/rules/` file for the paths you touch|.claude/playbooks/typo.md|' base > "$router"
    check "$project" 1 'NO-DEST  row       Anything else'
    sed 's|this file plus the `.claude/rules/` file for the paths you touch|run `/sdlc:reveiw`|' base > "$router"
    check "$project" 1 'UNKNOWN  command   /sdlc:reveiw'
    awk '{print} /Anything else/ {print "| Later task | `.claude/playbooks/testing.md` |"}' base > "$router"
    check "$project" 1 'NO-DEST  row       Anything else'

    # A manually translated fallback opts in explicitly, never just by being last.
    sed -e 's|Anything else|Other unmatched work|' \
        -e 's|this file plus the `.claude/rules/` file for the paths you touch|Follow root instructions and path-scoped rules. <!-- router-check: fallback -->|' base > "$router"
    check "$project" 0 'ok       fallback  (row: Other unmatched work)'
    awk '{print} /Other unmatched work/ {print "| Later task | `.claude/playbooks/testing.md` |"}' "$router" > marked
    cp marked "$router"
    check "$project" 1 'NO-DEST  row       Other unmatched work'
    sed 's|this file plus the `.claude/rules/` file for the paths you touch|<!-- router-check: fallback -->|' base > "$router"
    check "$project" 1 'NO-DEST  row       Anything else'

    # A primary file cannot be hidden by an incidental command in its explanation.
    sed 's|`.claude/playbooks/testing.md`|`.claude/playbooks/testing.md` (for example run `/sdlc:not-a-destination`)|' base > "$router"
    check "$project" 0 'ok       file      .claude/playbooks/testing.md'
    mv "$project/.claude/playbooks/testing.md" held
    check "$project" 1 'MISSING  file      .claude/playbooks/testing.md' 1
    mv held "$project/.claude/playbooks/testing.md"
    sed 's|`.claude/playbooks/testing.md`|`.claude/playbooks/testing.md` for examples of /sdlc:not-a-destination|' base > "$router"
    check "$project" 0 'ok       file      .claude/playbooks/testing.md'
    sed 's|`.claude/playbooks/testing.md`|See /sdlc:review for examples|' base > "$router"
    check "$project" 1 'NO-DEST  row       Write or fix tests'
    sed 's|review <pr#>|review <pr#> docs/missing.md /sdlc:not-a-destination|' base > "$router"
    check "$project" 0 '6 commands (0 unknown)'
    sed 's|review <pr#>|review <pr#> --instructions .claude/playbooks/missing.md|' base > "$router"
    check "$project" 0 '6 commands (0 unknown)'

    # Multiple explicit destinations are errors, not an arbitrary first match.
    sed 's|`.claude/playbooks/testing.md`|`.claude/playbooks/testing.md` and `docs/other.md`|' base > "$router"
    check "$project" 1 'NO-DEST  row       Write or fix tests'
    sed 's|`.claude/playbooks/testing.md`|`.claude/playbooks/testing.md` or run `/sdlc:review`|' base > "$router"
    check "$project" 1 'NO-DEST  row       Write or fix tests'
    sed 's|run `/sdlc:review <pr#>`|run `/sdlc:review <pr#>` or `.claude/playbooks/testing.md`|' base > "$router"
    check "$project" 1 'NO-DEST  row       Review a pull request'
    sed 's|run `/sdlc:review <pr#>`|run `/sdlc:review <pr#>` or run `/sdlc:spec`|' base > "$router"
    check "$project" 1 'NO-DEST  row       Review a pull request'

    printf '# Project\n' > "$router"
    check "$project" 2 'no "## Task Router" table'
    rm "$router"
    check "$project" 2 'CLAUDE.md not found'
)
router_check_cases
_router_rc=$?
if [ "$_router_rc" -eq 0 ]; then
    ok 'router-check: project files, installed commands, fallback and read-only diagnostics'
else
    bad 'router-check' 'consumer fixture failed'
fi
unset -f router_check_cases
unset _router_rc
