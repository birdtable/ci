# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# report.sh, against a gh that records each call and answers from the case's files. A red night
# with no standing issue opens one and comments; a red night reopens a closed one; a green night
# closes an open one; a green night with none, a skipped night, and summary mode write nothing; an
# issue that is not the bot's marked one is never touched. The keeper enables the workflow when
# main's last commit is 45 days old, and not at 44. GitHub's refusal is red, naming the call.
sha=1c78c04cb6895e9fdc43118e234e2412891a9c5e
now=1765238400 # 2025-12-09T00:00:00Z
answers() { # $1 the issues listing, $2 main's last commit's date
  mkdir -p "$stub"
  printf '%s' "$1" >"$stub/issues.json"
  printf '{"commit":{"committer":{"date":"%s"}}}' "$2" >"$stub/main.json"
  stub_cmd gh "printf '%s\n' \"\$*\" >>'$stub/calls'
jqf=; prev=
for a in \"\$@\"; do [ \"\$prev\" = --jq ] && jqf=\$a; prev=\$a; done
answer() { if [ -n \"\$jqf\" ]; then jq -r \"\$jqf\" \"\$1\"; else cat \"\$1\"; fi; }
case \"\$*\" in *' -X '*) if [ -e '$stub/refuse' ]; then echo 'gh: Resource not accessible by integration (HTTP 403)' >&2; exit 1; fi ;; esac
case \"\$*\" in
*'issues?state=all'*) answer '$stub/issues.json' ;;
*commits/main*) answer '$stub/main.json' ;;
'api -X POST repos/birdtable/go-proc/issues -f'*) echo 7 ;;
*' -X '*) echo '{}' ;;
*) echo 'gh: Not Found (HTTP 404)' >&2; exit 1 ;;
esac"
  : >"$stub/calls"
}
report() { # $1 result, $@ more NAME=value
  : >"$stub/calls"
  run actions/nightly-report/report.sh "RESULT=$1" MODE=issue KEEPER=false "SHA=$sha" REPO=birdtable/go-proc \
    RUN_URL=https://github.com/birdtable/go-proc/actions/runs/9 "NOW=$now" MOVED=true "${@:2}"
}
calls() { tr '\n' '|' <"$stub/calls"; }
want_calls() { # $1 the calls, each ending in |, with the listing's call as L
  # The listing is quoted: bash 5.2 reads an unquoted & in the replacement as the matched text.
  local listing='api --paginate repos/birdtable/go-proc/issues?state=all&creator=github-actions%5Bbot%5D&per_page=100 --jq '
  local want=${1//L/"$listing"}
  # shellcheck disable=SC2254 # want is a pattern
  case $(calls) in $want) ;; *) fail "gh calls: want '$1', got '$(calls)'" ;; esac
}
marked='<!-- birdtable-ci nightly-report -->'
check() {
  answers '[{"number":3,"state":"open","body":"a person'"'"'s issue"},{"number":5,"state":"open","pull_request":{},"body":"'"$marked"'"}]' 2025-12-01T00:00:00Z
  report failure VULN=failure
  want_exit 0
  want_says 'nightly-report: opened the standing issue #7'
  want_out issue 7
  want_calls "L*|api -X POST repos/birdtable/go-proc/issues -f title=nightly: red -f body=$marked*|api -X POST repos/birdtable/go-proc/issues/7/comments -f body=Red: the night of $sha is red; the vulnerability scan is red. https://github.com/birdtable/go-proc/actions/runs/9|"
  want_summary "nightly-report: the night of $sha is red; the vulnerability scan is red"

  answers '[{"number":4,"state":"closed","body":"'"$marked"'"},{"number":9,"state":"open","body":"'"$marked"'"}]' 2025-12-01T00:00:00Z
  report cancelled
  want_exit 0
  want_says 'nightly-report: reopened the standing issue #4'
  want_calls "L*|api -X PATCH repos/birdtable/go-proc/issues/4 -f state=open|api -X POST repos/birdtable/go-proc/issues/4/comments -f body=Red: *|"

  answers '[{"number":4,"state":"open","body":"'"$marked"'"}]' 2025-12-01T00:00:00Z
  report success
  want_exit 0
  want_says 'nightly-report: closed the standing issue #4'
  want_calls "L*|api -X POST repos/birdtable/go-proc/issues/4/comments -f body=Green: *|api -X PATCH repos/birdtable/go-proc/issues/4 -f state=closed -f state_reason=completed|"

  answers '[{"number":4,"state":"closed","body":"'"$marked"'"}]' 2025-12-01T00:00:00Z
  report success
  want_exit 0
  want_calls 'L*|'
  report skipped
  want_calls ''
  report failure MODE=summary
  want_calls ''
  want_summary "nightly-report: the night of $sha is red"
  report failure MODE=off
  want_calls ''
  want_out issue ''

  # The nightly's unused-skips: each entry named in the summary and the comment, nothing else in it.
  answers '[{"number":4,"state":"open","body":"'"$marked"'"}]' 2025-12-01T00:00:00Z
  report success 'UNUSED_SKIPS=[{"package":"example.invalid/p","system":"linux","test":"TestGone`@x"}]'
  want_exit 0
  want_summary 'nightly-report: listed skip did not happen: `example.invalid/p TestGone?@x` on linux; take it out of allowed-skips'
  case $(calls) in *'listed skip did not happen: `example.invalid/p TestGone?@x` on linux'*) ;; *) fail "the comment does not name the skip: $(calls)" ;; esac
  report success UNUSED_SKIPS=nonsense
  want_exit 1
  want_says "nightly-report: refused: unused-skips is not the nightly's unused-skips output"

  # The keeper: 45 days enables the calling workflow again, 44 does not.
  answers '[]' 2025-10-25T00:00:00Z
  report skipped KEEPER=true WORKFLOW_REF='birdtable/go-proc/.github/workflows/nightly.yml@refs/heads/main'
  want_exit 0
  want_says "nightly-report: keeper: main's last commit is 45 days old; nightly.yml enabled again"
  want_calls '*commits/main*|api -X PUT repos/birdtable/go-proc/actions/workflows/nightly.yml/enable|'
  answers '[]' 2025-10-26T00:00:00Z
  report skipped KEEPER=true WORKFLOW=nightly.yml
  want_says "nightly-report: keeper: main's last commit is 44 days old, under 45"
  want_calls '*commits/main*|'

  answers '[]' 2025-12-01T00:00:00Z
  touch "$stub/refuse"
  report failure
  want_exit 1
  want_says 'nightly-report: GitHub did not open the standing issue: gh: Resource not accessible by integration (HTTP 403)'
  report failure MODE=always
  want_exit 1
  want_says 'nightly-report: refused: mode is not one of issue summary off'
  report finished
  want_exit 1
  want_says "nightly-report: refused: result is 'finished'"
}
break_file=actions/nightly-report/report.sh
break_from='select(.pull_request == null and'
break_to='select('
