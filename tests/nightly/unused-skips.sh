# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# unused-skips.sh joins the legs' records: an entry one leg passed over and none saw skip is named; one
# that skipped on any leg is not; no records name nothing.
record() { # $1 leg, $2 ran, $3 skipped
  mkdir -p "$stub/skips/$1"
  printf '{"ran":%s,"skipped":%s}' "$2" "$3" >"$stub/skips/$1/go-lib-skips.json"
}
check() {
  race='{"package":"example.invalid/p","test":"TestRaceOnly","system":"linux"}'
  gone='{"package":"example.invalid/p","test":"TestGone","system":"linux"}'
  record unit "[$race,$gone]" '[]'
  record race "[$race,$gone]" "[$race]"
  run go-lib/unused-skips.sh "SKIPS_DIR=$stub/skips"
  want_exit 0
  want_says 'go-lib: listed skip did not happen: example.invalid/p TestGone on linux'
  want_out unused-skips '[{"package":"example.invalid/p","test":"TestGone","system":"linux"}]'

  run go-lib/unused-skips.sh "SKIPS_DIR=$stub/none"
  want_exit 0
  want_out unused-skips '[]'

  printf '[]' >"$stub/skips/unit/go-lib-skips.json"
  run go-lib/unused-skips.sh "SKIPS_DIR=$stub/skips"
  want_exit 1
  want_says "go-lib: a leg's record of listed skips is not one"
}
break_file=go-lib/unused-skips.sh
break_from=' - ([.[].skipped[]] | unique)'
break_to=''
