# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# A list of systems that is empty, missing or not a JSON list of runners never passes unread: it names
# no tree, with its own line.
tree=0123456789abcdef0123456789abcdef01234567
line="the run's list of systems is empty, missing or not a JSON list of runners, so whether macOS ran is unknown"
check() {
  local os
  for os in '' '[]' 'null' 'macos-latest' '"macos-latest"' '{"a":"macos-latest"}' '["macos-latest",1]' '["macos-latest"'; do
    run go-lib/proof.sh GATE=success FULL=true EVENT=push TREE=$tree MACOS=always "OS=$os"
    want_exit 0
    want_out proof-tree ''
    want_says "$line"
  done
  run go-lib/proof.sh GATE=success FULL=true EVENT=push TREE=$tree MACOS=always
  want_out proof-tree ''
  want_says "$line"
}
break_file=go-lib/proof.sh
break_from='    [ -n "$list" ] || none'
break_to='    [ -n "$list" ] || :'
