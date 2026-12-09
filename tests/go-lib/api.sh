# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# api: each module against its newest tag by version (v1.10.0 after v1.2.0), a red line per
# incompatible change; a module with no tag yet passes, saying so.
check() {
  put go.mod 'module example.com/m'
  put tools/gate/go.mod 'module example.com/m/tools/gate'
  commit_work one >/dev/null
  in_work git tag v1.2.0
  put api.txt two
  commit_work two >/dev/null
  in_work git tag v1.10.0
  stub_cmd go 'case "$*" in "list -m") sed -n "s/^module //p" go.mod ;; *) exit 2 ;; esac'
  stub_cmd apidiff '
case "$1 $2" in
"-m -w") echo "$4" >"$3"; echo "apidiff wrote $4 at $(git describe --tags)" ;;
"-m -incompatible") printf "%s\n" "Incompatible changes:" "- Close: removed" "- Run: changed from func() to func(int)" ;;
esac'
  run go-lib/api.sh 'MODULES=[".","tools/gate"]'
  want_exit 1
  want_says 'apidiff wrote example.com/m at v1.10.0'
  want_says '::error title=go-lib::api: Close: removed'
  want_says '::error title=go-lib::api: Run: changed from func() to func(int)'
  want_says 'api: module tools/gate: no tools/gate/v* tag yet, so nothing to compare'
}
break_file=go-lib/api.sh
break_from='      case $line in "- "*) bad'
break_to='      case $line in "+ "*) bad'
