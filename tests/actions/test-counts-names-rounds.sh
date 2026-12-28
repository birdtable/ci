# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# Under -count a test has one line, with the worst outcome of its rounds: unfinished, fail, skip, pass.
# shellcheck source=tests/actions/test-counts-names-common.sh
. "$suite_dir/test-counts-names-common.sh"
check() {
  listed "$(ev start a
    ev run a TestSkips; ev pass a TestSkips; ev run a TestSkips; ev skip a TestSkips
    ev run a TestFails; ev skip a TestFails; ev run a TestFails; ev fail a TestFails; ev run a TestFails; ev pass a TestFails
    ev run a TestPasses; ev pass a TestPasses; ev run a TestPasses; ev pass a TestPasses
    ev run a TestHangs; ev fail a TestHangs; ev run a TestHangs
    ev fail a)" NAMES=true
  want_exit 1
  want_line 'test darwin skip example.invalid/tc/a TestSkips'
  want_line 'test darwin fail example.invalid/tc/a TestFails'
  want_line 'test darwin pass example.invalid/tc/a TestPasses'
  want_line 'test darwin unfinished example.invalid/tc/a TestHangs'
  [ "$(grep -c '^test ' "$out_dir/log")" = 4 ] || fail "want one line a test, four in all"
}
break_file=actions/test-counts/run.sh
break_from='| group_by([.Package, .Test])[]'
break_to='| group_by([.Package, .Test])[] | .[:2]'
