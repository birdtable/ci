# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# A job's record holds the seconds of each top-level test it ran: with -count=2 the mean of its two rounds, a
# skipped test too. A subtest that is not parallel adds nothing: its seconds are in its parent's (parallel ones:
# parts-record-parallel.sh).
go_stub='
if [ "$1" = list ]; then echo example.com; exit 0; fi
case " $* " in
*" -list "*)
  echo "{\"Action\":\"output\",\"Package\":\"example.com/a\",\"Output\":\"TestOne\\n\"}"
  echo "{\"Action\":\"output\",\"Package\":\"example.com/a\",\"Output\":\"TestSkip\\n\"}"
  exit 0 ;;
esac
ev() { echo "{\"Action\":\"$1\",\"Package\":\"example.com/a\"${2:+,\"Test\":\"$2\"}${3:+,\"Elapsed\":$3}}"; }
for s in 1 3; do
  ev run TestOne
  ev run TestOne/sub
  ev pass TestOne/sub 9
  ev pass TestOne "$s"
  ev run TestSkip
  ev skip TestSkip 0.5
done
ev pass "" 5'

check() {
  put a/a_test.go 'package a'
  stub_cmd go "$go_stub"
  run go-lib/test.sh PART=1 PARTS=1 PACKED=true 'SHARES=[]' COUNT=2 POLL=0.1 PART_KIND=os-leg PART_RUNNER=macos-latest \
    CI_DOMAIN=time CI_PKGS=./a "CI_TEST_JSON=$work/ev.json" "CI_PARTS_JSON=$work/rec/1.json"
  want_exit 0
  jq -e '.tests == {"./a": {TestOne: 2, TestSkip: 0.5}}' >/dev/null "$work/rec/1.json" ||
    fail "the record's tests: want ./a TestOne 2 and TestSkip 0.5, got '$(jq -c .tests "$work/rec/1.json")'"
}
break_file=go-lib/part.sh
# The break adds the rounds up.
break_from='s: ((map(.s) | add) / (map(select(.top)) | length))'
break_to='s: (map(.s) | add)'
