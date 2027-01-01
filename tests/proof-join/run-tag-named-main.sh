# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2154
# The branch is read by its full ref: an answer for a tag of its name, or for a longer name, is red.
# shellcheck source=tests/proof-join/common.sh
. "$root/tests/proof-join/common.sh"
check() {
  for ref in refs/tags/main refs/heads/main-2; do
    new_world
    edit "$R/git/ref/heads/main" '.ref = $ref' --arg ref "$ref"
    find_run
    refused "GitHub's answer for the branch main names no commit of refs/heads/main"
  done
}
break_file=go-lib/proof-join-run.sh
break_from='select(.ref == $ref and .object.type == "commit")'
break_to='select(.object.type == "commit")'
