# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2154
# A pull request into another branch gives no head.
# shellcheck source=tests/proof-join/common.sh
. "$root/tests/proof-join/common.sh"
check() {
  new_world
  edit "$pulls" '.[0].base.ref = "next"'
  find_run
  refused "no pull request's run counts for $S: its pull request went into next of octo/words, not main of octo/words"
}
break_file=go-lib/proof-join-run.sh
break_from=' or .base.ref != $branch then'
break_to=' then'
