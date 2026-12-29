# Merges the agent workflow's settings fragment ($fragment[0]) into an existing
# .claude/settings.json (the input). $installed records the array entries that
# earlier runs added, in the fragment's shape. Outputs {settings, installed}.
#
# - An entry in $installed that the fragment no longer has is removed.
# - objects merge key by key; existing keys keep their order, new keys follow,
# - arrays keep their existing entries and append the fragment's missing ones,
#   so permission rules and hook entries are never duplicated,
# - for two scalars, the fragment wins.
#
# Only entries that were missing when a run added them are recorded, so one the
# project (or its project template) already had is never removed. One it adds
# later, identical to a recorded entry, can't be told apart and goes with it.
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

# The paths of the arrays that are not themselves inside an array.
def array_paths: paths(type == "array") | select(all(.[]; type == "string"));

def entries($path): getpath($path) // [];

. as $current
| $fragment[0] as $new
| reduce ($installed | array_paths) as $p
    (.;
     if getpath($p) == null then .
     else setpath($p; getpath($p) - (($installed | entries($p)) - ($new | entries($p))))
     end)
| {
    settings: merge(.; $new),
    installed: (
      reduce ($new | array_paths) as $p
        ({};
         setpath($p;
           [($new | getpath($p))[]
            | select(IN(($installed | entries($p))[]) or (IN(($current | entries($p))[]) | not))]))
    )
  }
