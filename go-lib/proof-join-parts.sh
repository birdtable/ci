#!/usr/bin/env bash
# proof-join-parts: holds the files the job join downloaded to what the job fetch named. It runs before the caller's
# repository is checked out, so no code of the caller's has run on the machine yet. Its page: docs/proof-join.md.
#
# In (environment): PARTS (the folder the download filled), SUMS (the output of go-lib/proof-join-hand.sh, from the
# job's outputs).
# Out: exit 1 unless PARTS holds each file SUMS names, a plain file with that sha256, and nothing else.
set -uo pipefail
here=$(dirname "${BASH_SOURCE[0]}")
# shellcheck source=go-lib/proof-join-lib.sh
. "$here/proof-join-lib.sh"

list=$(jq -r 'if type == "array" and length > 1 and ([.[].path] | length == (unique | length) and any(. == "proof-run.json"))
    and all(.[]; (.path | test("\\A(proof-run\\.json|[A-Za-z0-9_.][A-Za-z0-9._-]*/[A-Za-z0-9_.][A-Za-z0-9._-]*)\\z"))
      and (.path | test("(\\A|/)[.]+(/|\\z)") | not) and (.sha256 | test("\\A[0-9a-f]{64}\\z")))
  then .[] | [.path, .sha256] | @tsv else error("shape") end' <<<"${SUMS:-}" 2>/dev/null) || list=
[ -n "$list" ] || refuse "the job fetch named no files with their sums"
if [ ! -d "${PARTS:-}" ] || [ -L "$PARTS" ]; then refuse "the files of the job fetch are not there"; fi

want=0
while IFS=$'\t' read -r path sum; do
  folder=${path%/*}
  if [ "$folder" != "$path" ]; then
    if [ ! -d "$PARTS/$folder" ] || [ -L "$PARTS/$folder" ]; then refuse "$path is not among the files that came"; fi
    want=$((want + 1))
  fi
  if [ ! -f "$PARTS/$path" ] || [ -L "$PARTS/$path" ]; then refuse "$path is not among the files that came"; fi
  got=$(sha256_of "$PARTS/$path")
  [ "$got" = "$sum" ] || refuse "$path came with the sha256 $got, and the job fetch named $sum"
  want=$((want + 1))
done <<<"$list"

# Each named file is there, in a folder of its own, so one entry more is one nobody named.
have=$(($(find "$PARTS" -mindepth 1 -print0 | tr -cd '\0' | wc -c)))
[ "$have" -eq "$want" ] || refuse "$have files and folders came, and the job fetch named $want"
say "$(grep -c . <<<"$list") files, each with the sha256 the job fetch named"
