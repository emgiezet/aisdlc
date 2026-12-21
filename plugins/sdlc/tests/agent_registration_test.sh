#!/usr/bin/env bash
# GH-108: test the actual required-files target and both SessionStart payloads.
set -uo pipefail

if ! declare -f ok >/dev/null 2>&1; then
    PASS=0; FAIL=0
    ok()  { printf '  ok    %s\n' "$1"; PASS=$((PASS + 1)); }
    bad() { printf '  FAIL  %s: %s\n' "$1" "$2"; FAIL=$((FAIL + 1)); }
    _AGENT_STANDALONE=1
fi

agent_registration_cases() {
    local root tmp tree path out mode agents marker
    root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd) || return 1
    tmp=$(mktemp -d) || return 1
    tree="$tmp/tree"
    mkdir -p "$tree/plugins/sdlc" "$tmp/full" "$tmp/short/.claude"
    touch "$tmp/short/CLAUDE.md" "$tmp/short/.claude/sdlc.md"
    if [ ! -f "$root/../../Makefile" ]; then
        bad 'required files: Makefile' "$root/../../Makefile not found — run from a repository checkout"
    else
        cp "$root/../../Makefile" "$tree/"
        cp -R "$root"/{commands,skills,agents,templates} "$tree/plugins/sdlc/"
        if out=$(make -C "$tree" --no-print-directory required-files 2>&1) && [[ $out == *agents/sdlc-scribe.md* ]]; then
            ok 'required files: complete installation includes sdlc-scribe'
        else
            bad 'required files: complete installation' "$out"
        fi
        for path in agents/{auto-qa,code-reviewer,sdlc-scribe}.md commands/init.md \
                    skills/spec-authoring/{SKILL.md,agents/eval-set.json} \
                    templates/{trackers/TEMPLATE,browsers/TEMPLATE,verify/TEMPLATE,playbooks/api-endpoint}.md; do
            mv "$tree/plugins/sdlc/$path" "$tmp/held"
            if ! out=$(make -C "$tree" --no-print-directory required-files 2>&1) && [[ $out == *"$path MISSING"* ]]; then
                ok "required files: fails without $path"
            else
                bad "required files: missing $path" "$out"
            fi
            mv "$tmp/held" "$tree/plugins/sdlc/$path"
        done
    fi
    for mode in full short; do
        marker='The pipeline.'
        [ "$mode" = short ] && marker='this repository is initialised'
        out=$(env -u GROK_PLUGIN_ROOT CLAUDE_PLUGIN_ROOT="$root" CLAUDE_PROJECT_DIR="$tmp/$mode" \
            "$root/hooks/session-start" | jq -er '.hookSpecificOutput.additionalContext')
        agents=$(sed -n '/^Agents:/,/^$/p' <<< "$out")
        if [[ $out == *"$marker"* && $agents == *auto-qa*code-reviewer*sdlc-scribe*'only when'*model_roles* ]]; then
            ok "SessionStart ($mode): conditional scribe alongside QA and reviewer"
        else
            bad "SessionStart ($mode)" "$agents"
        fi
    done
    rm -rf "$tmp"
}
agent_registration_cases || bad 'agent registration' 'fixture setup failed'
unset -f agent_registration_cases
if [ "${_AGENT_STANDALONE:-0}" = 1 ]; then
    printf '\n%d passed, %d failed\n' "$PASS" "$FAIL"
    [ "$FAIL" -eq 0 ] || exit 1
fi
