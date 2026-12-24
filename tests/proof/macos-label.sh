# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# A caller on macos: label labelled ci:full and not ci:os runs no macOS runner, so its green
# whole-tree run names no tree. With ci:os the list holds one, and it names the tree. The run stays
# green either way. A push and a merge-queue run have no labels, so neither is told to add one.
tree=0123456789abcdef0123456789abcdef01234567
says='proof: no tree: the run left macOS out, and only macos: never says the library is not tested there'
check() {
  local e
  run go-lib/proof.sh GATE=success FULL=true EVENT=pull_request 'LABELS=["ci:full"]' TREE=$tree PROOF_FROM_LABEL=true \
    MACOS=label 'OS=["ubuntu-latest","windows-latest"]'
  want_exit 0
  want_out proof-tree ''
  want_says "$says; the ci:os label adds macos-latest, read at the next push or after draft and ready"
  run go-lib/proof.sh GATE=success FULL=true EVENT=pull_request 'LABELS=["ci:full","ci:os"]' TREE=$tree PROOF_FROM_LABEL=true \
    MACOS=label 'OS=["ubuntu-latest","windows-latest","macos-latest"]'
  want_out proof-tree "$tree"
  for e in push merge_group; do
    run go-lib/proof.sh GATE=success FULL=true EVENT=$e TREE=$tree MACOS=label 'OS=["ubuntu-latest"]'
    want_out proof-tree ''
    want_says "$says"
    want_not_says 'ci:os'
  done
}
break_file=go-lib/proof.sh
break_from='    [ "$mac" = true ] || none'
break_to='    [ "$mac" = true ] || :'
