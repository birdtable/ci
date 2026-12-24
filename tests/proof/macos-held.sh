# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# Under macos: always and auto, a run that held a macOS runner gate reads names its tree, whichever
# macos- or xcode- label it was, not macos-latest alone. A batch is held to the same rule as any other
# proof source.
tree=0123456789abcdef0123456789abcdef01234567
check() {
  local m r
  for m in always auto; do
    for r in macos-latest macos-26 macos-latest-xlarge xcode-27; do
      run go-lib/proof.sh GATE=success FULL=true EVENT=push TREE=$tree MACOS=$m "OS=[\"ubuntu-latest\",\"$r\"]"
      want_out proof-tree "$tree"
    done
  done
  run go-lib/proof.sh GATE=success FULL=true EVENT=pull_request 'LABELS=[]' TREE=$tree MACOS=label 'OS=["ubuntu-latest"]' \
    'BATCH_BRANCH=drain-*' HEAD_REF=drain-0412 REPOSITORY=birdtable/skein HEAD_REPOSITORY=birdtable/skein
  want_exit 0
  want_out proof-tree ''
  want_says 'the run left macOS out'
}
break_file=go-lib/proof.sh
break_from='      elif is_macos "$r"; then'
break_to='      elif [ "$r" = macos-latest ]; then'
