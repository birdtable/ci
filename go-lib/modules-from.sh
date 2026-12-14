#!/usr/bin/env bash
# go-lib's modules-from: the caller's module folders, read from the checked-out commit, in the form
# the modules setting takes. Its page: docs/go-lib.md, "modules-from".
#
# In (environment): MODULES_FROM, one of:
#   go.work           the use lines of the caller's go.work (a single use line or a block, ./ stripped)
#   a file's path     one module folder a line; blank lines and # comments are skipped
#   a glob            such as plugins/*/go.mod: each matched go.mod's folder, sorted; . only when
#                     the glob matches go.mod itself (* and ? only: no ** or {})
# Run in the caller's checkout. Out: the JSON list of folders on stdout, or exit 1 with one
# "go-lib: refused: ..." line on a path outside the repository, a folder that is not there, a go.work
# that does not parse, a file that is not there, or an empty result.
set -euo pipefail
# shellcheck source=go-lib/lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

refuse() { red "go-lib: refused: $*"; }

from=${MODULES_FROM:-}
[ -n "$from" ] || refuse "modules-from is empty"

inside() { # $1 a path of the repository, as the setting names it
  case $1 in
  /* | [A-Za-z]:*) refuse "modules-from names $1, a path outside the repository" ;;
  esac
  case /$1/ in
  */../*) refuse "modules-from names $1, a path outside the repository" ;;
  esac
}
inside "$from"

dirs=()
case $from in
*[\*\?\[]*)
  shopt -s nullglob
  # shellcheck disable=SC2206 # the glob is the point
  matches=($from)
  for f in ${matches[@]+"${matches[@]}"}; do
    { [ -f "$f" ] && [ "$(basename "$f")" = go.mod ]; } || refuse "modules-from's glob $from matched $f, which is not a go.mod"
    dirs+=("$(dirname "$f")")
  done
  [ "${#dirs[@]}" -gt 0 ] || refuse "modules-from's glob $from matches no go.mod"
  ;;
*)
  [ -f "$from" ] || refuse "modules-from names $from, which is not a file of this commit"
  if [ "$(basename "$from")" = go.work ]; then
    uses=$(awk '
      { sub(/[ \t]*\/\/.*$/, ""); gsub(/^[ \t]+|[ \t]+$/, "") }
      $0 == "" { next }
      blk != "" {
        if ($0 == ")") { blk = ""; next }
        if (blk == "use") print
        next
      }
      $0 ~ /^[a-z]+[ \t]*\($/ { blk = $1; next }
      $0 ~ /^use[ \t]+/ { sub(/^use[ \t]+/, ""); print; next }
      $0 ~ /^(go|toolchain|godebug|replace)[ \t]/ { next }
      { bad = 1; exit }
      END { if (bad || blk != "") exit 2 }
    ' "$from") || refuse "$from does not parse"
    while IFS= read -r d; do
      [ -n "$d" ] || continue
      d=${d#\"}
      dirs+=("${d%\"}")
    done <<<"$uses"
  else
    while IFS= read -r d || [ -n "$d" ]; do
      d=${d//$'\r'/}
      d=${d#"${d%%[![:space:]]*}"}
      d=${d%"${d##*[![:space:]]}"}
      case $d in '' | '#'*) continue ;; esac
      dirs+=("$d")
    done <"$from"
  fi
  ;;
esac

out=()
for d in ${dirs[@]+"${dirs[@]}"}; do
  d=${d#./}
  d=${d%/}
  [ -n "$d" ] || d=.
  inside "$d"
  [ -d "$d" ] || refuse "modules-from names the folder $d, which is not there"
  out+=("$d")
done
[ "${#out[@]}" -gt 0 ] || refuse "modules-from resolves to no module folder"
printf '%s\n' "${out[@]}" | LC_ALL=C sort -u | jq -R -s -c 'split("\n") | map(select(length > 0))'
