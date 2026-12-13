# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# shellcheck source=tests/tagpush/common.bash
. "$(dirname "${BASH_SOURCE[0]}")/common.bash"
# Plant: a records path that escapes the repository. A path with .., an absolute one, a file that is a
# link to a file outside, and a file under a folder that is a link out, are each red, and a path the
# tasks never wrote is red; nothing is copied for them.
check() {
  fresh
  run go-lib/tag-push-source.sh "SOURCE=$SRC" "STATE=$state"
  want_exit 0
  cm "$work" tree/build.txt 'built'
  g "$work" tag -a v1 -m one
  mkdir -p "$base/outside"
  printf 'secret\n' >"$base/outside/secret.txt"
  ln -s "$base/outside/secret.txt" "$work/leak.txt"
  ln -s "$base/outside" "$work/via"
  mkdir -p "$work/records"
  printf '{}\n' >"$work/records/ok.json"
  local r
  for r in ../outside/secret.txt "$base/outside/secret.txt"; do
    run go-lib/tag-push-made.sh "SOURCE=$SRC" "STATE=$state" "OUT=$out/o" RUN_KEY=1-1 "RECORDS=$r"
    want_exit 1
    want_says "the records path '$r' is not a path inside the repository"
  done
  run go-lib/tag-push-made.sh "SOURCE=$SRC" "STATE=$state" "OUT=$out/o" RUN_KEY=1-1 RECORDS=leak.txt
  want_exit 1
  want_says "the records path 'leak.txt' goes through a link (leak.txt)"
  run go-lib/tag-push-made.sh "SOURCE=$SRC" "STATE=$state" "OUT=$out/o" RUN_KEY=1-1 RECORDS=via/secret.txt
  want_exit 1
  want_says "the records path 'via/secret.txt' goes through a link (via)"
  run go-lib/tag-push-made.sh "SOURCE=$SRC" "STATE=$state" "OUT=$out/o" RUN_KEY=1-1 RECORDS=records/none.json
  want_exit 1
  want_says "the records path 'records/none.json' is not a file the tasks wrote"
  [ ! -e "$out/o/records/leak.txt" ] && [ ! -e "$out/o/records/via" ] || fail 'a linked file was copied'
  run go-lib/tag-push-made.sh "SOURCE=$SRC" "STATE=$state" "OUT=$out/o" RUN_KEY=1-1 RECORDS=records/ok.json
  want_exit 0
}
break_file=go-lib/tag-push-made.sh
break_from='[ ! -L "$walk" ] ||'
break_to='true ||'
