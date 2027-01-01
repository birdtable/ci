# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2154
# A pull request from a fork gives no head.
# shellcheck source=tests/proof-join/common.sh
. "$root/tests/proof-join/common.sh"
check() {
  new_world
  edit "$pulls" '.[0].head.repo.full_name = "mallory/words"'
  find_run
  refused "no pull request's run counts for $S: its pull request came from a fork, mallory/words"
}
break_file=go-lib/proof-join-run.sh
break_from='elif .head.repo.full_name != $repo then'
break_to='elif false then'
