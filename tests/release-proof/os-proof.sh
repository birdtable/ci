# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# os-proof.sh, against recorded answers (SPEC §8, os-proof): the nights at the tag's tree hold a red
# macOS leg (one domain green, one red) and a red Intel macOS report. report passes and prints the
# macOS leg; require is red naming it, and not the green systems nor the report-only Intel one; off
# asks GitHub nothing and prints nothing. A night at another tree, green on macOS, does not count,
# and a runner no night ran is absent.
tree=4b825dc642cb6eb9a060e54bf8d69288fbee4904
other=d8329fc1cc938780ffdd9f94e0d364e0ea74f579
run_json() { # $1 id, $2 tree, $3 created_at
  jq -n -c --argjson id "$1" --arg tree "$2" --arg at "$3" \
    '{id: $id, event: "schedule", status: "completed", conclusion: "failure", head_branch: "main",
      path: ".github/workflows/nightly.yml", created_at: $at, html_url: "https://github.com/birdtable/go-proc/actions/runs/\($id)",
      head_commit: {tree_id: $tree}, repository: {full_name: "birdtable/go-proc"},
      head_repository: {full_name: "birdtable/go-proc"}}'
}
answers() {
  mkdir -p "$stub"
  jq -n -c "{workflow_runs: [$(run_json 50 $other 2026-12-09T03:00:00Z),$(run_json 40 $tree 2026-12-08T03:00:00Z)]}" >"$stub/runs.json"
  printf '%s' '{"total_count":5,"jobs":[{"id":1,"name":"nightly / unit core","conclusion":"success"},
    {"id":2,"name":"nightly / os-leg windows-latest core","conclusion":"success"},
    {"id":3,"name":"nightly / os-leg macos-latest core","conclusion":"success"},
    {"id":4,"name":"nightly / os-leg macos-latest io","conclusion":"failure"},
    {"id":5,"name":"nightly / os-report macos-15-intel core","conclusion":"failure"}]}' >"$stub/jobs-40.json"
  printf '%s' '{"total_count":2,"jobs":[{"id":6,"name":"nightly / os-leg macos-latest core","conclusion":"success"},
    {"id":7,"name":"nightly / os-leg macos-latest io","conclusion":"success"}]}' >"$stub/jobs-50.json"
  stub_cmd gh "printf '%s\n' \"\$*\" >>'$stub/calls'
case \"\$*\" in
*/workflows/nightly.yml/runs\?branch=main*) cat '$stub/runs.json' ;;
*/runs/*/jobs*) a=\"\$*\"; id=\${a#*runs/}; cat '$stub/jobs-'\"\${id%%/*}\"'.json' ;;
*) echo 'gh: Not Found (HTTP 404)' >&2; exit 1 ;;
esac"
}
proof() { # $1 os-proof, $@ more NAME=value
  run go-lib/os-proof.sh "OS_PROOF=$1" REPO=birdtable/go-proc TREE=$tree \
    'PATHS=[".github/workflows/nightly.yml"]' 'OS=["ubuntu-latest","windows-latest","macos-latest","macos-15-intel"]' "${@:2}"
}
check() {
  answers
  proof report
  want_exit 0
  want_says '::warning title=os-proof::os-proof: macos-latest: red in https://github.com/birdtable/go-proc/actions/runs/40'
  want_says 'os-proof: windows-latest: green in https://github.com/birdtable/go-proc/actions/runs/40'
  want_says 'os-proof: macos-15-intel: red in https://github.com/birdtable/go-proc/actions/runs/40 (report-only'
  want_out os-proof '{"ubuntu-latest":"green","windows-latest":"green","macos-latest":"red","macos-15-intel":"red"}'

  proof require
  want_exit 1
  want_says '::error title=os-proof::os-proof: macos-latest: red in https://github.com/birdtable/go-proc/actions/runs/40'
  want_not_says '::error title=os-proof::os-proof: windows-latest'
  want_not_says '::error title=os-proof::os-proof: macos-15-intel'
  want_says 'os-proof: require: 1 system(s) not green'

  proof require 'OS=["ubuntu-latest","ubuntu-24.04-arm"]'
  want_exit 1
  want_says "os-proof: ubuntu-24.04-arm: not run by any night of tree $tree"

  rm -f "$stub/calls"
  proof off
  want_exit 0
  want_out os-proof '{}'
  [ ! -s "$out_dir/log" ] || fail "off printed: $(tr '\n' '|' <"$out_dir/log")"
  [ ! -s "$stub/calls" ] || fail "off asked GitHub: $(tr '\n' '|' <"$stub/calls")"

  stub_cmd gh 'echo "gh: API rate limit exceeded (HTTP 403)" >&2; exit 1'
  proof require
  want_exit 1
  want_says "os-proof: GitHub did not list nightly.yml's runs: gh: API rate limit exceeded (HTTP 403)"
  proof report
  want_exit 0
  want_out os-proof '{}'

  proof maybe
  want_exit 1
  want_says 'go-release-proof: refused: os-proof is not one of require report off'
}
break_file=go-lib/os-proof.sh
break_from='if all(.[]; .ok) then "green"'
break_to='if any(.[]; .ok) then "green"'
