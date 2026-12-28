# Rules of ours in a karabiner.json that is otherwise yours. Ours are known by their description. $ours is what
# this setup wrote last, by description: a rule of ours that you edited or deleted since stays that way.
def ours_by_name: map({key: .description, value: .}) | from_entries;
def selected: ([.profiles[]?.selected == true] | index(true)) // 0;
def named: ((.description? // "") | tostring);
def names: [.profiles[]?.complex_modifications?.rules[]? | named];

def apply($want; $ours):
  (if (.profiles | length) == 0 then .profiles = [{name: "Default profile", selected: true}] else . end)
  | selected as $at | names as $there | ($want | ours_by_name) as $new
  # one of ours as we wrote it becomes the new one, or goes when there is none any more; in every profile
  | .profiles |= map(if .complex_modifications.rules? then .complex_modifications.rules |= map(
      named as $d | if $ours[$d] != null and . == $ours[$d] then ($new[$d] // empty) else . end) else . end)
  | [.profiles[$at].complex_modifications.rules[]? | named] as $have
  | ($want | map(select(.description as $d
      | ($have | index($d)) == null and ($ours[$d] == null or ($there | index($d)) != null)))) as $missing
  | if $missing == [] then . else .profiles[$at].complex_modifications.rules += $missing end;

# True when a rule of ours is not in force as we would write it: you edited or deleted it.
def yours($want): selected as $at | [.profiles[$at].complex_modifications.rules[]?] as $have
  | any($want[]; . as $r | ($have | index([$r])) == null);

# Out of every profile, except what you edited. Also what is ours but in no record, from a run that was cut short.
def undo($want; $ours): ($want | ours_by_name) as $new | .profiles |= map(if .complex_modifications.rules? then
  .complex_modifications.rules |= map(named as $d | select(($ours[$d] == null or . != $ours[$d]) and . != $new[$d])) else . end);
