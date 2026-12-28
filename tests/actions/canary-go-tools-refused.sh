# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# tools/canary/go-tools-refused.sh, canary's go-tools job, over a stubbed gh: green on a call refused at its
# own step for its event; red on a green call, on one red for another reason, on one that fetched the
# caller's code, on one red at another step, and when its job or its annotations cannot be read.
answer() { # $1 the refusal step's conclusion, $2 the later steps', $3 the annotation, $4 the job's name
  jq -n --arg r "$1" --arg l "$2" --arg n "${4-go-tools-refused, red by design / write}" '
    {total_count: 2, jobs: [{id: 6, name: "cgo", steps: []}, {id: 7, name: $n, steps: (
      [{name: "a push to main, with prepare and tools-bin", conclusion: $r}]
      + (["check out the run\u0027s own commit", "set up Go, the cache (read) and the tools", "prepare",
          "write the shared tools"] | map({name: ., conclusion: $l})))}]}' >"$tmp/jobs.json"
  jq -n --arg m "$3" '[{annotation_level: "failure", message: $m},
    {annotation_level: "failure", message: "Process completed with exit code 1."}]' >"$tmp/notes.json"
}
judge() { # $1 the call's result, $2 the exit wanted
  run tools/canary/go-tools-refused.sh "RESULT=$1" REPO=o/r RUN_ID=5 "ANSWERS=$tmp"
  want_exit "$2"
}
check() {
  local says="go-tools: the event is 'pull_request', not a push, so nothing runs"
  stub_cmd gh 'case "$*" in
*repos/o/r/actions/runs/5/jobs*) cat "$ANSWERS/jobs.json" ;;
*repos/o/r/check-runs/7/annotations*) cat "$ANSWERS/notes.json" ;;
*) echo "stub gh: unexpected $*" >&2; exit 1 ;;
esac'
  answer failure skipped "$says"
  judge failure 0
  want_says "$says"
  judge success 1
  want_says "want failure, got 'success'"
  answer failure skipped "go-tools: the ref is 'refs/pull/7/merge', not refs/heads/main, so nothing runs"
  judge failure 1
  want_says "want the error '$says'"
  answer failure success "$says"
  judge failure 1
  want_says "want the step 'check out the run's own commit' skipped, got 'success'"
  answer success skipped "$says"
  judge failure 1
  want_says "with prepare and tools-bin' red, got 'success'"
  answer failure skipped "$says" other
  judge failure 1
  want_says 'want one job named'
  stub_cmd gh 'exit 1'
  judge failure 1
  want_says "the run's jobs could not be read"
}
break_file=tools/canary/go-tools-refused.sh
break_from='.annotation_level == "failure" and .message == $m'
break_to='.annotation_level == "failure"'
