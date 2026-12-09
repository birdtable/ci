#!/usr/bin/env bash
# api: each module's exported API against its newest tag, with apidiff: an incompatible change is
# red, one line per change. A module with no tag yet has nothing to compare and passes, saying so.
# The root module's tags are v*, a module in a folder's are <folder>/v*. Its page: docs/go-lib.md,
# "Jobs" and "Failure messages".
#
# In (environment): MODULES (JSON list), RUNNER_TEMP. Run from the caller's checkout, with its tags.
# Out: "api: <change>" per incompatible change, and exit 1 on any.
set -uo pipefail
# shellcheck source=go-lib/lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

apidiff=$(tool apidiff golang.org/x/exp/cmd/apidiff@v0.0.0-20261113113407-e3970619a1a4)
tmp=${RUNNER_TEMP:-/tmp}/go-lib-api
rm -rf "$tmp"
mkdir -p "$tmp"
i=0
while IFS= read -r m; do
  i=$((i + 1))
  prefix=
  [ "$m" = . ] || prefix=$m/
  tag=$(git tag --list "${prefix}v*" --sort=-v:refname | head -n 1)
  if [ -z "$tag" ]; then
    echo "api: module $m: no ${prefix}v* tag yet, so nothing to compare"
    continue
  fi
  path=$(cd "$m" && go list -m) || {
    bad "api: module $m: go list -m failed"
    continue
  }
  old=$tmp/old$i
  git worktree add --quiet --detach "$old" "$tag" || {
    bad "api: module $m: $tag could not be checked out"
    continue
  }
  echo "api: module $m ($path) against $tag"
  # shellcheck disable=SC2086 # apidiff is a command and its arguments
  if ! (cd "$old/$m" && $apidiff -m -w "$tmp/$i.export" "$path"); then
    bad "api: module $m: apidiff could not read $tag"
  elif ! report=$(cd "$m" && $apidiff -m -incompatible "$tmp/$i.export" "$path"); then
    bad "api: module $m: apidiff could not read the tree"
  else
    [ -z "$report" ] || printf '%s\n' "$report"
    while IFS= read -r line; do
      line=${line%$'\r'}
      case $line in "- "*) bad "api: ${line#- }" ;; esac
    done <<<"$report"
  fi
  git worktree remove --force "$old"
done < <(json_lines "${MODULES:-[\".\"]}")
exit "$failed"
