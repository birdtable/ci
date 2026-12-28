# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# The list stands in a group, between a stop-commands line and its resume, whose token is said nowhere before
# and is another in each run.
# shellcheck source=tests/actions/test-counts-names-common.sh
. "$suite_dir/test-counts-names-common.sh"
check() {
  local e token last=''
  e=$(ev start a; ev run a TestOne; ev pass a TestOne; ev pass a)
  for _ in 1 2; do
    listed "$e" NAMES=true
    want_exit 0
    token=$(sed -n 's/^::stop-commands:://p' "$out_dir/log")
    [[ $token =~ ^[0-9a-f]{32}$ ]] || fail "want one stop-commands line with a random token, got '$token'"
    [ "$token" != "$last" ] || fail "two runs have the same token"
    last=$token
    [ "$(sed -n '/^::group::/,$p' "$out_dir/log")" = "::group::tests by name
::stop-commands::$token
test darwin pass example.invalid/tc/a TestOne
::$token::
::endgroup::" ] || { fail "want the group, the stop, the list, the resume and the group's end"; log_lines; }
  done
}
break_file=actions/test-counts/run.sh
break_from='  echo "::stop-commands::$token"
  jq -r -s'
break_to='  jq -r -s'
