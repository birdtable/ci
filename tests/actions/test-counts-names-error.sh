# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# A list that fails halfway through a line is red with a line of its own, and takes nothing else with it: workflow
# commands work again, and the counts, the reasons and the failed test's output are there. The stub is a jq that
# fails for the list alone.
# shellcheck source=tests/actions/test-counts-names-common.sh
. "$suite_dir/test-counts-names-common.sh"
check() {
  local real token
  real=$(command -v jq)
  stub_cmd jq 'case "$*" in *"def listed"*) printf "test darwin pa"; echo "jq: planted" >&2; exit 5 ;; esac
exec "'"$real"'" "$@"'
  listed "$(ev start a; ev run a TestBad
    printf '{"Action":"output","Package":"example.invalid/tc/a","Test":"TestBad","Output":"why it is bad\\n"}\n'
    ev fail a TestBad; ev run a TestOne; ev pass a TestOne; ev fail a)" NAMES=true
  want_exit 1
  token=$(sed -n 's/^::stop-commands:://p' "$out_dir/log" | sed -n 1p)
  want_line 'test darwin pa'
  want_line "::$token::"
  want_line '::endgroup::'
  want_says '::error title=test-counts::the tests could not be listed by name'
  want_says '::error title=test-counts::failed (1): example.invalid/tc/a TestBad'
  want_line 'why it is bad'
  want_out failed 1
  want_summary '| failed | `example.invalid/tc/a` | `TestBad` |'

  listed "$(ev start a; ev run a TestOne; ev pass a TestOne; ev pass a)" NAMES=true
  want_exit 1
  want_says '::error title=test-counts::the tests could not be listed by name'
  want_not_says 'failed (1)'
  want_out passed 1
}
break_file=actions/test-counts/run.sh
break_from='awk 1 || listing=failed'
break_to='awk 1'
