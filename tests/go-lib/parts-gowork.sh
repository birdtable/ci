# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# A part reads each module's path with GOWORK=off: under a go.work, go list -m names every workspace
# module, so the part's package paths would be wrong; here, a part with a task, which would run nothing.
go_stub='
if [ "$1" = list ]; then
  if [ "${GOWORK:-}" = off ]; then echo example.com; else printf "example.com\nexample.com/other\n"; fi
  exit 0
fi
for a in "$@"; do
  if [ "$a" = -list ]; then
    echo "{\"Action\":\"output\",\"Package\":\"example.com/a\",\"Output\":\"TestOne\\n\"}"
    exit 0
  fi
done
exit 3'
task_stub='echo "CI_PKGS=$CI_PKGS" >>"$CALLS"'

check() {
  local i
  put tests x
  stub_cmd go "$go_stub"
  stub_cmd task "$task_stub"
  : >"$work/calls"
  for i in 1 2; do
    run go-lib/test.sh TASK=ci PART=$i PARTS=2 POLL=0.1 CI_TEST_JSON="$work/ev.json" CALLS="$work/calls"
    want_exit 0
  done
  grep -qx 'CI_PKGS=./a' "$work/calls" && [ "$(grep -c . "$work/calls")" = 1 ] || fail "want the task handed ./a, got '$(tr '\n' '|' <"$work/calls")'"
}
break_file=go-lib/part.sh
break_from='GOWORK=off go list -m'
break_to='go list -m'
