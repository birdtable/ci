# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# Two jobs that were dealt a package by different tables, which split.sh never plans: the parts check, which knows
# no table, finds the test that ran in no job and the one that ran twice.
# shellcheck source=/dev/null
. "$suite_dir/parts-common.sh"

legs='[{"runner":"macos-latest","domain":"time","part":1,"parts":2,"packed":true,"pkgs":"./b","shares":[{"pkg":"./b","k":1,"of":2,"deal":[["TestB1"],["TestB2"]]}]},
{"runner":"macos-latest","domain":"time","part":2,"parts":2,"packed":true,"pkgs":"./b","shares":[{"pkg":"./b","k":2,"of":2,"deal":[["TestB2"],["TestB1"]]}]}]'

check() {
  put tests 'example.com/b TestB1' 'example.com/b TestB2'
  stub_cmd go "$go_stub"
  job 1 CI_DOMAIN=time
  job 2 CI_DOMAIN=time
  judge
  want_exit 1
  want_says 'ran in no job (1): example.com/b TestB2'
  want_says 'ran more than once (1): example.com/b TestB1'
}
break_file=go-lib/parts.sh
# The break takes what ran for what was listed: the test no job ran is on no list.
break_from='  | ($all | unique) as $listed'
break_to='  | ([$r[].ran[]] | unique) as $listed'
