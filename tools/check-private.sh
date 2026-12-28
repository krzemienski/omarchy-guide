#!/bin/bash
# Refuse anything personal or secret in the files git would publish. Runs before every commit.
#   tools/check-private.sh            check the tracked and staged files
# Your own values come from ~/.config/omarchy-setup/private.conf and are searched, never printed.
set -uo pipefail
cd "$(dirname "$(readlink -f "$0")")/.." || exit 2
bad=0
files() { git ls-files -z --cached --others --exclude-standard; }
look() { # WHAT PATTERN [GREP-OPTION]
  local hits; hits=$(files | xargs -0 grep -InE "${3:--e}" "$2" 2>/dev/null | grep -v '^tools/check-private.sh:' | grep -vE "${4:-^$}" | cut -d: -f1,2 | head -20)
  [[ -z $hits ]] || { printf '%s:\n%s\n' "$1" "$hits"; bad=1; }
}
look "a home folder" "/home/$USER\b|/home/[a-z]+/omarchy-guide|/Users/[a-z]+/"
look "a private key" "BEGIN [A-Z ]*PRIVATE KEY"
look "an e-mail address" "[A-Za-z0-9._%+-]+@[A-Za-z0-9-]+\.(com|net|org|dev|io|ski|local)\b"
look "a public IP address" "\b(1[0-9]{0,2}|2[0-4][0-9]|25[0-5]|[1-9][0-9]?)\.([0-9]{1,3}\.){2}[0-9]{1,3}\b.*(ssh|host|relay)|(ssh|host|relay)[^#]*\b([1-9][0-9]{1,2}\.){1}([0-9]{1,3}\.){2}[0-9]{1,3}\b" -e '127\.0\.0\.1'
look "the owner's planning folders" "\.planning/|e2e-evidence|vmlab"
conf=${XDG_CONFIG_HOME:-$HOME/.config}/omarchy-setup/private.conf
if [[ -r $conf ]]; then
  while IFS='=' read -r name value; do
    value=${value#[\"\']}; value=${value%[\"\']}
    [[ ${#value} -ge 5 && $name != \#* ]] || continue
    hits=$(files | xargs -0 grep -IlF -- "$value" 2>/dev/null)
    [[ -z $hits ]] || { printf 'your %s is in:\n%s\n' "$name" "$hits"; bad=1; }
  done <"$conf"
fi
if command -v gitleaks >/dev/null; then
  copy=$(mktemp -d); trap 'rm -rf "$copy"' EXIT
  # With tar, because a Mac's cp cannot keep the folders; and a copy that is not whole must not pass.
  list=$copy.list
  files | tr '\0' '\n' | grep -vE '\.(mp4|png|jpe?g|webp|vsix)$' | while IFS= read -r f; do [[ ! -f $f ]] || printf '%s\n' "$f"; done >"$list"
  tar -cf - -T "$list" | tar -xf - -C "$copy"
  want=$(grep -c . "$list"); got=$(find "$copy" \( -type f -o -type l \) | grep -c .); rm -f "$list"
  [[ $want == "$got" ]] || { echo "only $got of $want files could be searched for keys"; bad=1; }
  gitleaks dir --no-banner --redact -v "$copy" >"$copy.log" 2>&1 || { sed "s|$copy/||" "$copy.log" | grep -E "File|RuleID|leaks" ; bad=1; }
  rm -f "$copy.log"
fi
((bad == 0)) && echo "nothing private found in $(files | tr -cd '\0' | wc -c) files"
exit $bad
