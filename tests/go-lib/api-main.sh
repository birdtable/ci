# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# api: an exported name of a package main cannot be imported, so removing or changing it is no API
# break and is not red, while a library package's still is. Which packages are main is read from the
# earlier tag's tree (go list there, stubbed here by MAINS): a library that became a main is red.
check() {
  put go.mod 'module example.com/m'
  commit_work one >/dev/null
  in_work git tag v1.0.0
  put api.txt two
  commit_work two >/dev/null
  stub_cmd go '
case "$*" in
"list -m") sed -n "s/^module //p" go.mod ;;
"list -e -f "*) printf "%s\n" $MAINS ;;
*) exit 2 ;;
esac'
  stub_cmd apidiff '
case "$1 $2" in
"-m -w") echo "$4" >"$3" ;;
"-m -incompatible") printf "%s\n" "Incompatible changes:" "- ./cmd/tool.FetchHTTPS: removed" "- ./cmd/toolbox.Run: removed" "- ./lib.Close: removed" "- FetchRoot: removed" ;;
esac'
  run go-lib/api.sh 'MODULES=["."]' 'MAINS=example.com/m/cmd/tool'
  want_exit 1
  want_says 'api: module .: ./cmd/tool.FetchHTTPS: removed is in a package main, which has no API'
  want_not_says '::error title=go-lib::api: ./cmd/tool.FetchHTTPS'
  want_says '::error title=go-lib::api: ./cmd/toolbox.Run: removed'
  want_says '::error title=go-lib::api: ./lib.Close: removed'
  want_says '::error title=go-lib::api: FetchRoot: removed'

  # The root package is a main, with a library below it: its bare names are skipped, a package gone
  # whole or a type of another package (a full path) is not.
  stub_cmd apidiff '
case "$1 $2" in
"-m -w") echo "$4" >"$3" ;;
"-m -incompatible") printf "%s\n" "Incompatible changes:" "- FetchRoot: removed" "- (*T).M: removed" "- package example.com/m/lib: removed" "- example.com/other.T: removed" ;;
esac'
  run go-lib/api.sh 'MODULES=["."]' 'MAINS=example.com/m'
  want_exit 1
  want_says 'api: module .: FetchRoot: removed is in a package main, which has no API'
  want_says 'api: module .: (*T).M: removed is in a package main, which has no API'
  want_says '::error title=go-lib::api: package example.com/m/lib: removed'
  want_says '::error title=go-lib::api: example.com/other.T: removed'

  # A main package removed whole is no break; a library of a similar name, or a folder named after the
  # main plus a dot, is.
  stub_cmd apidiff '
case "$1 $2" in
"-m -w") echo "$4" >"$3" ;;
"-m -incompatible") printf "%s\n" "Incompatible changes:" "- package example.com/m/cmd/tool: removed" "- package example.com/m/cmd/toolbox: removed" "- ./cmd/tool.d/x.Name: removed" ;;
esac'
  run go-lib/api.sh 'MODULES=["."]' 'MAINS=example.com/m/cmd/tool'
  want_exit 1
  want_says 'api: module .: package example.com/m/cmd/tool: removed is in a package main, which has no API'
  want_says '::error title=go-lib::api: package example.com/m/cmd/toolbox: removed'
  want_says '::error title=go-lib::api: ./cmd/tool.d/x.Name: removed'

  # A library with no main at the tag keeps every break red.
  run go-lib/api.sh 'MODULES=["."]' 'MAINS='
  want_exit 1
  want_says '::error title=go-lib::api: package example.com/m/cmd/tool: removed'
  want_says '::error title=go-lib::api: ./cmd/tool.d/x.Name: removed'
}
break_file=go-lib/api.sh
break_from='          elif [[ $body == "$d".* ]]; then'
break_to='          elif [[ $body == "$d"-* ]]; then'
