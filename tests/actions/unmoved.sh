# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# report.sh on a night over an unmoved main, which ran the vulnerability scan alone: green, it
# writes nothing on an open standing issue, since a red night's tests are no greener for it; red, it
# comments as any red night does. A green night with no moved output is refused, and so is a moved
# output that is not true or false.
sha=1c78c04cb6895e9fdc43118e234e2412891a9c5e
marked='<!-- birdtable-ci nightly-report -->'
check() {
  mkdir -p "$stub"
  printf '[{"number":4,"state":"open","body":"%s"}]' "$marked" >"$stub/issues.json"
  stub_cmd gh "printf '%s\n' \"\$*\" >>'$stub/calls'
jqf=; prev=
for a in \"\$@\"; do [ \"\$prev\" = --jq ] && jqf=\$a; prev=\$a; done
case \"\$*\" in
*'issues?state=all'*) jq -r \"\$jqf\" '$stub/issues.json' ;;
*' -X '*) echo '{}' ;;
*) echo 'gh: Not Found (HTTP 404)' >&2; exit 1 ;;
esac"
  set -- RESULT=success MODE=issue KEEPER=false "SHA=$sha" REPO=birdtable/go-proc RUN_URL=https://github.com/birdtable/go-proc/actions/runs/9
  : >"$stub/calls"
  run actions/nightly-report/report.sh "$@" MOVED=false
  want_exit 0
  [ ! -s "$stub/calls" ] || fail "gh calls: want none, got '$(tr '\n' '|' <"$stub/calls")'"
  want_out issue ''
  want_summary "nightly-report: main has not moved from $sha; the vulnerability scan alone ran, green"

  : >"$stub/calls"
  run actions/nightly-report/report.sh "$@" RESULT=failure MOVED=false
  want_exit 0
  grep -q "issues/4/comments -f body=Red: the night of $sha is red" "$stub/calls" ||
    fail "gh calls: want a red comment on #4, got '$(tr '\n' '|' <"$stub/calls")'"

  : >"$stub/calls"
  run actions/nightly-report/report.sh "$@" MOVED=true
  want_exit 0
  grep -q 'issues/4 -f state=closed' "$stub/calls" || fail "gh calls: want #4 closed, got '$(tr '\n' '|' <"$stub/calls")'"

  run actions/nightly-report/report.sh "$@"
  want_exit 1
  want_says "nightly-report: refused: moved is empty on a green night: pass the nightly's moved output"
  run actions/nightly-report/report.sh "$@" MOVED=yes
  want_exit 1
  want_says "nightly-report: refused: moved is 'yes', not true or false"
  run actions/nightly-report/report.sh "$@" RESULT=skipped
  want_exit 0
}
break_file=actions/nightly-report/report.sh
break_from='[ "${MOVED:-}" = true ] || night=unmoved'
break_to='true || night=unmoved'
