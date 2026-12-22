#!/usr/bin/env bash
# canary.yml's content-artifact job: of content-workflow's two extra-checks, the one whose entry names an
# artifact uploaded its folder, whole, and the other uploaded nothing.
#
# In (environment): SKIP (content.yml's output: true when only non-code files changed, so no extra-check
# ran), ALL (the folder the run's extra-* artifacts were downloaded into) and NAMED (the one the artifact
# was downloaded into by its name). download-artifact puts the files of a pattern's only match straight
# into its folder, and each of several into a folder of its own name, so the script's files at the root of
# ALL are one artifact and no other.
set -euo pipefail
: "${ALL:?}" "${NAMED:?}"
no() { echo "::error title=canary::content-artifact: $*"; exit 1; }
# at <folder>: what it holds, every level, on one line.
at() { (cd "$1" && find . -mindepth 1 | LC_ALL=C sort | paste -sd ' ' -); }

mkdir -p "$ALL"
all=$(at "$ALL")
if [ "${SKIP:-}" = true ]; then
  [ -z "$all" ] || no "no extra-check ran, and the run's extra-* artifacts hold $all"
  echo "canary: no extra-check ran, and no artifact is there"
  exit 0
fi
want="./.hidden ./link ./sub ./sub/made"
[ "$all" = "$want" ] || no "the run's extra-* artifacts hold ${all:-nothing}, not the one folder's $want"
[ -d "$NAMED" ] || no "no artifact was downloaded by its name"
named=$(at "$NAMED")
[ "$named" = "$want" ] || no "the artifact of that name holds ${named:-nothing}, not $want"
grep -qE '^made at [0-9a-f]{40}$' "$NAMED/sub/made" || no "sub/made is not what the script wrote"
cmp "$NAMED/link" "$NAMED/sub/made" || no "the link's file is not the one it names"
diff -r "$ALL" "$NAMED" || no "the run's one artifact is not the one of that name"
echo "canary: the run holds one extra-* artifact, the folder the script made"
