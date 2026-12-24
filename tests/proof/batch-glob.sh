# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# proof reads batch-branch as changes reads it: * and ? stop at /, ** does not, and a dot is a dot. A
# branch proof calls a batch is one that changes ran whole, so drain-* names no tree for drain-a/b.
tree=0123456789abcdef0123456789abcdef01234567
mac=(MACOS=always 'OS=["ubuntu-latest","macos-latest"]') # the run held a macOS runner
batch() { # $1 batch-branch, $2 head ref
  run go-lib/proof.sh GATE=success FULL=true EVENT=pull_request 'LABELS=[]' TREE=$tree "${mac[@]}" \
    "BATCH_BRANCH=$1" "HEAD_REF=$2" REPOSITORY=birdtable/skein HEAD_REPOSITORY=birdtable/skein
}
check() {
  batch 'drain-*' drain-a/b
  want_out proof-tree ''
  batch 'drain-?' drain-/
  want_out proof-tree ''
  batch 'drain/**' drain/a/b
  want_out proof-tree "$tree"
  batch 'v1.x' v1-x
  want_out proof-tree ''
  batch 'fix-* drain-*' drain-7
  want_out proof-tree "$tree"
}
break_file=go-lib/proof.sh
break_from='        re="${re}[^/]*"'
break_to='        re="$re.*"'
