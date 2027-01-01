# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2154
# An artifact GitHub no longer keeps is red, by its name.
# shellcheck source=tests/proof-join/common.sh
. "$root/tests/proof-join/common.sh"
check() {
  new_world
  edit "$(artifact_of 900 race-1)" '.artifacts[0].expired = true'
  find_run
  refused "run 900's artifact race-1 is not taken: it has expired"
}
break_file=go-lib/proof-join-run.sh
break_from='| [$all[] | select(.expired == false)]'
break_to='| $all'
