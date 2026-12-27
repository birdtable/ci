# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# A green whole-tree batch, a pull request from the caller's own repository whose branch matches
# batch-branch, names its tree, unlabelled (SPEC §8). A branch the glob does not match names none, and
# * stops at / as it does in changes, so drain-* matches drain-0412 and not drain-a/b.
tree=0123456789abcdef0123456789abcdef01234567
mac=(MACOS=always 'OS=["ubuntu-latest","macos-latest"]') # the run held a macOS runner
check() {
  run go-lib/proof.sh GATE=success FULL=true EVENT=pull_request 'LABELS=[]' TREE=$tree "${mac[@]}" \
    'BATCH_BRANCH=drain-*' HEAD_REF=drain-0412 REPOSITORY=birdtable/skein HEAD_REPOSITORY=birdtable/skein
  want_exit 0
  want_out proof-tree "$tree"
  want_says 'a green whole-tree batch'
  run go-lib/proof.sh GATE=success FULL=true EVENT=pull_request 'LABELS=[]' TREE=$tree "${mac[@]}" \
    'BATCH_BRANCH=drain-*' HEAD_REF=fix-0412 REPOSITORY=birdtable/skein HEAD_REPOSITORY=birdtable/skein
  want_out proof-tree ''
  run go-lib/proof.sh GATE=success FULL=true EVENT=pull_request 'LABELS=[]' TREE=$tree "${mac[@]}" \
    'BATCH_BRANCH=drain-*' HEAD_REF=drain-a/b REPOSITORY=birdtable/skein HEAD_REPOSITORY=birdtable/skein
  want_out proof-tree ''
  run go-lib/proof.sh GATE=success FULL=true EVENT=pull_request 'LABELS=[]' TREE=$tree "${mac[@]}" \
    'BATCH_BRANCH=' HEAD_REF=drain-0412 REPOSITORY=birdtable/skein HEAD_REPOSITORY=birdtable/skein
  want_out proof-tree ''
  run go-lib/proof.sh GATE=failure FULL=true EVENT=pull_request 'LABELS=[]' TREE=$tree "${mac[@]}" \
    'BATCH_BRANCH=drain-*' HEAD_REF=drain-0412 REPOSITORY=birdtable/skein HEAD_REPOSITORY=birdtable/skein
  want_out proof-tree ''
  run go-lib/proof.sh GATE=success FULL=false EVENT=pull_request 'LABELS=[]' TREE=$tree "${mac[@]}" \
    'BATCH_BRANCH=drain-*' HEAD_REF=drain-0412 REPOSITORY=birdtable/skein HEAD_REPOSITORY=birdtable/skein
  want_out proof-tree ''
}
break_file=go-lib/proof.sh
break_from='  if [ "$EVENT" = pull_request ] && is_batch; then'
break_to='  if false; then'
