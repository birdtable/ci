# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# A night over an unmoved main ran the scan alone, so its proof names no tree: gate is green and
# changes answered everything, but nothing was tested. A moved night names its tree.
tree=0123456789abcdef0123456789abcdef01234567
mac=(MACOS=always 'OS=["ubuntu-latest","macos-latest"]') # the night held a macOS runner
check() {
  run go-lib/proof.sh GATE=success FULL=true EVENT=schedule TREE=$tree "${mac[@]}" MOVED=false
  want_exit 0
  want_out proof-tree ''
  want_says 'proof: no tree: main has not moved: tonight tested nothing'
  run go-lib/proof.sh GATE=success FULL=true EVENT=schedule TREE=$tree "${mac[@]}" MOVED=true
  want_out proof-tree "$tree"
}
break_file=go-lib/proof.sh
break_from='[ "${MOVED:-true}" = true ] || none'
break_to='true || none'
