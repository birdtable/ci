# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# record.sh writes the runner's toolchain to the job summary, make's version first, and never fails a
# row, even with no compiler on the runner.
check() {
  stub_cmd make 'echo "GNU Make 9.9"'
  run make-lib/record.sh
  want_exit 0
  want_summary 'GNU Make 9.9'
  want_summary "$(uname -s)"
}
break_file=make-lib/record.sh
break_from='make --version'
break_to='true --version'
