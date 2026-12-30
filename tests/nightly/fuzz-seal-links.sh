# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2154
# Regular files alone are sealed: a link that appears in testdata/fuzz while a target runs is in no note of
# fuzz.sh's, and a note that names a link, a file reached through one, a folder, a missing file or a file
# outside the target's own folder is refused by fuzz-seal.sh, with the one line and no file.
# shellcheck source=tests/nightly/fuzz-seal-common.sh
. "$suite_dir/fuzz-seal-common.sh"
check() {
  local d=a/testdata/fuzz t
  seal_setup
  put secret.txt "$word"
  put a/a_test.go 'package a' 'func FuzzA(f *testing.F) {}'
  mkdir -p "$work/$d/FuzzA/folder" "$work/other"
  put other/00dd "$word"
  put $d/FuzzB/00ee "$word"
  ln -s ../../../../other "$work/$d/FuzzLinked"
  stub_cmd go 'case $1 in list) printf "example.com/m/a\t%s/a\n" "$PWD" ;;
test) ln -s ../../../../secret.txt a/testdata/fuzz/FuzzA/00bb; exit 1 ;; esac'
  run go-lib/fuzz.sh 'MODULES=["."]' FUZZTIME=30s MINUTES=60 VISIBILITY=public
  want_out failed-targets 1
  jq -e '.files == []' "$out_dir/fuzz-notes.jsonl" >/dev/null || fail "a link is in the notes: $(cat "$out_dir/fuzz-notes.jsonl")"
  [ -L "$work/$d/FuzzA/00bb" ] || fail "the planted link is not there"

  for t in FuzzA=$d/FuzzA/00bb FuzzLinked=$d/FuzzLinked/00dd FuzzA=$d/FuzzA/folder FuzzA=$d/FuzzA/none FuzzA=secret.txt FuzzA=$d/FuzzA/../FuzzB/00ee; do
    rm -f "$out_dir/fuzz-notes.jsonl"
    notes=0
    note "${t%%=*}" "${t#*=}"
    seal
    want_refused "a note of ${t#*=}"
  done
}
break_file=go-lib/fuzz-seal.sh
break_from='[ ! -L "$file" ] || exit 1'
break_to='[ ! -L "$file" ] || true'
