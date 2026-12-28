# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# setup-go-lib/save's gate on main's push at its own commit: the shared tools' entry after a miss, and never
# the Go cache, whatever setup-go-lib restored of it. A push at each merge that wrote it would push the
# nightly's entries out.
# shellcheck source=tests/actions/shared-tools-gate-common.sh
. "$suite_dir/shared-tools-gate-common.sh"
break_from='push) writes=tools ;;'
break_to='push) writes=all ;;'
check() {
  local hit
  put f 1
  sha=$(commit_work c)
  for hit in miss partial exact; do
    gate refs/heads/main push "$hit" tk miss
    want_saves false true
    want_says "main's push writes no Go cache; main's push writes the shared tools, tk"
  done
  for hit in exact off ''; do
    gate refs/heads/main push miss tk "$hit"
    want_saves false false
  done
  gate refs/heads/main push miss '' ''
  want_saves false false
}
