# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2154
# guard: a tag that is not a release's is refused, on a dry run too, and GitHub is not asked.
# shellcheck source=tests/npm-release/common.sh
. "$suite_dir/common.sh"
check() {
  local t
  answers "$public"
  for t in 1.4.0 v1.4 v1.4.0-beta v1.4.0-ci-testing v1.4.0/x sub/v1.4.0 'v1.4.0 '; do
    guard "$t"
    refused "guard: refused: $t is not vX.Y.Z or vX.Y.Z-rc.N"
  done
  guard nightly DRY_RUN=true
  refused 'guard: refused: nightly is not vX.Y.Z or vX.Y.Z-rc.N'
  no_calls
}
break_file=go-lib/npm-release.sh
break_from='|| tag_form "$TAG"'
break_to='|| { mode=release; prerelease=false; }'
