# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# shellcheck source=tests/tagpush/common.sh
. "$(dirname "${BASH_SOURCE[0]}")/common.sh"
# Plant: records-tag '*' with two tags made. Two matches: red in the make job, before any push.
check() {
  fresh
  run go-lib/tag-push-source.sh "SOURCE=$SRC" "STATE=$state"
  want_exit 0
  cm "$work" tree/build.txt 'the built tree'
  g "$work" tag -a v8.0.0 -m release
  g "$work" tag -a checkers/go-analyzers/v3.0.0 -m module
  run go-lib/tag-push-made.sh "SOURCE=$SRC" "STATE=$state" "OUT=$out/o" RUN_KEY=1-1 RECORDS= 'RECORDS_TAG=*'
  want_exit 1
  want_says "records-tag '*' matches 2 of the tags made"
  want_out tags '<unset>'
}
break_file=go-lib/tag-push-made.sh
break_from='= 1 ] || refuse "records-tag'
break_to='-ge 1 ] || refuse "records-tag'
