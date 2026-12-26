# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# release-nightly.sh, against a fake gh that answers each API path from a fixture file and applies
# --jq with jq, as gh does. Green: a dispatch or a schedule on main, under two days old, whose scanned
# files (go.mod, go.sum, a nested module's, and each .go file but a test's) are the tag's, path and
# blob, and whose job nightly / deps succeeded; a test's .go file and a file that is not Go may differ.
# Red, each for its reason: no run, a run over two days old, a module file or a .go file
# that differs, or a module file missing, a truncated tree, a tag with no
# go.mod, a deps job that failed, was skipped or is absent, an API error, and a name that is not a
# workflow file, which asks GitHub nothing.
# shellcheck source=tests/release/nightly-common.sh
. "$suite_dir/nightly-common.sh"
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
  red_for 'no scheduled or dispatched run of long-runs.yml on main that could be read has a nightly / deps job that ended'

  good
  listing schedule ''
  listing workflow_dispatch "$(a_run 7 2026-12-08T09:00:00Z workflow_dispatch)"
  red_for 'the newest run of long-runs.yml on main left to read, run 7 (workflow_dispatch), began 2026-12-08T09:00:00Z, more than two days ago'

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
