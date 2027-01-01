# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2154
# A download GitHub refuses is red and names the right it takes, and so is a step with no run found before it.
# shellcheck source=tests/proof-join/common.sh
. "$root/tests/proof-join/common.sh"
check() {
  new_world
  new_archives
  find_run
  proven_by 900
  down "$R/actions/artifacts/9002/zip"
  take
  want_exit 1
  want_says 'could not download the artifact race-2, 9002, which takes actions: read: '
  want_says 'HTTP 500'
  aside "$state/proof-run.json"
  take
  want_exit 1
  want_says 'there is no list of artifacts to take'
}
break_file=go-lib/proof-join-take.sh
break_from='[ "${ends[0]}" = 0 ] ||'
break_to='true ||'
