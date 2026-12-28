# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# fuzz.sh in a public run: a red says whether go test saved an input, one that was not there before the
# target ran, and neither its name, its bytes, its size nor its sha256 is in the log or the summary.
# shellcheck source=tests/nightly/fuzz-common.sh
. "$suite_dir/fuzz-common.sh"
check() {
  local old=0123456789abcdef new=fedcba9876543210 text sha t
  text="go test fuzz v1
string(\"$word\")"
  put "a/testdata/fuzz/FuzzSaved/$old" 'go test fuzz v1' 'string("a")'
  put "a/testdata/fuzz/FuzzSeed/$old" 'go test fuzz v1' 'string("b")'
  targets "
  if [ \$name = FuzzSaved ]; then printf '%s\n' '$text' >a/testdata/fuzz/FuzzSaved/$new; fi
  echo \"Failing input written to testdata/fuzz/\$name/$new\"
  exit 1" FuzzSaved FuzzSeed FuzzNoFolder
  fuzz VISIBILITY=public
  want_exit 1
  want_no_word
  sha=$( (sha256sum "$work/a/testdata/fuzz/FuzzSaved/$new" 2>/dev/null || shasum -a 256 "$work/a/testdata/fuzz/FuzzSaved/$new") | cut -d' ' -f1)
  [ "${#sha}" = 64 ] || fail "no sha256 of the saved input to look for"
  for t in "$old" "$new" "${sha:0:16}" "$sha" 'testdata' 'byte'; do
    want_not_says "$t"
    want_no_summary "$t"
  done
  want_line "::error title=go-lib::fuzz: example.com/m/a FuzzSaved failed: an input was saved; go test's other output is not shown"
  want_line "::error title=go-lib::fuzz: example.com/m/a FuzzSeed failed: no input was saved; go test's other output is not shown"
  want_line "::error title=go-lib::fuzz: example.com/m/a FuzzNoFolder failed: no input was saved; go test's other output is not shown"
}
break_file=go-lib/fuzz.sh
break_from='|| saved=an'
break_to='|| saved="$after"'
