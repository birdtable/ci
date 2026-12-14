# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# go-release-proof's module list: resolve-modules.sh reads modules-from (a go.work, a file or a glob) from the
# checkout it runs in, with the same modules-from.sh as go-lib's settings, to the modules output; neither set is
# ["."]. release-plan.sh, which runs before that checkout, refuses the two set together.
plan() { # $@ NAME=value over the defaults
  run go-lib/release-plan.sh OS_PROOF=report 'OS=["ubuntu-latest"]' \
    'OS_PROOF_PATHS=[".github/workflows/nightly.yml"]' 'BUILD_TARGETS=["linux/amd64"]' API=true "$@"
}
check() {
  put plugins/a/go.mod 'module example.com/a'
  put plugins/b/go.mod 'module example.com/b'
  run go-lib/resolve-modules.sh 'MODULES_FROM=plugins/*/go.mod'
  want_exit 0
  want_out modules '["plugins/a","plugins/b"]'
  put plugins/c/go.mod 'module example.com/c'
  run go-lib/resolve-modules.sh 'MODULES_FROM=plugins/*/go.mod'
  want_out modules '["plugins/a","plugins/b","plugins/c"]'
  put go.work 'go 1.23' 'use (' './plugins/b' './plugins/a' ')'
  run go-lib/resolve-modules.sh MODULES_FROM=go.work
  want_out modules '["plugins/a","plugins/b"]'
  put modules.txt '# the modules' 'plugins/c'
  run go-lib/resolve-modules.sh MODULES_FROM=modules.txt
  want_out modules '["plugins/c"]'
  run go-lib/resolve-modules.sh 'MODULES=["plugins/a"]'
  want_out modules '["plugins/a"]'
  run go-lib/resolve-modules.sh
  want_exit 0
  want_out modules '["."]'
  run go-lib/resolve-modules.sh 'MODULES_FROM=nothing/*/go.mod'
  want_exit 1
  want_says 'matches no go.mod'

  plan MODULES_FROM=go.work
  want_exit 0
  plan MODULES_FROM=go.work 'MODULES=["."]'
  want_exit 1
  want_says 'go-release-proof: refused: modules and modules-from are both set'
}
break_file=go-lib/release-plan.sh
break_from='  [ -z "${MODULES:-}" ] || refuse "modules and modules-from are both set: set one"'
break_to='  :'
