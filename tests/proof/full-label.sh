# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# A pull request labelled ci:full runs the whole tree, and proves it only when the caller set
# proof-from-label: true. Unlabelled, with the setting false, with changes answering a selection, or
# with the gate red, it names no tree.
tree=0123456789abcdef0123456789abcdef01234567
mac=(MACOS=always 'OS=["ubuntu-latest","macos-latest"]') # the run held a macOS runner
check() {
  run go-lib/proof.sh GATE=success FULL=true EVENT=pull_request 'LABELS=["ci:full"]' TREE=$tree "${mac[@]}" PROOF_FROM_LABEL=true
  want_exit 0
  want_out proof-tree "$tree"
  run go-lib/proof.sh GATE=success FULL=true EVENT=pull_request 'LABELS=["ci:full"]' TREE=$tree "${mac[@]}" PROOF_FROM_LABEL=false
  want_out proof-tree ''
  want_says 'a ci:full run proves nothing unless proof-from-label is true'
  run go-lib/proof.sh GATE=success FULL=true EVENT=pull_request 'LABELS=[]' TREE=$tree "${mac[@]}" PROOF_FROM_LABEL=true
  want_out proof-tree ''
  # Labelled and allowed, but changes answered a selection: no tree, whatever the label says.
  run go-lib/proof.sh GATE=success FULL=false EVENT=pull_request 'LABELS=["ci:full"]' TREE=$tree "${mac[@]}" PROOF_FROM_LABEL=true
  want_out proof-tree ''
  want_says 'changes answered a selection, not everything'
  # Labelled and allowed, and the gate red: no tree.
  run go-lib/proof.sh GATE=failure FULL=true EVENT=pull_request 'LABELS=["ci:full"]' TREE=$tree "${mac[@]}" PROOF_FROM_LABEL=true
  want_out proof-tree ''
}
break_file=go-lib/proof.sh
break_from='  [ "${PROOF_FROM_LABEL:-false}" = true ] || none'
break_to='  true || none'
