# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# A fork's branch is never a batch, whatever its name: whoever opens the fork chooses it. A green
# whole-tree run of a fork's drain-0412 names no tree; nor does one whose head repository is unknown.
tree=0123456789abcdef0123456789abcdef01234567
mac=(MACOS=always 'OS=["ubuntu-latest","macos-latest"]') # the run held a macOS runner
check() {
  run go-lib/proof.sh GATE=success FULL=true EVENT=pull_request 'LABELS=[]' TREE=$tree "${mac[@]}" \
    'BATCH_BRANCH=drain-*' HEAD_REF=drain-0412 REPOSITORY=birdtable/skein HEAD_REPOSITORY=someone/skein
  want_exit 0
  want_out proof-tree ''
  want_says 'a pull request run proves nothing unless it is labelled ci:full'
  run go-lib/proof.sh GATE=success FULL=true EVENT=pull_request_target 'LABELS=[]' TREE=$tree "${mac[@]}" \
    'BATCH_BRANCH=drain-*' HEAD_REF=drain-0412 REPOSITORY=birdtable/skein HEAD_REPOSITORY=someone/skein
  want_out proof-tree ''
  run go-lib/proof.sh GATE=success FULL=true EVENT=pull_request 'LABELS=[]' TREE=$tree "${mac[@]}" \
    'BATCH_BRANCH=drain-*' HEAD_REF=drain-0412 REPOSITORY=birdtable/skein
  want_out proof-tree ''
  run go-lib/proof.sh GATE=success FULL=true EVENT=pull_request 'LABELS=[]' TREE=$tree "${mac[@]}" \
    'BATCH_BRANCH=drain-*' HEAD_REF=drain-0412 HEAD_REPOSITORY=
  want_out proof-tree ''
}
break_file=go-lib/proof.sh
break_from='  [ "${HEAD_REPOSITORY:-}" = "$REPOSITORY" ] || return 1'
break_to='  true || return 1'
