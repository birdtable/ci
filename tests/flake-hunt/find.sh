# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# find-task: the repository's task prints the tests to hunt, one a line. Nothing printed is a plan of
# no job, and green; the names become one anchored -run pattern; a line that is not a test's name, or
# a task that fails, is refused; and test with find-task is refused.
check() {
  stub_cmd task '
[ "$1" = --silent ] || { echo "task: want --silent first, got $1" >&2; exit 2; }
case $2 in
none) printf "\n" ;;
some) printf "TestB\r\nTestA\n\nExampleC\nTestA\n" ;;
bad) printf "TestA\nok  \texample.com/m 0.1s\n" ;;
*) echo "task: no task $2" >&2; exit 1 ;;
esac'
  run go-lib/flake-hunt.sh FIND_TASK=none
  want_exit 0
  want_jq run '.hunt == false and .["hunt-macos"] == false' 'no hunt'
  want_out hunt '[]'
  want_out tests ''
  want_summary 'go-flake-hunt: find-task none named no test to hunt, so no job runs'

  run go-lib/flake-hunt.sh FIND_TASK=some
  want_exit 0
  want_jq run '.hunt == true' 'a hunt'
  want_out tests '^(ExampleC|TestA|TestB)$'
  want_jq hunt 'length == 1 and .[0].runner == "ubuntu-latest" and .[0].minutes == 10' 'one job on ubuntu-latest of 10 minutes'

  run go-lib/flake-hunt.sh FIND_TASK=bad
  want_exit 1
  want_says "go-flake-hunt: refused: find-task bad printed 'ok  "

  run go-lib/flake-hunt.sh FIND_TASK=gone
  want_exit 1
  want_says 'go-flake-hunt: refused: find-task gone failed'

  run go-lib/flake-hunt.sh FIND_TASK=some 'TEST=^TestA$'
  want_exit 1
  want_says 'go-flake-hunt: refused: test and find-task are both set'

  run go-lib/flake-hunt.sh 'FIND_TASK=some; rm'
  want_exit 1
  want_says "go-flake-hunt: refused: find-task is not a task's name"
}
# An empty list goes on to plan jobs with no -run pattern: every test of every package, hunted.
break_file=go-lib/flake-hunt.sh
break_from='if [ -z "$tests${TASK:-}" ]; then'
break_to='if false; then'
