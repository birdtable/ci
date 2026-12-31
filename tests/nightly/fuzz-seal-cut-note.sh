# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2154
# fuzz-seal.sh when the last note has no line end: red with the one line, and no file, not a manifest without
# that target.
# shellcheck source=tests/nightly/fuzz-seal-common.sh
. "$suite_dir/fuzz-seal-common.sh"
check() {
  local d=a/testdata/fuzz notes_file=$out_dir/fuzz-notes.jsonl
  seal_setup
  input $d/FuzzA/00aa 100
  input $d/FuzzB/00bb 100
  note FuzzA $d/FuzzA/00aa
  note FuzzB $d/FuzzB/00bb
  seal
  want_sealed

  printf '%s' "$(cat "$notes_file")" >"$seen/notes"
  cp "$seen/notes" "$notes_file"
  seal
  want_refused "a last note with no line end"
}
break_file=go-lib/fuzz-seal.sh
break_from='  [ "$(jq -s length "$entries")" = "$want" ] || exit 1
'
break_to=''
