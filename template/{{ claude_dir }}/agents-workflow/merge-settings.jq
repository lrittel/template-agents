# Deep-merges the agent workflow's settings fragment ($fragment[0]) into an
# existing .claude/settings.json (the input), without dropping anything:
#
# - objects merge key by key; existing keys keep their order, new keys follow,
# - arrays keep their existing entries and append the fragment's missing ones,
#   so permission rules and hook entries are never duplicated,
# - for two scalars, the fragment wins.
#
# Running it twice gives the same result as running it once.

def merge($a; $b):
  if ($a | type) == "object" and ($b | type) == "object" then
    reduce (($a | keys_unsorted) + (($b | keys_unsorted) - ($a | keys_unsorted)))[] as $k
      ({};
       .[$k] = if ($a | has($k)) and ($b | has($k)) then merge($a[$k]; $b[$k])
               elif ($a | has($k)) then $a[$k]
               else $b[$k]
               end)
  elif ($a | type) == "array" and ($b | type) == "array" then
    $a + ($b - $a)
  else
    $b
  end;

merge(.; $fragment[0])
