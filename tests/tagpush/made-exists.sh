# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# shellcheck source=tests/tagpush/common.bash
. "$(dirname "${BASH_SOURCE[0]}")/common.bash"
# Plant: a tag that already exists. A task moved v0, a tag the remote has, to a new commit: red, naming
# the tag, though the new commit descends from source.
check() {
  fresh
  run go-lib/tag-push-source.sh "SOURCE=$SRC" "STATE=$state"
  want_exit 0
  cm "$work" tree/build.txt 'built'
  g "$work" tag -f -a v0 -m moved
  run go-lib/tag-push-made.sh "SOURCE=$SRC" "STATE=$state" "OUT=$out/o" RUN_KEY=1-1 RECORDS=
  want_exit 1
  want_says 'the tag v0 is already on the remote'
  want_out tags '<unset>'
}
break_file=go-lib/tag-push-made.sh
break_from="if awk -v r=\"\$ref\" '\$1 == r { f = 1 } END { exit !f }' \"\$STATE/tags.before\"; then"
break_to="if awk -v r=\"\$ref\" '\$1 == r { f = 0 } END { exit !f }' \"\$STATE/tags.before\"; then"
