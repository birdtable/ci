# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# A scan-only run names no proof tree: gate is green and changes answered everything, but moved.sh
# said unmoved, so nothing was tested.
tree=0123456789abcdef0123456789abcdef01234567
mac=(MACOS=always 'OS=["ubuntu-latest","macos-latest"]') # the night held a macOS runner
check() {
  run go-lib/moved.sh EVENT=workflow_dispatch SCAN_ONLY=true
  want_exit 0
  run go-lib/proof.sh GATE=success FULL=true EVENT=workflow_dispatch TREE=$tree "${mac[@]}" "MOVED=$(got moved)"
  want_exit 0
  want_out proof-tree ''
  want_says 'proof: no tree: main has not moved: tonight tested nothing'
}
break_file=go-lib/moved.sh
break_from='true) answer false "scan-only: the vulnerability scan alone" ;;'
break_to='true) ;;'
