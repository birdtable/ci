# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# release-plan.sh resolves modules-from as go-lib's settings do (the same modules-from.sh): a go.work, a
# file or a glob, to the modules output; both set is refused; neither set is ["."] as before.
plan() { # $@ NAME=value over the defaults
  run go-lib/release-plan.sh OS_PROOF=report 'OS=["ubuntu-latest"]' \
    'OS_PROOF_PATHS=[".github/workflows/nightly.yml"]' 'BUILD_TARGETS=["linux/amd64"]' API=true "$@"
}
check() {
  put plugins/a/go.mod 'module example.com/a'
  put plugins/b/go.mod 'module example.com/b'
  plan 'MODULES_FROM=plugins/*/go.mod'
  want_exit 0
  want_out modules '["plugins/a","plugins/b"]'
  put plugins/c/go.mod 'module example.com/c'
  plan 'MODULES_FROM=plugins/*/go.mod'
  want_out modules '["plugins/a","plugins/b","plugins/c"]'
  put go.work 'go 1.23' 'use (' './plugins/b' './plugins/a' ')'
  plan MODULES_FROM=go.work
  want_out modules '["plugins/a","plugins/b"]'
  put modules.txt '# the modules' 'plugins/c'
  plan MODULES_FROM=modules.txt
  want_out modules '["plugins/c"]'
  plan 'MODULES=["plugins/a"]'
  want_out modules '["plugins/a"]'
  plan
  want_exit 0
  want_out modules '["."]'
  plan MODULES_FROM=go.work 'MODULES=["."]'
  want_exit 1
  want_says 'go-release-proof: refused: modules and modules-from are both set'
  plan 'MODULES_FROM=nothing/*/go.mod'
  want_exit 1
  want_says 'matches no go.mod'
}
break_file=go-lib/release-plan.sh
break_from='  [ -z "${MODULES:-}" ] || refuse "modules and modules-from are both set: set one"'
break_to='  :'
