#!/bin/bash
# Download the files of one model at their pinned revision and check every byte.
#   fetch.sh NAME FOLDER            NAME is the first column of models.tsv
#   fetch.sh --check NAME FOLDER    only look: is everything there with the right size?
#   fetch.sh --hash NAME FOLDER     look, and read every file again to compare its hash
# A file that does not match is renamed to .bad and the run stops; nothing is deleted.
set -uo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
mode="get"; case ${1:-} in --check) mode="check"; shift ;; --hash) mode="hash"; shift ;; esac
name=${1:?name a model} folder=${2:?name a folder}
die() { echo "fetch: $*" >&2; exit 1; }
hash_of() { sha256sum <"$1" | cut -c1-64; }

token() { # the Hugging Face login of this user; never printed, never in an argument list
  local file=${HF_TOKEN_PATH:-${HF_HOME:-$HOME/.cache/huggingface}/token}
  [[ -r $file ]] && tr -d '\n' <"$file"
}

found=0
while IFS=$'\t' read -r model _ repo revision path saved bytes sha _ login; do
  [[ $model == "$name" ]] || continue
  found=1 dest=$folder/$saved
  if [[ -f $dest && $(stat -c %s "$dest") == "$bytes" ]]; then
    if [[ $mode == hash && $(hash_of "$dest") != "$sha" ]]; then die "$saved does not match its hash"; fi
    echo "have $saved"; continue
  fi
  [[ $mode == get ]] || die "$saved is missing"
  mkdir -p "$(dirname "$dest")" || die "cannot write to $folder"
  part=$dest.part
  free=$(df --output=avail -B1 "$(dirname "$dest")" | tail -n 1)
  ((free > bytes + 20000000000)) || die "not enough free space for $saved"
  echo "get  $saved ($((bytes / 1000000)) MB)"
  for try in 1 2 3 4 5; do
    # The header goes in through a file descriptor, so other users cannot read it from the process list.
    if [[ $login == yes ]]; then
      [[ -n $(token) ]] || die "$repo needs your login: accept its licence at https://huggingface.co/$repo and run: hf auth login"
      code=$(curl -sSL -C - --retry 5 --retry-delay 5 --speed-limit 10000 --speed-time 60 -w '%{http_code}' -o "$part" \
        -H @<(printf 'Authorization: Bearer %s\n' "$(token)") "https://huggingface.co/$repo/resolve/$revision/$path")
    else
      code=$(curl -sSL -C - --retry 5 --retry-delay 5 --speed-limit 10000 --speed-time 60 -w '%{http_code}' -o "$part" \
        "https://huggingface.co/$repo/resolve/$revision/$path")
    fi
    [[ $code == 401 || $code == 403 ]] && { rm -f "$part"; die "$repo refused access: accept its licence at https://huggingface.co/$repo"; }
    [[ -f $part && $(stat -c %s "$part") -ge $bytes ]] && break
    echo "     try $try stopped early (HTTP $code), going on from there"; sleep 5
  done
  [[ -f $part && $(stat -c %s "$part") == "$bytes" ]] || die "$saved has the wrong size; the partial file stays for the next run"
  sync "$part"
  if [[ $(hash_of "$part") != "$sha" ]]; then mv -f "$part" "$dest.bad"; die "$saved does not match its hash; kept as $dest.bad"; fi
  chmod 644 "$part" && mv -f "$part" "$dest" && echo "ok   $saved"
done <"$here/models.tsv"
((found)) || die "no model called $name in models.tsv"
