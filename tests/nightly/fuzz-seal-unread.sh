# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2154
# fuzz-seal.sh when the list of a note's files can't be read: red with the one line, and no file, not a manifest
# without them.
# shellcheck source=tests/nightly/fuzz-seal-common.sh
. "$suite_dir/fuzz-seal-common.sh"
check() {
  local d=a/testdata/fuzz real
  seal_setup
  input $d/FuzzA/00aa 100
  input $d/FuzzB/00bb 100
  note FuzzA $d/FuzzA/00aa
  note FuzzB $d/FuzzB/00bb
  seal
  want_sealed

  real=$(command -v jq)
  stub_cmd jq "[ \"\$*\" != '-r .files[]' ] || exit 5
exec $real \"\$@\""
  seal
  want_refused "a list of files that can't be read"
}
break_file=go-lib/fuzz-seal.sh
break_from='  [ "$(jq -s length "$entries")" = "$want" ] || exit 1
'
break_to=''
