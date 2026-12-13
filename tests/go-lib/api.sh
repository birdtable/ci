# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# api: each module against its newest tag by version (v1.10.0 after v1.2.0) before HEAD, a red line
# per incompatible change; a module with no tag yet passes, saying so. On a release, the tag at HEAD
# is the one released, not the one compared against, and a new major version passes, saying so.
# api-next, the tag the next release will carry, passes a new major version, or a new minor version of a
# v0 module, the same way before it is tagged; a release with any other tag than it is red.
check() {
  put go.mod 'module example.com/m'
  put tools/gate/go.mod 'module example.com/m/tools/gate'
  commit_work one >/dev/null
  in_work git tag v1.2.0
  put api.txt two
  commit_work two >/dev/null
  in_work git tag v1.10.0
  put api.txt three
  commit_work three >/dev/null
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
  want_says 'api: module tools/gate: no tools/gate/v* tag before HEAD yet, so nothing to compare'

  in_work git tag v1.11.0
  run go-lib/api.sh 'MODULES=["."]' RELEASE_TAG=v1.11.0
  want_exit 1
  want_says 'apidiff wrote example.com/m at v1.10.0'

  in_work git tag v2.0.0
  run go-lib/api.sh 'MODULES=["."]' RELEASE_TAG=v2.0.0
  want_exit 0
  want_says 'api: module .: v2.0.0 is a new major version after v1.10.0, so its API is new by design'

  # A v0 module: the newest tag before HEAD is v0.7.1.
  in_work git tag -d v1.2.0 v1.10.0 v1.11.0 v2.0.0 >/dev/null
  in_work git tag v0.7.1 HEAD~1
  run go-lib/api.sh 'MODULES=["."]'
  want_exit 1
  want_says 'apidiff wrote example.com/m at v0.7.1'

  run go-lib/api.sh 'MODULES=["."]' API_NEXT=v0.8.0
  want_exit 0
  want_says 'api: module .: api-next v0.8.0 is a new minor version of a v0 module after v0.7.1, so its API is new by design'

  run go-lib/api.sh 'MODULES=["."]' API_NEXT=v1.0.0
  want_exit 0
  want_says 'api: module .: api-next v1.0.0 is a new major version after v0.7.1, so its API is new by design'

  run go-lib/api.sh 'MODULES=["."]' API_NEXT=v0.7.2
  want_exit 1
  want_says 'api: module .: api-next v0.7.2 is neither a new major version nor a new minor version of a v0 module after v0.7.1, so it allows no change'
  want_says '::error title=go-lib::api: Close: removed'

  # A tag of another module's folder is not this module's next tag.
  run go-lib/api.sh 'MODULES=["."]' API_NEXT=tools/gate/v0.8.0
  want_exit 1

  # A v1 module has no new minor version by design.
  in_work git tag -d v0.7.1 >/dev/null
  in_work git tag v1.4.0 HEAD~1
  run go-lib/api.sh 'MODULES=["."]' API_NEXT=v1.5.0
  want_exit 1
  want_says 'api-next v1.5.0 is neither a new major version nor a new minor version of a v0 module after v1.4.0'
  in_work git tag -d v1.4.0 >/dev/null
  in_work git tag v0.7.1 HEAD~1

  # The release: the tag at HEAD is not compared against, and must be api-next when it is set.
  in_work git tag v0.8.0
  run go-lib/api.sh 'MODULES=["."]' RELEASE_TAG=v0.8.0 API_NEXT=v0.8.0
  want_exit 0
  want_says 'api: module .: v0.8.0 is a new minor version of a v0 module after v0.7.1, so its API is new by design'

  run go-lib/api.sh 'MODULES=["."]' RELEASE_TAG=v0.8.0
  want_exit 1
  want_says 'apidiff wrote example.com/m at v0.7.1'

  run go-lib/api.sh 'MODULES=["."]' RELEASE_TAG=v0.8.0 API_NEXT=v0.9.0
  want_exit 1
  want_says '::error title=go-lib::api: module .: v0.8.0 is released, but api-next is v0.9.0'
}
break_file=go-lib/api.sh
break_from='      case $line in "- "*) bad'
break_to='      case $line in "+ "*) bad'
