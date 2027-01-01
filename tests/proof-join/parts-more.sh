# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2154
# A file nobody named is red, beside the others, in a folder of theirs or in one of its own, and so is an empty folder.
# shellcheck source=tests/proof-join/common.sh
. "$root/tests/proof-join/common.sh"
check() {
  local more
  handed
  for more in extra race-1/extra race-3/race.json; do
    mkdir -p "$(dirname "$parts/$more")"
    echo more >"$parts/$more"
    held
    want_exit 1
    want_says 'files and folders came, and the job fetch named 5'
    aside "$parts/$more"
  done
  held
  want_exit 1
  want_says '6 files and folders came, and the job fetch named 5'
  aside "$parts/race-3"
  held
  want_exit 0
}
break_file=go-lib/proof-join-parts.sh
break_from='[ "$have" -eq "$want" ] ||'
break_to='true ||'
