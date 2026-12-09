# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# A pull request labelled ci:full runs the whole tree, and proves it only when the caller set
# proof-from-label: true. Unlabelled, or with the setting false, it names no tree.
tree=0123456789abcdef0123456789abcdef01234567
check() {
  run go-lib/proof.sh GATE=success FULL=true EVENT=pull_request 'LABELS=["ci:full"]' TREE=$tree PROOF_FROM_LABEL=true
  want_exit 0
  want_out proof-tree "$tree"
  run go-lib/proof.sh GATE=success FULL=true EVENT=pull_request 'LABELS=["ci:full"]' TREE=$tree PROOF_FROM_LABEL=false
  want_out proof-tree ''
  want_says 'a ci:full run proves nothing unless proof-from-label is true'
  run go-lib/proof.sh GATE=success FULL=true EVENT=pull_request 'LABELS=[]' TREE=$tree PROOF_FROM_LABEL=true
  want_out proof-tree ''
}
break_file=go-lib/proof.sh
break_from='  [ "${PROOF_FROM_LABEL:-false}" = true ] || none'
break_to='  true || none'
