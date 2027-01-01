# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2154
# An artifact of more than 10 MiB is red before it is downloaded.
# shellcheck source=tests/proof-join/common.sh
. "$root/tests/proof-join/common.sh"
check() {
  new_world
  edit "$(artifact_of 900 race-1)" '.artifacts[0].size_in_bytes = 10485761'
  find_run
  refused "run 900's artifact race-1 is not taken: it has 10485761 bytes, and 10485760 are read"
}
break_file=go-lib/proof-join-run.sh
break_from=' or .size_in_bytes > $max then'
break_to=' then'
