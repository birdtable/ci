# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# no-test-packages names packages that exist: an import path with no package of modules behind it (a
# folder that is gone, or holds tests alone, or a path with an empty, . or .. element, which go test never
# names) is refused before any job runs, so a stale or inert entry is red.
check() {
  put go.mod 'module example.com/lib' '' 'go 1.25'
  put notests/notests.go 'package notests'
  put onlytests/x_test.go 'package onlytests'
  put tools/gate/go.mod 'module example.com/lib/tools/gate' '' 'go 1.25'
  put tools/gate/cmd/main.go 'package main'
  run go-lib/settings.sh 'NO_TEST_PACKAGES=["example.com/lib/notests"]'
  want_exit 0
  run go-lib/settings.sh 'MODULES=[".", "tools/gate"]' 'NO_TEST_PACKAGES=["example.com/lib/notests", "example.com/lib/tools/gate/cmd"]'
  want_exit 0
  run go-lib/settings.sh 'NO_TEST_PACKAGES=["example.com/lib/gone"]'
  want_exit 1
  want_says 'go-lib: refused: no-test-packages names example.com/lib/gone, which is no package of modules'
  run go-lib/settings.sh 'NO_TEST_PACKAGES=["example.com/lib/onlytests"]'
  want_exit 1
  want_says 'no-test-packages names example.com/lib/onlytests, which is no package of modules'
  run go-lib/settings.sh 'NO_TEST_PACKAGES=["example.com/other/notests"]'
  want_exit 1
  want_says 'no-test-packages names example.com/other/notests, which is no package of modules'
  local p
  for p in example.com/lib/tools/gate/../../notests example.com/lib/./notests example.com/lib//notests; do
    run go-lib/settings.sh 'MODULES=[".", "tools/gate"]' "NO_TEST_PACKAGES=[\"$p\"]"
    want_exit 1
    want_says "go-lib: refused: no-test-packages names $p, which is no package of modules"
  done
  run go-lib/settings.sh 'NO_TEST_PACKAGES=example.com/lib/notests'
  want_exit 1
  want_says 'go-lib: refused: no-test-packages is not a JSON list of strings'
}
break_file=go-lib/settings.sh
break_from='    is_package "$p" || refuse'
break_to='    true || refuse'
