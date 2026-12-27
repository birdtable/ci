# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# proof runs in the caller's tree, and batch-branch's globs are data, never expanded against it: a
# top-level file drain-x does not turn drain-* into drain-x, so a batch from drain-y still proves.
tree=0123456789abcdef0123456789abcdef01234567
mac=(MACOS=always 'OS=["ubuntu-latest","macos-latest"]') # the run held a macOS runner
check() {
  put drain-x
  put release/notes.md
  run go-lib/proof.sh GATE=success FULL=true EVENT=pull_request 'LABELS=[]' TREE=$tree "${mac[@]}" \
    'BATCH_BRANCH=drain-*' HEAD_REF=drain-y REPOSITORY=birdtable/skein HEAD_REPOSITORY=birdtable/skein
  want_out proof-tree "$tree"
  put drain-x
  put release/notes.md
  run go-lib/proof.sh GATE=success FULL=true EVENT=pull_request 'LABELS=[]' TREE=$tree "${mac[@]}" \
    'BATCH_BRANCH=release/*' HEAD_REF=release/v2 REPOSITORY=birdtable/skein HEAD_REPOSITORY=birdtable/skein
  want_out proof-tree "$tree"
}
break_file=go-lib/proof.sh
break_from='set -f # no pathname expansion'
break_to='set +f # no pathname expansion'
