# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2154
# fuzz-seal.sh when the notes do not hold one line for each failing target, or hold a line of another form:
# red with the one line, and no file.
# shellcheck source=tests/nightly/fuzz-seal-common.sh
. "$suite_dir/fuzz-seal-common.sh"
check() {
  local f=$out_dir/fuzz-notes.jsonl t
  seal_setup
  note FuzzA
  seal FAILED_TARGETS=2
  want_refused "a note too few"
  seal FAILED_TARGETS=0
  want_refused "a note too many"
  seal FAILED_TARGETS=
  want_refused "no count"
  for t in '' 'x' '{"package": "p", "target": "FuzzA"}' '{"package": "p", "target": "FuzzA", "files": [1]}' '[]'; do
    printf '%s\n' "$t" >"$f"
    seal
    want_refused "the note '$t'"
  done
  rm "$f"
  seal
  want_refused "no notes"
}
break_file=go-lib/fuzz-seal.sh
break_from='($n | tonumber) == length'
break_to='($n | tonumber) > 0'
