# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# moved.sh, against recorded answers: a schedule run at a commit an earlier night tested (its unit
# job finished red) is unmoved, though a newer night at that commit ran deps alone; an earlier run
# cancelled before its unit jobs ended, a pull request's run and a fork's run of the same commit
# leave it moved; a dispatch always runs, asking nothing; and GitHub failing the question runs the
# night, never skips it.
sha=1c78c04cb6895e9fdc43118e234e2412891a9c5e
run_json() { # $1 id, $2 event, $3 conclusion, $4 head repository
  jq -n -c --argjson id "$1" --arg event "$2" --arg c "$3" --arg hr "$4" --arg sha "$sha" \
    '{id: $id, event: $event, status: "completed", conclusion: $c, head_sha: $sha, head_branch: "main",
      path: ".github/workflows/nightly.yml", repository: {full_name: "birdtable/go-proc"},
      head_repository: {full_name: $hr}}'
}
gh_answers() { # $1 the runs' JSON list: writes a gh stub that answers the listing and each run's jobs
  mkdir -p "$stub"
  jq -n -c --argjson runs "$1" '{workflow_runs: $runs}' >"$stub/runs.json"
  printf '%s' '{"total_count":2,"jobs":[{"id":1,"run_attempt":1,"name":"nightly / changes","conclusion":"success"},{"id":2,"run_attempt":1,"name":"nightly / deps","conclusion":"success"}]}' >"$stub/jobs-30.json"
  printf '%s' '{"total_count":1,"jobs":[{"id":1,"run_attempt":1,"name":"nightly / unit core","conclusion":"failure"}]}' >"$stub/jobs-20.json"
  printf '%s' '{"total_count":1,"jobs":[{"id":1,"run_attempt":1,"name":"nightly / unit core","conclusion":"cancelled"}]}' >"$stub/jobs-10.json"
  printf '%s' '{"total_count":1,"jobs":[{"id":1,"run_attempt":1,"name":"unit core","conclusion":"success"}]}' >"$stub/jobs-5.json"
  stub_cmd gh "printf '%s\n' \"\$*\" >>'$stub/calls'
case \"\$*\" in
*/workflows/nightly.yml/runs\?head_sha=$sha*) cat '$stub/runs.json' ;;
*/runs/*/jobs*) a=\"\$*\"; id=\${a#*runs/}; cat '$stub/jobs-'\"\${id%%/*}\"'.json' ;;
*) echo 'gh: Not Found (HTTP 404)' >&2; exit 1 ;;
esac"
}
nightly() { # $@ more NAME=value
  run go-lib/moved.sh EVENT=schedule REPO=birdtable/go-proc SHA=$sha RUN_ID=99 \
    WORKFLOW_REF=birdtable/go-proc/.github/workflows/nightly.yml@refs/heads/main "$@"
}
check() {
  gh_answers "[$(run_json 30 schedule success birdtable/go-proc),$(run_json 20 schedule failure birdtable/go-proc)]"
  nightly
  want_exit 0
  want_out moved false
  want_says 'moved: false: run 20 tested 1c78c04cb6895e9fdc43118e234e2412891a9c5e already'

  rm -f "$stub/calls"
  gh_answers "[$(run_json 10 schedule cancelled birdtable/go-proc),$(run_json 5 pull_request success birdtable/go-proc),$(run_json 6 schedule success birdtable/fork)]"
  nightly
  want_out moved true
  want_says 'moved: true: no earlier night tested'

  rm -f "$stub/calls"
  nightly EVENT=workflow_dispatch
  want_out moved true
  [ ! -s "$stub/calls" ] || fail "a dispatch asked GitHub: $(tr '\n' '|' <"$stub/calls")"

  stub_cmd gh 'echo "gh: API rate limit exceeded (HTTP 403)" >&2; exit 1'
  nightly
  want_exit 0
  want_out moved true
  want_says 'so the night runs: gh: API rate limit exceeded (HTTP 403)'

  nightly ONLY_IF_MOVED=maybe
  want_exit 1
  want_says 'go-lib: refused: only-if-moved is not true or false'
}
break_file=go-lib/moved.sh
break_from='select(.conclusion == "success" or .conclusion == "failure")'
break_to='select(.conclusion != null)'
