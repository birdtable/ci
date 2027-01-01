# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# parts=3 with task: each part's task gets its packages in CI_PKGS (a package in one part, whole), the parts
# between them run every listed test once, and the parts job is green. A task that ignores CI_PKGS runs
# every test in every part, and the parts job is red for it.

# go lists the tests of $TESTS, "<package> <test>" a line, and answers `go list -m` with the module path.
go_stub='
if [ "$1" = list ]; then echo example.com; exit 0; fi
for a in "$@"; do
  if [ "$a" = -list ]; then
    while read -r p t; do
      echo "{\"Action\":\"output\",\"Package\":\"$p\",\"Output\":\"$t\\n\"}"
    done <"$TESTS"
    exit 0
  fi
done
exit 3'

# The task runs the tests of the packages it is handed (./a for example.com/a), or of every package when
# IGNORE is set: a task that does not read CI_PKGS.
task_stub='
echo "task $1 CI_PKGS=$CI_PKGS" >>"$CALLS"
while read -r p t; do
  [ "$t" != - ] || continue
  d=./${p#example.com/}
  [ -n "${IGNORE:-}" ] || [[ " $CI_PKGS " == *" $d "* ]] || continue
  echo "{\"Action\":\"run\",\"Package\":\"$p\",\"Test\":\"$t\"}" >>"$CI_TEST_JSON"
  echo "{\"Action\":\"pass\",\"Package\":\"$p\",\"Test\":\"$t\"}" >>"$CI_TEST_JSON"
done <"$TESTS"'

parts() { # the three parts, then the parts job
  local i
  rm -rf "$work/rec"
  : >"$work/calls"
  for i in 1 2 3; do
    run go-lib/test.sh TASK=ci PART=$i PARTS=3 POLL=0.1 PART_KIND=unit PART_RUNNER=ubuntu-latest CI_DOMAIN=all \
      "CI_TEST_JSON=$work/ev$i.json" "CI_PARTS_JSON=$work/rec/$i.json" "TESTS=$work/tests" "CALLS=$work/calls" "$@"
    want_exit 0
  done
  run go-lib/parts.sh "RECORDS=$work/rec" \
    'UNIT_JOBS=[{"runner":"ubuntu-latest","domain":"all","part":1,"parts":3},{"runner":"ubuntu-latest","domain":"all","part":2,"parts":3},{"runner":"ubuntu-latest","domain":"all","part":3,"parts":3}]'
}

check() {
  local n tests=() pkgs
  for n in a b c d e f; do
    tests+=("example.com/$n TestOne" "example.com/$n TestTwo")
  done
  put tests "${tests[@]}" 'example.com/none -'
  stub_cmd go "$go_stub"
  stub_cmd task "$task_stub"

  parts
  want_exit 0
  want_summary '3 parts, 12 tests listed, 12 runs: 12 passed, 0 failed, 0 skipped'
  pkgs=$(sed -n 's/^task ci CI_PKGS=//p' "$work/calls" | tr ' ' '\n' | sort | tr '\n' ' ')
  [ "$pkgs" = './a ./b ./c ./d ./e ./f ./none ' ] ||
    fail "the parts' CI_PKGS: want each package in one part, the one with no test too, got '$pkgs'"

  parts IGNORE=1
  want_exit 1
  want_says 'ran more than once'
}
break_file=go-lib/part.sh
break_from='  CI_PKGS=$pkgs
  export CI_PKGS'
break_to='  CI_PKGS=
  export CI_PKGS'
