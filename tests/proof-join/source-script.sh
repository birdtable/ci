# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2154
# The commit is the one the script writes to $PROOF_SOURCE_FILE. What it prints decides nothing, its stdin is
# empty, and it is handed none of the runner's own files.
# shellcheck source=tests/proof-join/common.sh
. "$root/tests/proof-join/common.sh"
check() {
  put pick.sh 'echo "source=${PROOF_SOURCE_FILE:-none}"' "echo 'printed 2222222222222222222222222222222222222222'" \
    'env | grep "^GITHUB_\(OUTPUT\|ENV\|PATH\|STATE\|STEP_SUMMARY\)=" && exit 3' 'read -r line && exit 4' "echo $S >\"\$PROOF_SOURCE_FILE\""
  commit_work one >/dev/null
  run go-lib/proof-join-source.sh JOB=source SOURCE_SCRIPT=pick.sh "DEFAULT_SOURCE=$X" GITHUB_ENV=e GITHUB_PATH=p GITHUB_STATE=s
  want_exit 0
  want_out source "$S"
  put fails.sh "echo $S >\"\$PROOF_SOURCE_FILE\"" 'exit 1'
  commit_work two >/dev/null
  run go-lib/proof-join-source.sh JOB=source SOURCE_SCRIPT=fails.sh "DEFAULT_SOURCE=$X"
  want_exit 1
  want_says 'fails.sh failed'
  want_out source '<unset>'
}
break_file=go-lib/proof-join-source.sh
break_from='-u GITHUB_OUTPUT '
break_to=''
