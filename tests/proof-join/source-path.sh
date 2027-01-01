# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2154
# source-script is a file git tracks, named from the root: a path that climbs, an absolute one, an untracked
# file, a folder and a link are refused, and nothing runs.
# shellcheck source=tests/proof-join/common.sh
. "$root/tests/proof-join/common.sh"
check() {
  put tools/pick.sh "echo ran >>ran; echo $S >\"\$PROOF_SOURCE_FILE\""
  in_work ln -s tools/pick.sh link.sh
  commit_work one >/dev/null
  put loose.sh 'echo ran >>ran'
  no() {
    run go-lib/proof-join-source.sh JOB=source "SOURCE_SCRIPT=$1" "DEFAULT_SOURCE=$X"
    want_exit 1
    want_says "the source-script setting$2"
    [ ! -e "$work/ran" ] || fail "$1: want nothing run"
  }
  no tools/../tools/pick.sh ' holds a . or .. part'
  no "$work/tools/pick.sh" ' is an absolute path'
  no 'tools/pick.sh;x' ' holds a character outside'
  no loose.sh ', loose.sh, is not a file git tracks'
  no link.sh ', link.sh, is not a file git tracks'
  no tools ', tools, is not a regular file in the checkout'
}
break_file=content/script-path.sh
break_from='*/../* | */./*)'
break_to='*/./*)'
