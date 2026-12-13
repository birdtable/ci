# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# The public-text caller has no job-level `if`, so a push to a draft pull request still calls the workflow
# and the required check keeps its name, public-text / public-text: a caller's job skipped by an `if` is
# reported as `public-text`, and the check reads as missing. The skip is the called workflow's own: its job
# has no `if`, every step after the first notice reads READ, and a draft push takes a group of its own.
check() {
  put repo/go.mod 'module example.com/publictext'
  put repo/.github/workflows/public-text.yml 'name: public-text' 'on: [pull_request]' 'jobs:' '  public-text:' \
    "    if: \${{ github.event.action != 'synchronize' || !github.event.pull_request.draft }}" \
    '    uses: birdtable/ci/.github/workflows/public-text.yml@main'
  status=0
  (cd "$work" && env -i PATH="$PATH" HOME="${HOME:-/tmp}" ${YQ:+YQ="$YQ"} \
    node "$CI/tools/callers/generate.mjs" repo --notes notes.md) >"$work/log" 2>&1 || status=$?
  [ "$status" = 0 ] || { fail "exit status: want 0, got $status: $(tr '\n' '|' <"$work/log")"; return; }
  local got
  got=$("${YQ:-yq}" '.jobs."public-text" | has("if")' "$work/repo/.github/workflows/public-text.yml")
  [ "$got" = false ] || fail "the generated caller's job has an if: want none, got has-if=$got"
  local wf=$CI/.github/workflows/public-text.yml
  got=$("${YQ:-yq}" '.jobs."public-text" | has("if")' "$wf")
  [ "$got" = false ] || fail "the called workflow's job has an if: want none, got has-if=$got"
  got=$("${YQ:-yq}" '.jobs."public-text".steps | map(select(.if == null)) | length' "$wf")
  [ "$got" = 0 ] || fail "want every step of the called workflow to read READ, got $got without an if"
  got=$("${YQ:-yq}" '.concurrency.group | contains("-unread-")' "$wf")
  [ "$got" = true ] || fail "the called workflow's group has no group of its own for a draft push"
}
# The caller written with the job's if, which reports the check as public-text and leaves public-text / public-text missing.
break_file=tools/callers/generate.mjs
break_from="jobs:\\n  public-text:\\n    uses:"
break_to="jobs:\\n  public-text:\\n    if: \\\${{ github.event.action != 'synchronize' || !github.event.pull_request.draft }}\\n    uses:"
