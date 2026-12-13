# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# setup-go-lib/save's gate, for the shared tools' entry: written from main's schedule or dispatch at its own
# commit, after a miss, and by no pull request, never when the entry was restored whole (exact), and never
# when the tools were installed with the cache off. The cache's own entry is judged apart from it.
break_file=actions/setup-go-lib/save/gate.sh
break_from='if [ "${SETUP_GO_LIB_TOOLS_HIT:-}" = miss ]; then'
break_to='if [ "${SETUP_GO_LIB_TOOLS_HIT:-}" != off ]; then'
gate() { # $1 ref, $2 event, $3 the cache's hit, $4 the shared tools' key, $5 their hit
  run actions/setup-go-lib/save/gate.sh "WORKSPACE=$work" "SHA=$sha" "REF=$1" "EVENT=$2" \
    SETUP_GO_LIB_KEY=k "SETUP_GO_LIB_HIT=$3" "SETUP_GO_LIB_TOOLS_KEY=$4" "SETUP_GO_LIB_TOOLS_HIT=$5"
  want_exit 0
}
check() {
  put f 1
  sha=$(commit_work c)
  gate refs/heads/main schedule miss tk miss
  want_out save true
  want_out save-tools true
  gate refs/heads/main workflow_dispatch exact tk miss
  want_out save false
  want_out save-tools true
  gate refs/heads/main schedule miss tk exact
  want_out save true
  want_out save-tools false
  gate refs/heads/main schedule miss tk off
  want_out save-tools false
  gate refs/heads/main schedule miss '' ''
  want_out save true
  want_out save-tools false
  gate refs/pull/7/merge pull_request miss tk miss
  want_out save false
  want_out save-tools false
  gate refs/heads/main push miss tk miss
  want_out save-tools false
  run actions/setup-go-lib/save/gate.sh "WORKSPACE=$work" "SHA=0000000000000000000000000000000000000000" REF=refs/heads/main EVENT=schedule \
    SETUP_GO_LIB_KEY=k SETUP_GO_LIB_HIT=miss SETUP_GO_LIB_TOOLS_KEY=tk SETUP_GO_LIB_TOOLS_HIT=miss
  want_out save-tools false
}
