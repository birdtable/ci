# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# The fake gh and the good night of the nightly* cases, which source this file. It is no case.
tag=1111111111111111111111111111111111111111
night=2222222222222222222222222222222222222222
now=1796900000 # 2026-12-10T10:53:20Z
runs=repos/o/r/actions/workflows/long-runs.yml/runs

fake_gh() {
  stub_cmd gh 'printf "%s\n" "$*" >>"$FX/calls"
[ "$1" = api ] || { echo "gh: not api: $*" >&2; exit 2; }
path=$2
shift 2
q=. all=
while [ $# -gt 0 ]; do
  case $1 in
    --jq) q=$2; shift 2 ;;
    --paginate) all=yes; shift ;;
    *) shift ;;
  esac
done
f=$FX/$(printf "%s" "$path" | tr "/?&=" "____")
[ -f "$f" ] || { echo "gh: Not Found (HTTP 404)" >&2; exit 1; }
jq -r "$q" "$f" || exit 1
# The pages after the first, as gh --paginate reads them; at a page that fails it exits 1, whatever it printed.
for ((n = 2; ; n++)); do
  [ -n "$all" ] && [ -e "$f.page-$n" ] || exit 0
  [ "$(cat "$f.page-$n")" != 502 ] || { echo "gh: Server Error (HTTP 502)" >&2; exit 1; }
  jq -r "$q" "$f.page-$n" || exit 1
done'
}
answer() { # $1 an API path, $2 its JSON
  mkdir -p "$stub/fx"
  printf '%s\n' "$2" >"$stub/fx/$(printf '%s' "$1" | tr '/?&=' '____')"
}
listing() { # $1 event, $2 the runs, "" for none
  answer "$runs?event=$1&branch=main&per_page=10" "{\"workflow_runs\":[${2}]}"
}
a_run() { echo "{\"id\":$1,\"created_at\":\"$2\",\"event\":\"$3\",\"status\":\"${4:-completed}\"}"; }
tree() { # $1 commit, $2... "<path> <blob>"
  local items='' p
  for p in "${@:2}"; do items+="${items:+,}{\"path\":\"${p% *}\",\"type\":\"blob\",\"sha\":\"${p#* }\"}"; done
  answer "repos/o/r/git/trees/$1?recursive=1" "{\"truncated\":false,\"tree\":[{\"path\":\"tools\",\"type\":\"tree\",\"sha\":\"t\"},$items]}"
}
deps() { # $1 run id, $2 the deps job's conclusion, "" for no such job
  local jobs='{"name":"nightly / fuzz","conclusion":"success"}' n=1
  [ -z "$2" ] || { n=2; jobs+=",{\"name\":\"nightly / deps\",\"status\":\"completed\",\"conclusion\":\"$2\"}"; }
  page "$1" 1 "{\"total_count\":$n,\"jobs\":[$jobs]}"
}
page() { # $1 run id, $2 the page, $3 its JSON, or 502 for a page that fails
  local path="repos/o/r/actions/runs/$1/jobs?filter=latest&per_page=30"
  [ "$2" = 1 ] || path+=.page-$2
  answer "$path" "$3"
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
going() { # run 7 goes on, over run 6, which passed. $1 its deps job's status, "" for no such job yet, $2 its conclusion as JSON
  good
  listing workflow_dispatch "$(a_run 7 2026-12-10T03:00:00Z workflow_dispatch in_progress)"
  answer repos/o/r/actions/runs/6 "{\"head_sha\":\"$night\"}"
  deps 6 success
  if [ -z "$1" ]; then
    deps 7 ''
  else
    page 7 1 "{\"total_count\":1,\"jobs\":[{\"name\":\"nightly / deps\",\"status\":\"$1\",\"conclusion\":$2}]}"
  fi
}
read_it() { run go-lib/release-nightly.sh FX="$stub/fx" REPO=o/r SHA=$tag NIGHTLY="${1-long-runs.yml}" NOW=$now GH_TOKEN=t; }
red_for() { # $1 what the refusal says
  read_it
  want_exit 1
  want_says "::error title=go-lib::go-release: nightly-vuln: refused: $1"
  want_summary "nightly-vuln: red: $1"
}
