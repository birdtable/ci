#!/usr/bin/env bash
# content/artifact-check.sh: the folder an extra-check hands out (its entry's artifact) or validate does
# (validate-artifact), read after its script or command ended green and before the upload, which follows links. Its page: docs/content.md, "artifact".
#
# In (environment): JOB (the job's name, for the messages), ARTIFACT (the folder, a path from the
# repository's root that artifact.sh checked as text). Runs at the root of the caller's checkout.
#
# Red, and so nothing is uploaded, when the folder is missing or holds no file; when it really lies
# outside the checkout or in .git; and when it holds a link that leads out of it or to nothing, anything
# named .git, or anything that is not a file, a folder or a link.
set -euo pipefail
# shellcheck source=go-lib/lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../go-lib/lib.sh"

: "${JOB:=extra-check}" "${ARTIFACT:?}"
no() { red "content: $JOB: the artifact folder, $ARTIFACT, $*: nothing is uploaded"; }

root=$(pwd -P)
[ -d "$ARTIFACT" ] || no "is not there after the script, or is not a folder"
real=$(cd -- "$ARTIFACT" && pwd -P)
case $real in "$root"/*) ;; *) no "is a link out of the repository's checkout" ;; esac
case "${real#"$root"}/" in */.[Gg][Ii][Tt]/*) no "leads into .git" ;; esac

# A name goes into a message quoted, so one with a line break in it stays one line.
files=0
while IFS= read -r -d '' f; do
  at=$(printf '%q' "${f#"$real"/}")
  case ${f##*/} in .[Gg][Ii][Tt]) no "holds $at, a repository's own folder or file" ;; esac
  if [ -L "$f" ]; then
    [ -e "$f" ] || no "holds $at, a link to nothing"
    case $(readlink -f -- "$f") in "$real"/*) ;; *) no "holds $at, a link that leads out of it" ;; esac
  elif [ -f "$f" ]; then
    files=$((files + 1))
  elif [ ! -d "$f" ]; then
    no "holds $at, which is not a file, a folder or a link"
  fi
done < <(find "$real" -mindepth 1 -print0)
[ "$files" -gt 0 ] || no "holds no file"
echo "content: $JOB: the artifact folder, $ARTIFACT, holds $files files"
