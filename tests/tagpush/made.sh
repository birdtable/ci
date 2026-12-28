# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# shellcheck source=tests/tagpush/common.sh
. "$(dirname "${BASH_SOURCE[0]}")/common.sh"
# tag-push-made.sh, the green run: a task made an annotated tag on a commit past source, and the
# records file it wrote. The tag is listed, the bundle holds that tag alone and verifies, the records are
# copied at their paths, and each artifact's digest is the one the folder has.
made() { run go-lib/tag-push-made.sh "SOURCE=$SRC" "STATE=$state" "OUT=$out/o" RUN_KEY=7-1 "$@"; }
check() {
  fresh
  run go-lib/tag-push-source.sh "SOURCE=$SRC" "STATE=$state"
  want_exit 0
  cm "$work" tree/build.txt 'the built tree'
  g "$work" tag -a v1.1.0 -m 'second'
  g "$work" tag -a v1.0.0 -m 'first'
  mkdir -p "$work/records"
  printf '{"v":"1.0.0"}\n' >"$work/records/x.json"
  made RECORDS=records/x.json
  want_exit 0
  want_out tags '["v1.0.0","v1.1.0"]'
  want_out first-tag v1.0.0
  want_out bundle-artifact tag-push-bundle-7-1
  want_out records-artifact tag-push-records-7-1
  [ "$(git bundle list-heads "$out/o/bundle/tags.bundle" | awk '{print $2}' | sort | tr '\n' ' ')" = 'refs/tags/v1.0.0 refs/tags/v1.1.0 ' ] || fail 'the bundle holds other refs than the two tags'
  [ "$(find "$out/o/bundle" -type f | wc -l | tr -d ' ')" = 1 ] || fail 'the bundle folder holds more than the bundle'
  cmp -s "$work/records/x.json" "$out/o/records/records/x.json" || fail 'the records file is not copied at its path'
  want_out bundle-digest "$(digest_of "$out/o/bundle")"
  want_out records-digest "$(digest_of "$out/o/records")"

  # records-tag names the records by the one tag it matches, and is red on none or two.
  fresh
  run go-lib/tag-push-source.sh "SOURCE=$SRC" "STATE=$state"
  cm "$work" tree/build.txt 'the built tree'
  g "$work" tag -a v8.0.0 -m release
  g "$work" tag -a checkers/go-analyzers/v3.0.0 -m module
  made RECORDS= 'RECORDS_TAG=v*'
  want_exit 0
  want_out first-tag v8.0.0
  made RECORDS= 'RECORDS_TAG=w*'
  want_exit 1
  made RECORDS= 'RECORDS_TAG=*'
  want_exit 1

  # A tag at source itself, lightweight: the bundle has nothing past source, and still holds it.
  fresh
  run go-lib/tag-push-source.sh "SOURCE=$SRC" "STATE=$state"
  g "$work" tag at-source
  made RECORDS=
  want_exit 0
  want_out tags '["at-source"]'
}
break_file=go-lib/tag-push-made.sh
break_from='held=$(git bundle list-heads "$OUT/bundle/tags.bundle" | awk '"'"'{print $2}'"'"' | LC_ALL=C sort)'
break_to='held=$(git bundle list-heads "$OUT/bundle/tags.bundle" | awk '"'"'{print $2}'"'"' | LC_ALL=C sort | head -0)'
