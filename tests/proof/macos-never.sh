# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# macos: never says the library is not tested on macOS, so a whole-tree run with no macOS runner names
# its tree.
tree=0123456789abcdef0123456789abcdef01234567
check() {
  run go-lib/proof.sh GATE=success FULL=true EVENT=push TREE=$tree MACOS=never 'OS=["ubuntu-latest","windows-latest"]'
  want_exit 0
  want_out proof-tree "$tree"
}
break_file=go-lib/proof.sh
break_from='  if [ "${MACOS:-}" != never ]; then'
break_to='  if true; then'
