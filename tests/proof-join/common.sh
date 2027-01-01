# shellcheck shell=bash disable=SC2016,SC2034,SC2120,SC2154,SC2329
# What proof-join-run.sh's cases share: a world of GitHub's answers, each a file named after its API path, and a
# stand-in for gh that serves them. A path with no file is a 404; a file that ends in .down beside it is a 500.
#
# The world as new_world makes it is green. In octo/words, the commit $S on main has the tree $T and the first
# parent $P, and the merged pull request with the head $H made it. Run 900 of test.yml ran at $H before the merge.
S=1111111111111111111111111111111111111111
P=2222222222222222222222222222222222222222
H=3333333333333333333333333333333333333333
M=4444444444444444444444444444444444444444
X=5555555555555555555555555555555555555555
T=aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa
T2=bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb
proofs='[{"job":"race (1, 2)","artifact":"race-1","file":"race.json"},{"job":"race (2, 2)","artifact":"race-2","file":"race.json"},{"job":"windows"}]'
by_hand=.github/workflows/proofs.yml

key() { printf '%s' "$1" | LC_ALL=C tr -c 'A-Za-z0-9._-' '_'; }
answer() { cat >"$world/$(key "$1")"; }                     # $1 the path; the answer is on stdin
edit() {                                                    # $1 the path, $2 a jq filter, $3... its arguments
  local f
  f=$world/$(key "$1")
  jq "${@:3}" "$2" "$f" >"$f.new" && mv "$f.new" "$f"
}
gone() { rm -f "$world/$(key "$1")"; }
down() { : >"$world/$(key "$1").down"; }

R=repos/octo/words
pr_runs="$R/actions/workflows/test.yml/runs?head_sha=$H&exclude_pull_requests=true&per_page=100"
hand_runs="$R/actions/workflows/proofs.yml/runs?head_sha=$S&exclude_pull_requests=true&per_page=100"
pulls="$R/commits/$S/pulls?per_page=100"
hand_file="$R/contents/$by_hand?ref=$S"
jobs_of() { printf '%s' "$R/actions/runs/$1/jobs?filter=latest&per_page=30&page=1"; }
artifact_of() { printf '%s' "$R/actions/runs/$1/artifacts?name=$2&per_page=100"; }

# a_run <id> <workflow file's name> <event> <head> <time> prints one run as GitHub lists it.
a_run() {
  jq -n --argjson id "$1" --arg path ".github/workflows/$2" --arg event "$3" --arg head "$4" --arg at "$5" '
    {id: $id, path: $path, event: $event, head_sha: $head, created_at: $at, run_started_at: $at, run_attempt: 1,
     status: "completed", conclusion: "success", repository: {full_name: "octo/words"}, head_repository: {full_name: "octo/words"},
     html_url: "https://github.com/octo/words/actions/runs/\($id)",
     referenced_workflows: [{path: "birdtable/ci/.github/workflows/go-lib.yml@main", sha: "6666666666666666666666666666666666666666"}]}'
}
# jobs_and_artifacts <run id> <head> gives a run its four green jobs and its two artifacts.
jobs_and_artifacts() {
  local n
  jq -n --argjson run "$1" '["race (1, 2)", "race (2, 2)", "windows", "lint"] | {total_count: length,
    jobs: [to_entries[] | {id: ($run * 10 + .key), name: .value, status: "completed", conclusion: "success", run_attempt: 1}]}' |
    answer "$(jobs_of "$1")"
  for n in 1 2; do
    jq -n --argjson run "$1" --arg head "$2" --argjson n "$n" '{total_count: 1, artifacts: [{id: ($run * 10 + $n), name: "race-\($n)",
      expired: false, size_in_bytes: 400, digest: ("sha256:" + "c" * 64), workflow_run: {id: $run, head_sha: $head}}]}' |
      answer "$(artifact_of "$1" "race-$n")"
  done
}
# add_run <listing's path> <a_run's arguments> puts a run into a listing, with its jobs and artifacts.
add_run() {
  edit "$1" '.workflow_runs = [$run] + .workflow_runs | .total_count += 1' --argjson run "$(a_run "${@:2}")"
  jobs_and_artifacts "$2" "$5"
}
# hand_says <lines...> makes them the by-hand workflow's text at $S.
hand_says() {
  printf '%s\n' "$@" | jq -R -s --arg path "$by_hand" '{type: "file", path: $path, encoding: "base64", content: @base64}' |
    answer "$hand_file"
}

new_world() {
  world=${work%/work}/world
  state=${work%/work}/state
  rm -rf "$world" "$state"
  mkdir -p "$world" "$state"
  jq -n --arg s "$S" --arg t "$T" --arg p "$P" '{sha: $s, tree: {sha: $t}, parents: [{sha: $p}]}' | answer "$R/git/commits/$S"
  jq -n --arg s "$H" --arg t "$T" --arg p "$P" '{sha: $s, tree: {sha: $t}, parents: [{sha: $p}]}' | answer "$R/git/commits/$H"
  jq -n --arg m "$M" '{ref: "refs/heads/main", object: {type: "commit", sha: $m}}' | answer "$R/git/ref/heads/main"
  jq -n --arg s "$S" '{merge_base_commit: {sha: $s}}' | answer "$R/compare/$S...$M?per_page=1"
  jq -n --arg p "$P" '{merge_base_commit: {sha: $p}}' | answer "$R/compare/$P...$H?per_page=1"
  jq -n --arg s "$S" --arg h "$H" '[{number: 7, merge_commit_sha: $s, merged_at: "2026-05-01T12:00:00Z",
    base: {ref: "main", repo: {full_name: "octo/words"}}, head: {sha: $h, repo: {full_name: "octo/words"}}}]' | answer "$pulls"
  hand_says 'name: proofs' 'on:' '  workflow_dispatch:' 'jobs: {}'
  echo '{"total_count": 0, "workflow_runs": []}' | answer "$pr_runs"
  echo '{"total_count": 0, "workflow_runs": []}' | answer "$hand_runs"
  add_run "$pr_runs" 900 test.yml pull_request "$H" 2026-05-01T10:00:00Z
  # One read-only call of one path, or the stand-in answers nothing.
  stub_cmd gh "[ \"\$#\" = 2 ] && [ \"\$1\" = api ] || { echo 'not one read' >&2; exit 9; }
f=$world/\$(printf '%s' \"\$2\" | LC_ALL=C tr -c 'A-Za-z0-9._-' '_')
[ ! -e \"\$f.down\" ] || { echo 'gh: Server Error (HTTP 500)' >&2; exit 1; }
[ -f \"\$f\" ] || { echo 'gh: Not Found (HTTP 404)' >&2; exit 1; }
cat \"\$f\""
}
# No pull request made the commit: only a run by hand can prove it.
no_pull() { echo '[]' | answer "$pulls"; }

find_run() { # $@ NAME=value pairs that take the place of these
  run go-lib/proof-join-run.sh JOB=fetch REPO=octo/words GH_TOKEN=none "SOURCE=$S" DEFAULT_BRANCH=main \
    WORKFLOW=.github/workflows/test.yml "BY_HAND_WORKFLOW=$by_hand" "PROOFS=$proofs" "STATE=$state" "$@"
}
proven_by() { # $1 the run's id
  want_exit 0
  [ "$(jq -r '.run' "$state/proof-run.json" 2>/dev/null)" = "$1" ] || fail "proof-run.json: want run $1, got $(cat "$state/proof-run.json" 2>/dev/null)"
}
refused() { # $1 a text of the log
  want_exit 1
  want_says "$1"
  [ ! -e "$state/proof-run.json" ] || fail "proof-run.json: want none after a refusal"
}
