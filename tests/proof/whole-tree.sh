# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# A green whole-tree run on a push or a dispatch names its tree as proof-tree, so the caller's
# required job uploads proved-tree-<tree>; a selection, a red gate or the canary names none.
tree=0123456789abcdef0123456789abcdef01234567
mac=(MACOS=always 'OS=["ubuntu-latest","macos-latest"]') # the run held a macOS runner
check() {
  local e
  for e in push workflow_dispatch schedule merge_group; do
    run go-lib/proof.sh GATE=success FULL=true EVENT=$e TREE=$tree "${mac[@]}"
    want_out proof-tree "$tree"
  done
  run go-lib/proof.sh GATE=success FULL=false EVENT=push TREE=$tree "${mac[@]}"
  want_out proof-tree ''
  want_says 'changes answered a selection, not everything'
  run go-lib/proof.sh GATE=failure FULL=true EVENT=push TREE=$tree "${mac[@]}"
  want_out proof-tree ''
  run go-lib/proof.sh GATE=success FULL=true EVENT=push TREE=$tree "${mac[@]}" TARGET_REPOSITORY=birdtable/go-run
  want_out proof-tree ''
  run go-lib/proof.sh GATE=success FULL=true EVENT=push TREE=$tree "${mac[@]}" HUNT=TestX
  want_out proof-tree ''
}
break_file=go-lib/proof.sh
break_from='[ "${FULL:-false}" = true ] || none'
break_to='true || none'
