# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# make.sh runs a row's targets in order, one make each, and stops at the first that fails, naming it.
check() {
  stub_cmd make 'echo "made $*" >>"$RUNNER_TEMP/made"; [ "$1" != broken ]'
  run make-lib/make.sh JOB='make test lint' TARGET='test lint'
  want_exit 0
  want_says 'make-lib: make test passed'
  want_says 'make-lib: make lint passed'
  [ "$(cat "$out_dir/made")" = $'made test\nmade lint' ] || fail "make: want test then lint, got '$(cat "$out_dir/made" 2>/dev/null)'"

  rm -f "$out_dir/made"
  run make-lib/make.sh JOB='make test broken lint' TARGET='test broken lint'
  want_exit 1
  want_says 'make test broken lint: make broken exited 1'
  [ "$(cat "$out_dir/made")" = $'made test\nmade broken' ] || fail "make: want lint never run, got '$(cat "$out_dir/made" 2>/dev/null)'"

  run make-lib/make.sh JOB=x TARGET='-j99'
  want_exit 1
  want_says "'-j99' is not a make target's name"

  run make-lib/make.sh JOB=x TARGET=
  want_exit 1
  want_says 'the row names no target'
}
break_file=make-lib/make.sh
break_from='[ "$status" -eq 0 ] || red'
break_to='[ "$status" -ge 0 ] || red'
