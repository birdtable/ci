# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2154
# join-script is a file git tracks in the caller's repository, named from its root, or nothing runs.
# shellcheck source=tests/proof-join/common.sh
. "$root/tests/proof-join/common.sh"
check() {
  local way
  handed
  put join.sh 'echo ran'
  put folder/join.sh 'echo ran'
  commit_work one >/dev/null
  put new.sh 'echo ran'
  cp "$work/join.sh" "$work/../join.sh"
  for way in ../join.sh "$work/join.sh" new.sh folder folder/../join.sh ./join.sh 'join.sh; echo ran' none.sh; do
    joined_by "$way"
    want_exit 1
    want_says 'the join-script setting'
    want_not_says 'running'
  done
  joined_by ''
  want_exit 1
  want_says 'the join-script setting is empty'
}
break_file=go-lib/proof-join-script.sh
break_from='|| refuse "$why"'
break_to='|| true'
