# Settings of ours in a JSON object that is otherwise yours, setting by setting.
# $deep: a setting may sit inside objects; otherwise only the names at the top count.
def leaves($deep):
  def walk($at): if type == "object" and length > 0 then keys_unsorted[] as $k | .[$k] | walk($at + [$k]) else $at end;
  if $deep then [walk([])] else [keys_unsorted[] | [.]] end;
def at($p): try getpath($p) catch null;

# Ours go in, except where you changed one since ($ours is what this setup wrote last).
def apply($want; $ours; $deep):
  reduce ($want | leaves($deep))[] as $p (.;
    if ($ours | at($p)) != null and at($p) != ($ours | at($p)) then . else setpath($p; $want | getpath($p)) end);

# What was there before each of ours, noted when it is first set.
def remember($want; $ours; $was; $deep):
  . as $now | reduce ($want | leaves($deep))[] as $p ($was;
    if ($ours | at($p)) != null or at($p) != null or ($now | at($p)) == null then . else setpath($p; $now | getpath($p)) end);

# Each one that is still ours goes back to what it was, or goes.
def undo($ours; $was; $deep):
  reduce ($ours | leaves($deep))[] as $p (.;
    if at($p) != ($ours | at($p)) then .
    elif ($was | at($p)) != null then setpath($p; $was | getpath($p))
    else delpaths([$p]) | reduce range(($p | length) - 1; 0; -1) as $n (.; if at($p[:$n]) == {} then delpaths([$p[:$n]]) else . end) end);
