# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2154
# An artifact with no sha256 in GitHub's record is red: its bytes could not be held to anything.
# shellcheck source=tests/proof-join/common.sh
. "$root/tests/proof-join/common.sh"
check() {
  for digest in null '""' '"sha512:cc"' '"sha256:cc"'; do
    new_world
    edit "$(artifact_of 900 race-1)" '.artifacts[0].digest = $digest' --argjson digest "$digest"
    find_run
    refused "run 900's artifact race-1 is not taken: GitHub records no sha256 of it"
  done
}
break_file=go-lib/proof-join-run.sh
break_from='elif (.digest | tostring | test("\\Asha256:[0-9a-f]{64}\\z") | not) then'
break_to='elif false then'
