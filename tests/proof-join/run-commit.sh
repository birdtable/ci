# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2154
# The source is a full sha in small letters, of a commit the repository has.
# shellcheck source=tests/proof-join/common.sh
. "$root/tests/proof-join/common.sh"
check() {
  new_world
  for s in '' main 1111111 "$(printf %s "$T" | tr a A)" "$S/../$S"; do
    find_run "SOURCE=$s"
    refused 'the source commit is not a full 40-hex commit sha in lower case'
  done
  find_run "SOURCE=$X"
  refused "octo/words has no commit $X"
}
break_file=go-lib/proof-join-run.sh
break_from='hex40 "$source" ||'
break_to='true ||'
