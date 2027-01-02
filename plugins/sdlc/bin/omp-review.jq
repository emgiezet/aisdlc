# Read the actual implementers, not phase defaults. A gateway does not change model family.
def family:
  ascii_downcase |
  if test("(^|[/.])claude([-.:]|$)") then "anthropic"
  elif test("(^|[/.])(gpt|o[134]|codex)([-.:]|$)") then "openai"
  elif test("(^|[/.])grok([-.:]|$)") then "xai"
  elif test("(^|/)gemini[-.]|^ollama(-cloud)?/.+") then "other"
  else error("unknown implementation model: \(.)") end;

(if length == 0 then error("missing implementation model") else map(family) | unique end) as $authors |
["openai-codex/gpt-6.2-sol", "anthropic/claude-sonnet-5-6", "xai-oauth/grok-4.7"] |
map(select(family as $f | $authors | index($f) == null))[:2] as $models |
if $models == [] then error("all reviewer families contributed to implementation") else
  {enabledModels: $models,
   modelRoles: {default: $models[0], auditor: $models[0]},
   contextPromotion: {enabled: false},
   retry: {fallbackChains: (reduce range($models|length) as $i
     ({}; .[$models[$i]] = $models[$i+1:]))}}
end
