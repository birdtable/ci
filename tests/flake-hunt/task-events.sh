# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# A hunt job's test and test-counts steps with a task: the task's events are what test-counts reads. One
# skipped test is red. A package with no passing test, beside one that passed, is red with every-package
# true and green with false. Both jobs hand the task to test.sh and every-package to test-counts.
wf=.github/workflows/go-flake-hunt.yml
in_both() { # $1 a line of the workflow, which each of the two hunt jobs has once
  local n
  n=$(grep -cxF -- "$1" "$CI/$wf")
  [ "$n" = "$2" ] || fail "$wf: want $2 lines '$1', got $n"
}
hunted() { # $1 the task, $2 every-package: test.sh, then test-counts over the events it left
  run go-lib/test.sh "TASK=$1" CI_PKGS= COUNT=100 TIMEOUT=420s MINUTES=10 POLL=1 "CI_TEST_JSON=$out_dir/events.json"
  want_exit 0
  run actions/test-counts/run.sh "JSON=$out_dir/events.json" "EXIT_STATUS=$(got status)" "EVERY_PACKAGE=$2"
}
check() {
  stub_cmd task '
ev() { echo "{\"Action\":\"$1\",\"Package\":\"ex.com/$2\"${3:+,\"Test\":\"$3\"}}" >>"$CI_TEST_JSON"; }
ev start a; ev run a TestA; ev pass a TestA; ev pass a
case $1 in
skipped) ev start b; ev run b TestB; ev skip b TestB; ev run b TestC; ev pass b TestC; ev pass b ;;
none) ev start b; ev pass b ;;
esac'
  hunted skipped false
  want_exit 1
  want_says 'skipped (1), and a skip proves nothing on this runner: ex.com/b TestB'

  hunted none true
  want_exit 1
  want_says 'package with no passing test (1), no test files or its tests skipped or none run: ex.com/b'

  hunted none false
  want_exit 0
  want_says 'tests: 1 passed, 0 failed, 0 skipped, 0 unfinished'

  # The plan's step has the task too.
  in_both '          TASK: ${{ inputs.task }}' 3
  in_both '          every-package: ${{ inputs.every-package }}' 2
}
# The macOS job's test-counts keeps the fixed false: every-package true is green on a package that ran nothing.
break_file=.github/workflows/go-flake-hunt.yml
break_from='          every-package: ${{ inputs.every-package }}
      - name: cleanup
        if: always() && inputs.cleanup != '\'\''
        env:
          CLEANUP: ${{ inputs.cleanup }}
        run: bash "$CLEANUP"

  # One result'
break_to='          every-package: false
      - name: cleanup
        if: always() && inputs.cleanup != '\'\''
        env:
          CLEANUP: ${{ inputs.cleanup }}
        run: bash "$CLEANUP"

  # One result'
