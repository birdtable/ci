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

# ------------------------------------------------------------------------------------------------
# What the proving run uploaded, and the steps after the run was found.

new_folder() { mktemp -d "${work%/work}/$1.XXXXXX"; }
aside() { [ ! -e "$1" ] || mv "$1" "$(new_folder aside)/"; } # $1 what an earlier try left, out of the way

# new_archives gives the world's two artifacts an archive each, a zip with race.json, and the sha256 GitHub records.
new_archives() {
  local n
  files=$(new_folder files) # to make archives from
  zips=$(new_folder zips)   # the archives
  for n in 1 2; do
    echo "cells of race $n" >"$files/race.json"
    pack "$n.zip" race.json
    served "$n" "$zips/$n.zip"
  done
}
pack() { # $1 the archive's name in zips, $2... names in files, or options of zip's; a link is packed as a link
  (cd "$files" && zip -q -X -y "$zips/$1" "${@:2}") || fail "zip could not make $1"
}
renamed() { # $1 an archive in zips, $2 a text in it, $3 one as long that takes its place, $4 the new archive
  FROM=$2 TO=$3 perl -0777 -pe 's/\Q$ENV{FROM}\E/$ENV{TO}/g' "$zips/$1" >"$zips/$4"
  ! cmp -s "$zips/$1" "$zips/$4" || fail "$1 does not hold '$2'"
}
sum_of() { if command -v sha256sum >/dev/null 2>&1; then sha256sum <"$1"; else shasum -a 256 <"$1"; fi | cut -c1-64; }
served() { # $1 1 or 2, $2 a file: what GitHub serves as the archive of race-1 or race-2, and records the sha256 of
  answer "$R/actions/artifacts/900$1/zip" <"$2"
  edit "$(artifact_of 900 "race-$1")" '.artifacts[0].digest = "sha256:" + $sum' --arg sum "$(sum_of "$2")"
}

take() {
  aside "$state/archives"
  run go-lib/proof-join-take.sh JOB=fetch REPO=octo/words GH_TOKEN=none "STATE=$state"
}
unpack() {
  aside "$state/parts"
  run go-lib/proof-join-unpack.sh JOB=fetch "STATE=$state"
}
hand() { run go-lib/proof-join-hand.sh JOB=fetch "STATE=$state"; }

taken() { # the world, its run found and its archives downloaded
  new_world
  new_archives
  find_run
  proven_by 900
  take
  want_exit 0
}
unpack_red() { # $1 an archive in zips that takes race-1's place, $2 a text of the log
  cp "$zips/$1" "$state/archives/race-1.zip"
  unpack
  want_exit 1
  want_says "$2"
}
handed() { # the same, unpacked, and the files as the job join gets them, in parts, with their sums
  taken
  unpack
  want_exit 0
  hand
  want_exit 0
  sums=$(got sums)
  parts=$(new_folder came)/parts
  cp -R "$state/parts" "$parts"
}
held() { run go-lib/proof-join-parts.sh JOB=join "PARTS=$parts" "SUMS=$sums"; }
joined_by() { # $1 a script of the caller's, $2... NAME=value
  run go-lib/proof-join-script.sh JOB=join "JOIN_SCRIPT=$1" "PARTS=$parts" "${@:2}"
}
# left judges what the join-script left in PROOF_OUT with the workflow's own command. run passes a script no
# argument, so this is a run of its own, and answer_of reads what it gave out.
left() {
  local folder
  folder=$(got out)
  : >"$out_dir/left"
  status=0
  env -i PATH="$PATH" HOME="${HOME:-/tmp}" TMPDIR="${TMPDIR:-/tmp}" GITHUB_OUTPUT="$out_dir/left" RUNNER_TEMP="$out_dir" \
    JOB=join "FETCHED=$folder" bash "$CI/content/artifact-fetched.sh" --print-sha256 >"$out_dir/log" 2>&1 || status=$?
}
answer_of() { sed -n "s/^$1=//p" "$out_dir/left"; }
