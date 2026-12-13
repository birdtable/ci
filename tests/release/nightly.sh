# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# release-nightly.sh, against a fake gh that answers each API path from a fixture file and applies
# --jq with jq, as gh does. Green: a dispatch or a schedule on main, under two days old, whose scanned
# files (go.mod, go.sum, a nested module's, and each .go file but a test's) are the tag's, path and
# blob, and whose job nightly / deps succeeded; a test's .go file and a file that is not Go may differ.
# Red, each for its reason: no completed run, a run over two days old, a module file or a .go file
# that differs, or a module file missing, a truncated tree, a tag with no
# go.mod, a deps job that failed, was skipped or is absent, an API error, and a name that is not a
# workflow file, which asks GitHub nothing.
tag=1111111111111111111111111111111111111111
night=2222222222222222222222222222222222222222
now=1796900000 # 2026-12-10T10:53:20Z
runs=repos/o/r/actions/workflows/long-runs.yml/runs

fake_gh() {
  stub_cmd gh 'printf "%s\n" "$*" >>"$FX/calls"
[ "$1" = api ] || { echo "gh: not api: $*" >&2; exit 2; }
path=$2
shift 2
q=.
while [ $# -gt 0 ]; do
  case $1 in
    --jq) q=$2; shift 2 ;;
    *) shift ;;
  esac
done
f=$FX/$(printf "%s" "$path" | tr "/?&=" "____")
[ -f "$f" ] || { echo "gh: Not Found (HTTP 404)" >&2; exit 1; }
jq -r "$q" "$f"'
}
answer() { # $1 an API path, $2 its JSON
  mkdir -p "$stub/fx"
  printf '%s\n' "$2" >"$stub/fx/$(printf '%s' "$1" | tr '/?&=' '____')"
}
listing() { # $1 event, $2 the runs, "" for none
  answer "$runs?event=$1&branch=main&status=completed&per_page=1" "{\"workflow_runs\":[${2}]}"
}
a_run() { echo "{\"id\":$1,\"created_at\":\"$2\",\"event\":\"$3\"}"; }
tree() { # $1 commit, $2... "<path> <blob>"
  local items='' p
  for p in "${@:2}"; do items+="${items:+,}{\"path\":\"${p% *}\",\"type\":\"blob\",\"sha\":\"${p#* }\"}"; done
  answer "repos/o/r/git/trees/$1?recursive=1" "{\"truncated\":false,\"tree\":[{\"path\":\"tools\",\"type\":\"tree\",\"sha\":\"t\"},$items]}"
}
deps() { # $1 run id, $2 the deps job's conclusion, "" for no such job
  local jobs='{"name":"nightly / fuzz","conclusion":"success"}'
  [ -z "$2" ] || jobs+=",{\"name\":\"nightly / deps\",\"conclusion\":\"$2\"}"
  answer "repos/o/r/actions/runs/$1/jobs?filter=latest&per_page=100" "{\"jobs\":[$jobs]}"
}
good() {
  rm -rf "$stub"
  fake_gh
  listing schedule "$(a_run 6 2026-12-09T03:00:00Z schedule)"
  listing workflow_dispatch "$(a_run 7 2026-12-10T03:00:00Z workflow_dispatch)"
  answer repos/o/r/actions/runs/7 "{\"head_sha\":\"$night\"}"
  answer repos/o/r/actions/runs/6 '{"head_sha":"3333333333333333333333333333333333333333"}'
  tree $tag 'go.mod m1' 'go.sum s1' 'tools/go.mod m2' 'tools/go.sum s2' 'main.go g1' 'cmd/x/x.go g2' 'tools/gen.go g3' 'main_test.go t1' 'README.md r1'
  tree $night 'go.mod m1' 'go.sum s1' 'tools/go.mod m2' 'tools/go.sum s2' 'main.go g1' 'cmd/x/x.go g2' 'tools/gen.go g3' 'main_test.go t0' 'README.md r0'
  deps 7 success
  deps 6 failure
}
read_it() { run go-lib/release-nightly.sh FX="$stub/fx" REPO=o/r SHA=$tag NIGHTLY="${1-long-runs.yml}" NOW=$now GH_TOKEN=t; }
red_for() { # $1 what the refusal says
  read_it
  want_exit 1
  want_says "::error title=go-lib::go-release: nightly-vuln: refused: $1"
  want_summary "nightly-vuln: red: $1"
}
check() {
  # The newer of a schedule and a dispatch is read: the dispatch, run 7, whose scanned files are the
  # tag's; main_test.go and README.md differ, and neither is scanned.
  good
  read_it
  want_exit 0
  want_says "go-release: nightly-vuln: run 7 (workflow_dispatch) of long-runs.yml, 2026-12-10T03:00:00Z, at $night: nightly / deps passed"
  want_summary "nightly-vuln: passed in run 7 (workflow_dispatch)"

  # A schedule, when it is the newer.
  good
  listing schedule "$(a_run 8 2026-12-10T05:00:00Z schedule)"
  answer repos/o/r/actions/runs/8 "{\"head_sha\":\"$night\"}"
  deps 8 success
  read_it
  want_exit 0
  want_says 'run 8 (schedule)'

  good
  listing schedule ''
  listing workflow_dispatch ''
  red_for 'no scheduled or dispatched run of long-runs.yml on main has completed'

  good
  listing schedule ''
  listing workflow_dispatch "$(a_run 7 2026-12-08T09:00:00Z workflow_dispatch)"
  red_for 'the last run of long-runs.yml on main, run 7 (workflow_dispatch), began 2026-12-08T09:00:00Z, more than two days ago'

  good
  tree $night 'go.mod m1' 'go.sum OLD' 'tools/go.mod m2' 'tools/go.sum s2' 'main.go g1' 'cmd/x/x.go g2' 'tools/gen.go g3'
  red_for "run 7 of long-runs.yml read $night, whose scanned files are not the tag's (go.sum)"

  # The code changed after the night: the scan says nothing of the tag's, though its graph is the same.
  good
  tree $night 'go.mod m1' 'go.sum s1' 'tools/go.mod m2' 'tools/go.sum s2' 'main.go g1' 'cmd/x/x.go OLD' 'tools/gen.go g3'
  red_for "run 7 of long-runs.yml read $night, whose scanned files are not the tag's (cmd/x/x.go), so its scan says nothing of the tag's code"

  good
  tree $night 'go.mod m1' 'go.sum s1' 'tools/go.mod m2' 'tools/go.sum s2' 'main.go g1' 'cmd/x/x.go g2'
  red_for "run 7 of long-runs.yml read $night, whose scanned files are not the tag's (tools/gen.go), so its scan says nothing of the tag's code"

  good
  tree $tag 'go.mod m1' 'go.sum s1' 'tools/go.mod m2' 'main.go g1' 'cmd/x/x.go g2' 'tools/gen.go g3'
  red_for "run 7 of long-runs.yml read $night, whose scanned files are not the tag's (tools/go.sum), so its scan says nothing of the tag's code"

  good
  answer "repos/o/r/git/trees/$night?recursive=1" '{"truncated":true,"tree":[]}'
  red_for "GitHub truncated the tree of $night"

  good
  tree $tag 'README.md r1'
  tree $night 'README.md r1'
  red_for "the tag's commit $tag holds no go.mod"

  good
  deps 7 failure
  red_for 'the nightly / deps job of run 7 (workflow_dispatch) of long-runs.yml ended failure'

  good
  deps 7 skipped
  red_for 'the nightly / deps job of run 7 (workflow_dispatch) of long-runs.yml ended skipped'

  good
  deps 7 ''
  red_for 'run 7 (workflow_dispatch) of long-runs.yml has no job named nightly / deps'

  good
  rm -f "$stub/fx/repos_o_r_actions_runs_7"
  red_for 'reading run 7 of long-runs.yml: gh: Not Found (HTTP 404)'

  good
  read_it '../long-runs.yml'
  want_exit 1
  want_says "nightly-vuln '../long-runs.yml' is not a workflow file's name"
  [ ! -s "$stub/fx/calls" ] || fail "a name that is not a workflow file asked GitHub: $(tr '\n' '|' <"$stub/fx/calls")"
}
break_file=go-lib/release-nightly.sh
break_from='  success) ;;'
break_to='  success | skipped) ;;'
