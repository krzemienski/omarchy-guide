#!/usr/bin/env bash
# Publish the repositories made by build.py: create each on GitHub, push it, set its topics, and
# print the filled-in form that submits it to the Omarchy theme store. Everything here is PUBLIC, so it only lists what it would
# do until you add --yes.
#   publish.sh --owner LOGIN [--out ~/hyper-theme-store] [--no-submit] [--yes] [NAME...]
set -euo pipefail
out=$HOME/hyper-theme-store owner="" yes=0 submit=1 names=() forms=()
while (($#)); do case $1 in
  --owner) owner=$2; shift ;; --out) out=$2; shift ;; --yes) yes=1 ;; --no-submit) submit=0 ;;
  -h|--help) sed -n '2,6s/^# \{0,1\}//p' "$0"; exit ;; -*) echo "unknown option: $1" >&2; exit 2 ;; *) names+=("$1") ;;
esac; shift; done
[[ $owner ]] || { echo "--owner LOGIN is needed" >&2; exit 2; }
((${#names[@]})) || for d in "$out"/omarchy-*-theme; do n=$(basename "$d"); n=${n#omarchy-}; names+=("${n%-theme}"); done
[[ $(gh api user --jq .login) == "$owner" ]] || { echo "gh is not logged in as $owner" >&2; exit 1; }
enc() { jq -rn --arg v "$1" '$v | @uri'; }
registry=omacom/omarchy-theme-registry
declare -A tags=([hyper-black]="neon pink synthwave" [hyper-ember]="warm orange fire" [hyper-phosphor]="green crt retro"
  [hyper-violet]="violet cyan neon" [hyper-cobalt]="blue amber night" [hyper-gold]="gold warm luxury"
  [hyper-crimson]="red steel moody" [hyper-ice]="cyan cold winter" [hyper-mono]="monochrome minimal white" [hyper-lagoon]="teal coral ocean")
for n in "${names[@]}"; do
  dir=$out/omarchy-$n-theme repo=$owner/omarchy-$n-theme url=https://github.com/$owner/omarchy-$n-theme
  [[ -d $dir/.git ]] || { echo "$dir is missing: run build.py first" >&2; exit 1; }
  title=$(sed -n '1s/^# \(.*\) for Omarchy$/\1/p' "$dir/README.md")
  about=$(sed -n '3s/ One of the ten Hyper themes\.$//p' "$dir/README.md")
  if ((!yes)); then echo "would publish $url ($(du -sh --exclude=.git "$dir" | cut -f1))$( ((submit)) && echo ' and submit it to the store')"; continue; fi
  if gh repo view "$repo" >/dev/null 2>&1; then
    git -C "$dir" remote get-url origin >/dev/null 2>&1 || git -C "$dir" remote add origin "$url.git"
    git -C "$dir" push -u origin main
  else
    gh repo create "$repo" --public --source "$dir" --remote origin --push --description "$about"
  fi
  args=(); for t in omarchy-theme omarchy animated hyper ${tags[$n]:-}; do args+=(--add-topic "$t"); done
  gh repo edit "$repo" "${args[@]}"
  ((submit)) || continue
  # The store's own form, filled in except for the address, whose name GitHub keeps for itself: only the form sets the label that starts its check, and the
  # three declarations on it are for you to read and tick.
  forms+=("https://github.com/$registry/issues/new?template=submit-theme.yml&title=$(enc "Submit: $title")&name=$(enc "$title")"$'\n'"    Repository URL: $url")
done
((yes)) || { echo "nothing was done; add --yes to publish"; exit; }
((${#forms[@]})) || exit 0
echo; echo "Submit each theme to the store: open the link, paste the address, tick the three boxes, press Create."
printf '%s\n' "${forms[@]}"
