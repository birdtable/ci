# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# test.sh runs go test -json in each module over that module's share of CI_PKGS, as paths inside the
# module, with -race on the race job, and its events go to CI_TEST_JSON.
called() { # $1 a go call the stub must have logged, as "<folder> <args>"
  grep -qxF "$1" "$work/calls" || fail "want the call '$1', got '$(tr '\n' '|' <"$work/calls")'"
}
check() {
  put tools/gate/go.mod 'module example.com/m/tools/gate'
  stub_cmd go '
echo "$(basename "$PWD") $*" >>"$CALLS"
p=example.com/$(basename "$PWD")
echo "{\"Action\":\"run\",\"Package\":\"$p\",\"Test\":\"TestA\"}"
echo "{\"Action\":\"pass\",\"Package\":\"$p\",\"Test\":\"TestA\"}"
echo "{\"Action\":\"pass\",\"Package\":\"$p\"}"'
  run go-lib/test.sh 'MODULES=[".","tools/gate"]' 'CI_PKGS=./kernel/clock ./tools/gate/cmd ./tools/gate' \
    RACE=true TIMEOUT=600s POLL=1 "CALLS=$work/calls"
  want_exit 0
  want_says 'tests: 2 passed, 0 failed, 0 skipped (race on)'
  called 'work test -json -count=1 -shuffle=on -timeout 600s -race ./kernel/clock'
  called 'gate test -json -count=1 -shuffle=on -timeout 600s -race ./cmd .'
}
break_file=go-lib/lib.sh
break_from="      printf './%s ' \"\${d#\"\$m\"/}\""
break_to="      printf './%s ' \"\$d\""
