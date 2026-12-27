# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# A batch is a pull_request run, as tree-proof reads one: a pull_request_target run from a batch branch
# of the same repository names no tree.
tree=0123456789abcdef0123456789abcdef01234567
mac=(MACOS=always 'OS=["ubuntu-latest","macos-latest"]') # the run held a macOS runner
check() {
  run go-lib/proof.sh GATE=success FULL=true EVENT=pull_request_target 'LABELS=[]' TREE=$tree "${mac[@]}" \
    'BATCH_BRANCH=drain-*' HEAD_REF=drain-0412 REPOSITORY=birdtable/skein HEAD_REPOSITORY=birdtable/skein
  want_out proof-tree ''
}
break_file=go-lib/proof.sh
break_from='  if [ "$EVENT" = pull_request ] && is_batch; then'
break_to='  if is_batch; then'
