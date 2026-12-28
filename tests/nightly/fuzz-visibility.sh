# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# fuzz.sh shows go test's whole output, stderr too, and where the input is, when VISIBILITY is private
# or internal, and only then: with no VISIBILITY, an empty one or any other text, it shows the forms alone.
# shellcheck source=tests/nightly/fuzz-common.sh
. "$suite_dir/fuzz-common.sh"
check() {
  local v
  targets 'echo "input $word"; echo "stderr $word" >&2; exit 1' FuzzOne
  for v in private internal; do
    fuzz "VISIBILITY=$v"
    want_exit 1
    want_line "input $word"
    want_line "stderr $word"
    want_line "::error title=go-lib::fuzz: example.com/m/a FuzzOne failed: the input is above, and go test wrote it to example.com/m/a's testdata/fuzz/FuzzOne"
  done
  for v in VISIBILITY= VISIBILITY=public VISIBILITY=Private 'VISIBILITY=private ' OTHER=private; do
    fuzz "$v"
    want_exit 1
    want_no_word
    want_line "::error title=go-lib::fuzz: example.com/m/a FuzzOne failed: no input was saved; go test's other output is not shown"
  done
}
break_file=go-lib/fuzz.sh
break_from='case ${VISIBILITY:-} in'
break_to='case ${VISIBILITY:-private} in'
