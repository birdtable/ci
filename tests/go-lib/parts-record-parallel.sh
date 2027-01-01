# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# A top-level test's seconds are its own and those of each subtest that is parallel (has a pause event) beneath
# tests that are all parallel: Go's clock of a test stops for those alone. Any other subtest's seconds are in a
# clock that is counted already. TestT: P 10, P/Q 20, R 30 and a/b 40 are added (no test is named a); R/n 1000,
# n 2000 and m/p 4000 (parallel beneath m, which is not) are not. Two rounds: (1 + 3 + 2 × 100) / 2 = 102.
go_stub='
if [ "$1" = list ]; then echo example.com; exit 0; fi
case " $* " in
*" -list "*)
  echo "{\"Action\":\"output\",\"Package\":\"example.com/a\",\"Output\":\"TestT\\n\"}"
  exit 0 ;;
esac
ev() { echo "{\"Action\":\"$1\",\"Package\":\"example.com/a\"${2:+,\"Test\":\"$2\"}${3:+,\"Elapsed\":$3}}"; }
par() { ev run "$1"; ev pause "$1"; ev cont "$1"; }
for s in 1 3; do
  ev run TestT
  par TestT/P
  par TestT/P/Q
  par TestT/R
  ev run TestT/R/n
  par TestT/a/b
  ev run TestT/n
  ev run TestT/m
  par TestT/m/p
  ev pass TestT/R/n 1000
  ev pass TestT/n 2000
  ev pass TestT/m/p 4000
  ev pass TestT/m 0
  ev pass TestT/P/Q 20
  ev pass TestT/P 10
  ev pass TestT/R 30
  ev pass TestT/a/b 40
  ev pass TestT "$s"
done
ev pass "" 5'

check() {
  put a/a_test.go 'package a'
  stub_cmd go "$go_stub"
  run go-lib/test.sh PART=1 PARTS=1 PACKED=true 'SHARES=[]' COUNT=2 POLL=0.1 PART_KIND=os-leg PART_RUNNER=macos-latest \
    CI_DOMAIN=time CI_PKGS=./a "CI_TEST_JSON=$work/ev.json" "CI_PARTS_JSON=$work/rec/1.json"
  want_exit 0
  jq -e '.tests == {"./a": {TestT: 102}}' >/dev/null "$work/rec/1.json" ||
    fail "the record's tests: want ./a TestT 102, got '$(jq -c .tests "$work/rec/1.json")'"
}
break_file=go-lib/part.sh
# The break adds every subtest with a pause, whatever stands between.
break_from='$paused[.] or ($started[.] | not)'
break_to='true'
