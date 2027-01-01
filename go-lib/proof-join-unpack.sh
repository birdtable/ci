#!/usr/bin/env bash
# proof-join-unpack: takes the one file out of each archive go-lib/proof-join-take.sh downloaded. What is in an archive
# was written by the proving run, so this step has no token, and nothing from an archive is run, sourced or used as a
# path. Its page: docs/proof-join.md.
#
# An archive has to hold exactly one entry: a plain file with the name proofs gives, and no folder in that name.
# Entries are counted, not names, so two entries of one name are red. The file is written here, under a path of this
# script's own, and the count of its bytes stops the writing at the limit, whatever size the archive claims.
#
# In (environment): STATE (the folder with proof-run.json and archives/). Needs unzip.
# Out: $STATE/parts/<artifact>/<file>, or exit 1.
set -uo pipefail
here=$(dirname "${BASH_SOURCE[0]}")
# shellcheck source=go-lib/proof-join-lib.sh
. "$here/proof-join-lib.sh"

max_file=20971520  # bytes of one file
max_all=104857600  # bytes of all files together

command -v unzip >/dev/null || refuse "unzip is not on PATH: run this job on ubuntu-latest"
list=$(chosen '.artifact, .file') || refuse "there is no list of artifacts to unpack"
mkdir "$STATE/parts" || refuse "could not make a folder for the files"
names=$STATE/names

all=0
while IFS=$'\t' read -r artifact file; do
  zip=$STATE/archives/$artifact.zip
  if [ ! -f "$zip" ] || [ -L "$zip" ]; then refuse "there is no archive of $artifact"; fi
  # One line an entry. unzip lists the entries that are there, not the number the archive gives, and a warning of
  # its, for an archive that is not in order, is red too.
  unzip -Z -1 "$zip" >"$names" 2>/dev/null </dev/null || refuse "the archive of $artifact is not a zip file that can be listed"
  n=$(($(wc -l <"$names")))
  [ "$n" -eq 1 ] || refuse "the archive of $artifact holds $n entries, and it is one file, $file"
  printf '%s\n' "$file" | cmp -s - "$names" ||
    refuse "the archive of $artifact holds '$(head -c 200 "$names" | LC_ALL=C tr -c ' -~' '?')', not the file $file"
  # The entry's type is the first character of its line: - is a plain file, l a link, d a folder.
  line=$(unzip -Z -s "$zip" "$file" 2>/dev/null </dev/null) || refuse "the archive of $artifact is not a zip file that can be listed"
  [[ $line == -* ]] || refuse "$file in the archive of $artifact is not a plain file"

  most=$((max_all - all))
  [ "$most" -le "$max_file" ] || most=$max_file
  mkdir "$STATE/parts/$artifact" || refuse "could not make a folder for the files of $artifact"
  out=$STATE/parts/$artifact/$file
  unzip -p "$zip" </dev/null 2>/dev/null | head -c $((most + 1)) >"$out"
  ends=("${PIPESTATUS[@]}")
  size=$(($(wc -c <"$out")))
  if [ "$size" -gt "$most" ]; then
    refuse "$file in the archive of $artifact is over the limit: $max_file bytes a file, and $max_all for all files together"
  fi
  [ "${ends[0]}" = 0 ] || refuse "$file in the archive of $artifact could not be unpacked whole"
  [ "${ends[1]}" = 0 ] || refuse "could not write $file of $artifact"
  all=$((all + size))
  say "$artifact/$file: $size bytes"
done <<<"$list"
rm -f "$names"
say "$all bytes unpacked"
