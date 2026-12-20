#!/usr/bin/env bash
# Opt-in Claude Code trigger eval. Each query gets an empty project (full SessionStart
# banner), disposable home and only the Skill tool. Never persist the event stream.
set -uo pipefail

REPO_ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
PLUGIN_DIR="$REPO_ROOT/plugins/sdlc"
SKILLS_DIR="$PLUGIN_DIR/skills"
PLUGIN_NAME=$(jq -er .name "$PLUGIN_DIR/.claude-plugin/plugin.json")
OUT_ROOT="${TMPDIR:-/tmp}/aisdlc-skill-triggers"

die() { printf 'skill-triggers: %s\n' "$1" >&2; exit 2; }

# Only assistant tool_use blocks are evidence. Ignore plain CLI diagnostics, not
# broken event objects or an empty stream masquerading as a negative example.
extract_observation() {
    jq -Rsc --arg plugin "$PLUGIN_NAME" --arg skill "$1" '
        split("\n") | map(select(test("^\\s*\\{")) | try fromjson catch null) as $events
        | [$events[] | select(.type=="system" and .subtype=="init")] as $starts
        | $starts[0] as $init
        | (($init.skills // []) + ($init.slash_commands // [])) as $available
        | ($plugin+":"+$skill) as $qualified
        | [$events[] | select(.type=="result")] as $results
        | [$events[] | select(.type=="assistant")] as $turns
        | [$turns[].message.content[]? | select(.type=="tool_use" and .name=="Skill") | .input.skill] as $calls
        | {observed: ([$calls[] | strings | select(test("^[a-zA-Z0-9_-]+(:[a-zA-Z0-9_-]+)*$"))
                       | ltrimstr($plugin+":")] | unique),
           reason: (if $init==null then "truncated"
             elif (($init.tools // []) | index("Skill"))==null then "unsupported_runtime"
             # Claude also enumerates its own built-ins in a pristine home.
             elif [$init.plugins[]? | select(.path!="builtin" or .source!=(.name+"@builtin")) | .name] != [$plugin]
                  or any($init.tools[]; .!="Skill") then "not_isolated"
             elif ($available | index($qualified))==null then "skill_not_loaded"
             elif ($results|length)==0 then "truncated"
             elif $results[0].subtype!="success" or $results[0].is_error!=false
                  or ($results[0].terminal_reason // "completed")!="completed" then "run_error"
             elif ($starts|length)!=1 or ($results|length)!=1 or ($turns|length)==0
                  or any($events[]; .==null) or any($turns[]; (.message.content|type)!="array" or (.message.content|length)==0)
                  or any($calls[]; type!="string" or (test("^[a-zA-Z0-9_-]+(:[a-zA-Z0-9_-]+)*$")|not))
             then "invalid_stream"
             elif ($available|index($skill))!=null and ($calls|index($skill))!=null
                  and ($calls|index($qualified))==null then "ambiguous_skill"
             else null end)}'
}

# Reuse the same decision rule when validating an offline replay.
SCORE='def score:
    .skill as $target |
    if .reason!=null then "unscorable"
    elif (.observed | index($target))!=null then (if .should_trigger then "TP" else "FP" end)
    else (if .should_trigger then "FN" else "TN" end) end;'

report() {
    local file=$1
    [ -s "$file" ] || die 'no observations to classify'
    [ -s "$file.manifest.json" ] || die "missing run manifest: $file.manifest.json"
    jq -Rnr --arg file "$file" --slurpfile manifest "$file.manifest.json" "$SCORE"'
        def valid:
            keys==["case","model","observed","outcome","reason","runtime","runtime_version","set","should_trigger","skill","skills","ts"]
            and (.skill|test("^[a-z0-9-]+$")) and (.skill as $s | .case | test("^"+$s+"#[0-9]+$"))
            and (.observed|type)=="array" and all(.observed[]; test("^[a-zA-Z0-9_-]+(:[a-zA-Z0-9_-]+)*$"))
            and (.should_trigger|type)=="boolean" and .runtime=="claude"
            and (.reason==null or (.reason|test("^[a-z_]+$"))) and .outcome==score;
        def row($name): [$name, (["TP","FP","FN","TN","unscorable"][] as $o | map(select(.outcome==$o)) | length)] | @tsv;
        def invalid($message): "skill-triggers: \($file): \($message)\n" | halt_error(2);
        ($manifest[0]) as $plan
        | if ($manifest|length)!=1 then invalid("invalid manifest") else . end
        | if (try ($plan.sets | type=="object" and length>0 and
                 all(.[]; (.labels|type)=="array" and (.labels|length)>0 and all(.labels[]; type=="boolean")))
              catch false) then . else invalid("invalid case list") end
        | [inputs | (try fromjson catch null)
          | if (try valid catch false) then .
            else "skill-triggers: \($file):\(input_line_number) is not an observation record\n" | halt_error(2) end
        ] as $all
        | if ($all|length)!=([$plan.sets[].labels|length]|add) then invalid("incomplete or extra observations")
          elif ($all|unique_by(.case)|length)!=($all|length) then invalid("duplicate case")
          elif any($all[];
              $plan.sets[.skill] as $set |
              (.case|split("#")[1]|tonumber) as $index |
              .case!="\(.skill)#\($index)" or .should_trigger!=$set.labels[$index] or .set!=$set.digest
              or .model!=$plan.model or .runtime_version!=$plan.runtime_version or .skills!=$plan.skills)
          then invalid("case or metadata differs from manifest") else . end
        | "SKILL\tTP\tFP\tFN\tTN\tUNSCORABLE",
          ($all | group_by(.skill)[] | row(.[0].skill)), ($all | row("total")),
          "misses:", ($all[] | select(.outcome=="FP" or .outcome=="FN") | "\(.case)  \(.outcome)  observed: \(.observed|join(","))"),
          "unscorable:", ($all[] | select(.reason!=null) | "\(.case)  \(.reason)"),
          "observations: \($file)",
          (if any($all[]; .outcome!="TP" and .outcome!="TN") then "" | halt_error(1) else empty end)' < "$file"
}

# Keep the API key out of argv and discard inherited project, plugin and tracker settings.
isolated_claude() (
    local key
    while IFS= read -r key; do
        case "$key" in
            PATH|ANTHROPIC_API_KEY|ANTHROPIC_BASE_URL|HTTPS_PROXY|NO_PROXY) ;;
            *) export -n "${key?}" ;;
        esac
    done < <(compgen -e)
    export HOME="$PWD/.." CLAUDE_CONFIG_DIR="$PWD/../.claude" TMPDIR="$PWD/.."
    export CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC=1 DISABLE_AUTOUPDATER=1 ENABLE_TOOL_SEARCH=false
    exec timeout -k 5 "$TIMEOUT" claude "$@" </dev/null 2>/dev/null
)

observe() (
    local work observation rc
    work=$(mktemp -d) || exit 2
    trap 'rm -rf "$work"' EXIT
    mkdir "$work/cwd" && cd "$work/cwd" || exit 2
    observation=$({
        isolated_claude -p --plugin-dir "$PLUGIN_DIR" --model "$MODEL" \
            --output-format stream-json --verbose --tools Skill --allowedTools Skill \
            --permission-mode dontAsk --strict-mcp-config --setting-sources project \
            --no-session-persistence --max-budget-usd "$BUDGET" "$2"
        printf '%d' "$?" > "$work/rc"
    } | extract_observation "$1" 2>/dev/null) || observation='{"observed":[],"reason":"invalid_stream"}'
    rc=$(<"$work/rc") || exit 2
    jq -c --arg rc "$rc" 'if $rc=="124" or $rc=="137" then .reason="timeout"
        elif $rc!="0" and .reason==null then .reason="run_error" else . end' <<< "$observation"
)

main() (
    local MODEL='' BUDGET=0.25 TIMEOUT=120 filter='' out='' version skills setfile digest skill id expected query observation count=0
    local -a selected=()
    if [ "${1:-}" = --classify ] && [ "$#" = 2 ]; then report "$2"; exit $?; fi
    while [ "$#" -gt 0 ]; do
        [ "$#" -ge 2 ] || die "missing value for $1"
        case "$1" in
            --model) MODEL=$2 ;;
            --skill) filter=$2; [ -n "$filter" ] || die 'empty skill selection' ;;
            --budget) BUDGET=$2 ;;
            --timeout) TIMEOUT=$2 ;;
            --out) out=$2 ;;
            *) die "unknown option: $1" ;;
        esac
        shift 2
    done
    [ -n "$MODEL" ] || die '--model is required (this run calls a paid model)'
    [[ $MODEL =~ ^[a-zA-Z0-9][a-zA-Z0-9._:-]*$ ]] || die 'invalid model'
    [[ $TIMEOUT =~ ^[1-9][0-9]*$ ]] || die 'timeout must be positive seconds'
    [[ $BUDGET =~ ^[0-9]+([.][0-9]+)?$ && $BUDGET =~ [1-9] ]] || die 'budget must be positive USD'
    for cmd in claude timeout; do command -v "$cmd" >/dev/null || die "$cmd not found"; done
    if [ -n "$filter" ]; then
        [[ $filter =~ ^[a-z0-9-]+(,[a-z0-9-]+)*$ ]] || die 'invalid skill selection'
        IFS=, read -ra selected <<< "$filter"
    else
        for setfile in "$SKILLS_DIR"/*/agents/eval-set.json; do
            skill=${setfile#"$SKILLS_DIR/"}; selected+=("${skill%%/*}")
        done
    fi
    # Validate the entire selection before spending anything. Snapshot the rows in memory.
    local -a cases=() hashes=() sets=()
    local rows row selection seen=','
    for skill in "${selected[@]}"; do
        [[ $seen != *",$skill,"* ]] || die "duplicate skill: $skill"
        seen+="$skill,"
        setfile="$SKILLS_DIR/$skill/agents/eval-set.json"
        [ -f "$setfile" ] || die "unknown skill: $skill"
        rows=$(jq -ce 'if type=="array" and length>0 then to_entries[] else error("empty set") end' "$setfile") || die "invalid set: $skill"
        digest=$(sha256sum < "$setfile" | cut -c1-16) || die 'cannot digest set'
        selection=$(jq -sc --arg s "$skill" --arg digest "$digest" \
            '{($s):{digest:$digest,labels:map(.value.should_trigger)}}' <<< "$rows") || die "cannot snapshot $skill"
        sets+=("$selection")
        while IFS= read -r row; do
            id="$skill#$(jq -r .key <<< "$row")"
            jq -e '.value | (.should_trigger|type)=="boolean" and (.query|type)=="string" and (.query|test("^\\s*[-/]|^\\s*$|\u0000")|not)' <<< "$row" >/dev/null || die "invalid case: $id"
            cases+=("$skill:$row"); hashes+=("$digest"); count=$((count+1))
        done <<< "$rows"
    done
    [ -n "${ANTHROPIC_API_KEY:-}" ] || die 'set ANTHROPIC_API_KEY for the isolated CLI'
    skills=$(cd "$SKILLS_DIR" && find . -type f -print0 | sort -z | xargs -0 sha256sum | sha256sum | cut -c1-16) || die 'cannot digest skills'
    version=$(work=$(mktemp -d) || exit 2
        trap 'rm -rf "$work"' EXIT
        mkdir "$work/cwd" && cd "$work/cwd" && isolated_claude --version | awk 'NR==1 {print $1}'
    ) || die 'cannot identify Claude Code'
    [[ $version =~ ^[a-zA-Z0-9._-]+$ ]] || die 'invalid Claude Code version'
    umask 077
    if [ -z "$out" ]; then
        mkdir -p "$OUT_ROOT" || die 'cannot create output directory'
        out="$OUT_ROOT/$(date -u +%Y%m%dT%H%M%SZ)-$MODEL.jsonl"
    fi
    (set -C; : > "$out") || die "cannot create new output: $out"
    # Freeze the entire selection before the first call. A valid prefix is not a run.
    (set -C; printf '%s\n' "${sets[@]}" | jq -sc --arg model "$MODEL" --arg version "$version" \
        --arg skills "$skills" '{model:$model,runtime_version:$version,skills:$skills,sets:add}' \
        > "$out.manifest.json") || die "cannot create run manifest: $out.manifest.json"
    printf '%d cases × $%s cap per case ($%s combined)\n' "$count" "$BUDGET" "$(awk -v n="$count" -v b="$BUDGET" 'BEGIN {print n*b}')"
    local i
    for i in "${!cases[@]}"; do
        skill=${cases[i]%%:*}; row=${cases[i]#*:}
        id="$skill#$(jq -r .key <<< "$row")"
        expected=$(jq -r .value.should_trigger <<< "$row")
        query=$(jq -r .value.query <<< "$row")
        observation=$(observe "$skill" "$query") || die "cannot observe $id"
        jq -c --arg case "$id" --arg target "$skill" --argjson expected "$expected" \
            --arg model "$MODEL" --arg version "$version" --arg skills "$skills" --arg set "${hashes[i]}" \
            "$SCORE"'. + {case:$case,skill:$target,should_trigger:$expected,model:$model,runtime:"claude",
                runtime_version:$version,skills:$skills,set:$set,ts:(now|todateiso8601)} | .outcome=score' \
            <<< "$observation" >> "$out" || die "cannot record $id"
    done
    report "$out"
)

[ "${BASH_SOURCE[0]:-$0}" = "$0" ] || return 0
main "$@"
