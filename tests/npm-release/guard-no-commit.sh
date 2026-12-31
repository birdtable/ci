# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2154
# guard: a run that names no commit is refused, and GitHub is not asked.
# shellcheck source=tests/npm-release/common.sh
. "$suite_dir/common.sh"
check() {
  local c
  answers "$public"
  for c in '' main 6b3f0e2; do
    guard v1.4.0 "GIT_SHA=$c"
    refused "guard: refused: the run names no commit: GIT_SHA is '$c'"
  done
  no_calls
}
break_file=go-lib/npm-release.sh
break_from='[[ ${GIT_SHA:-} =~ ^[0-9a-f]{40}$ ]]'
break_to='true'
