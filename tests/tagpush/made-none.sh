# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# shellcheck source=tests/tagpush/common.bash
. "$(dirname "${BASH_SOURCE[0]}")/common.bash"
# Plant: no tag made. The tasks left the tags as they were (a commit and no tag, and a tag the remote
# already has, made again at the same object): red.
check() {
  fresh
  run go-lib/tag-push-source.sh "SOURCE=$SRC" "STATE=$state"
  want_exit 0
  cm "$work" tree/build.txt 'built, and not tagged'
  run go-lib/tag-push-made.sh "SOURCE=$SRC" "STATE=$state" "OUT=$out/o" RUN_KEY=1-1 RECORDS=
  want_exit 1
  want_says 'no tag made'
  want_out tags '<unset>'
}
break_file=go-lib/tag-push-made.sh
break_from='[ "${#made[@]}" -gt 0 ] ||'
break_to='[ "${#made[@]}" -ge 0 ] ||'
