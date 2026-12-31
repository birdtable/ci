# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2154
# guard: an annotated tag at the run's own commit, with a public release, packs and publishes.
# shellcheck source=tests/npm-release/common.sh
. "$suite_dir/common.sh"
check() {
  answers "$public"
  guard v1.4.0
  want_exit 0
  want_out sha $sha
  want_out pack true
  want_out publish true
  want_says "guard: v1.4.0 is released, at the run's own commit $sha"
}
break_file=go-lib/npm-release.sh
break_from='  out publish true'
break_to='  out publish false'
