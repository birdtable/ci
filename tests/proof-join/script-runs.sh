# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2154
# The caller's join-script gets the files, the run record, the commit and an empty folder, and none of the runner's own files.
# shellcheck source=tests/proof-join/common.sh
. "$root/tests/proof-join/common.sh"
check() {
  handed
  put join.sh 'if env | grep -E "^GITHUB_(OUTPUT|ENV|PATH|STATE|STEP_SUMMARY)="; then exit 3; fi' 'if read -r _; then exit 4; fi' \
    '[ -z "$(ls -A "$PROOF_OUT")" ] || exit 5' '[ "$(jq -r .source "$PROOF_RUN")" = "$PROOF_SOURCE" ] || exit 6' \
    "[ \"\$PROOF_SOURCE\" = $S ] || exit 7" 'cat "$PROOF_PARTS"/race-*/race.json >"$PROOF_OUT/cells.txt"'
  commit_work one >/dev/null
  joined_by join.sh GITHUB_ENV=e GITHUB_PATH=p GITHUB_STATE=s
  want_exit 0
  left
  want_exit 0
  want_says 'artifact: join: cells.txt, 32 bytes, sha256 '
  [ "$(cat "$(answer_of file)")" = $'cells of race 1\ncells of race 2' ] || fail 'file: want the joined cells'
  [ "$(answer_of sha256)" = "$(sum_of "$(answer_of file)")" ] || fail "sha256: want the joined file's, got '$(answer_of sha256)'"
  put fails.sh 'echo done >"$PROOF_OUT/cells.txt"' 'exit 1'
  commit_work two >/dev/null
  joined_by fails.sh
  want_exit 1
  want_says 'fails.sh failed'
  want_out out '<unset>'
}
break_file=go-lib/proof-join-script.sh
break_from='-u GITHUB_OUTPUT '
break_to=''
