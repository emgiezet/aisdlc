# Read only the candidates selected by retro's repo/date filters.
def archive_paths:
    group_by([.repo_slug, .id])[]
    | max_by([.attempts // 0, .archived_at]).path;

def terminal_failure:
    .phase_log[-1] as $last
    | (if $last.attempt != null and $last.attempt == .attempts then $last
       elif .attempts == 1 and $last.attempt == null then $last | del(.failure_reason)
       else null end)
    | select(.verdict | IN("FAIL", "BLOCKED"));

def failure_bucket:
    (terminal_failure // {}) as $phase
    | if ($phase.name | IN("triage", "root-cause", "implement", "qa", "scope-check", "verify", "ship", "review")) then
        {phase:$phase.name, reason:($phase.failure_reason |
            if IN("limit_exhausted", "missing_tool", "runtime_error", "quality_gate") then . else "unknown" end)}
      else {phase:"unknown", reason:"unknown"} end;

def counts:
    map(select(.status == "failed") | failure_bucket)
    | group_by(.phase)[]
    | "\(.[0].phase): \(group_by(.reason) | map("\(.[0].reason)=\(length)") | join(", "))";

if $mode == "archive-paths" then archive_paths
elif $mode == "counts" then counts
else error("unknown retro report mode") end
