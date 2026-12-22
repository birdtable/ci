#!/usr/bin/env bash
# canary.yml's content-artifact job: of content-workflow's two extra-checks, the one whose entry names an
# artifact uploaded its folder, whole, and the other uploaded nothing.
#
# In (environment): SKIP (content.yml's output: true when only non-code files changed, so no extra-check
# ran), GOT (the folder the run's extra-* artifacts were downloaded into, each in one of its own name).
set -euo pipefail
: "${GOT:?}"
no() { echo "::error title=canary::content-artifact: $*"; exit 1; }

mkdir -p "$GOT"
names=$(find "$GOT" -mindepth 1 -maxdepth 1 -exec basename {} \; | sort | paste -sd ' ' -)
if [ "${SKIP:-}" = true ]; then
  [ -z "$names" ] || no "no extra-check ran, and the run holds $names"
  echo "canary: no extra-check ran, and no artifact is there"
  exit 0
fi
want=extra-tests-content-canary-artifact.sh-ubuntu-latest
[ "$names" = "$want" ] || no "the run holds ${names:-no artifact}, not $want alone"
files=$(cd "$GOT/$want" && find . -type f | sort | tr '\n' ' ')
[ "$files" = "./.hidden ./link ./sub/made " ] || no "the artifact holds $files"
grep -qE '^made at [0-9a-f]{40}$' "$GOT/$want/sub/made" || no "sub/made is not what the script wrote"
cmp "$GOT/$want/link" "$GOT/$want/sub/made" || no "the link's file is not the one it names"
echo "canary: $want holds the folder the script made"
