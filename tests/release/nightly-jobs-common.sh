# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# The fake gh and the good night of the nightly-jobs* cases, which source this file. It is no case.
tag=1111111111111111111111111111111111111111
other=2222222222222222222222222222222222222222
smoke='nightly / extra-check smoke ubuntu-latest'
build='nightly / extra-check build ubuntu-latest'
one='{"workflow": "long-runs.yml", "jobs": ["nightly / extra-check smoke ubuntu-latest"]}'

answer() { # $1 an API path, $2 its JSON, or 502 for one that fails
  mkdir -p "$stub/fx"
  printf '%s\n' "$2" >"$stub/fx/$(printf '%s' "$1" | tr '/?&=' '____')"
}
list_path() { echo "repos/o/r/actions/workflows/long-runs.yml/runs?event=$1&branch=main&head_sha=$tag&per_page=100"; }
listing() { # $1 event, $2... the runs
  local IFS=,
  answer "$(list_path "$1")" "{\"total_count\":$(($# - 1)),\"workflow_runs\":[${*:2}]}"
}
a_run() { # $1 id, $2 created_at's day, $3 event, $4 status, $5 attempt, $6 head_sha, $7 head_branch
  echo "{\"id\":$1,\"created_at\":\"2026-12-$2T03:00:00Z\",\"event\":\"$3\",\"status\":\"${4:-completed}\",\"run_attempt\":${5:-1},\"head_sha\":\"${6:-$tag}\",\"head_branch\":\"${7:-main}\"}"
}
a_job() { # $1 its name, $2 its conclusion, $3 its status
  jq -c -n --arg name "$1" --arg c "${2:-success}" --arg s "${3:-completed}" '{name: $name, status: $s, conclusion: $c, run_attempt: 1}'
}
page() { # $1 run id, $2 the page, $3 its JSON, or 502
  answer "repos/o/r/actions/runs/$1/jobs?filter=latest&per_page=30&page=$2" "$3"
}
jobs_of() { # $1 run id, $2... its jobs, at most a page
  local all
  all=$(printf '%s\n' "${@:2}" | jq -c -s 'to_entries | map(.value + {id: (.key + 1)}) | {total_count: length, jobs: .}')
  page "$1" 1 "$all"
}
# Run 7, a dispatch, is newer than run 6, a schedule; each passed both jobs.
good() {
  rm -rf "$stub"
  stub_cmd gh 'printf "%s\n" "$*" >>"$FX/calls"
[ "$1" = api ] || { echo "gh: not api: $*" >&2; exit 2; }
f=$FX/$(printf "%s" "$2" | tr "/?&=" "____")
[ -f "$f" ] || { echo "gh: Not Found (HTTP 404)" >&2; exit 1; }
[ "$(cat "$f")" != 502 ] || { echo "gh: Server Error (HTTP 502)" >&2; exit 1; }
cat "$f"'
  listing schedule "$(a_run 6 08 schedule)"
  listing workflow_dispatch "$(a_run 7 09 workflow_dispatch)"
  jobs_of 6 "$(a_job "$smoke")" "$(a_job "$build")"
  jobs_of 7 "$(a_job "$smoke")" "$(a_job "$build")"
}
read_it() { run go-lib/release-nightly-jobs.sh FX="$stub/fx" REPO=o/r SHA=$tag NIGHTLY_JOBS="${1-$one}" GH_TOKEN=t; }
green() { # $1 the run read, $2 the value
  read_it "${2-$one}"
  want_exit 0
  want_summary "nightly-jobs: passed in run $1 "
}
red_for() { # $1 what the refusal says, $2 the value
  read_it "${2-$one}"
  want_exit 1
  want_says "::error title=go-lib::go-release: nightly-jobs: refused: "
  want_says "$1"
  want_summary 'nightly-jobs: red: '
}
unusable() { # $1 why, $2 the value: red, and GitHub is asked nothing
  good
  red_for "nightly-jobs cannot be used: $1" "$2"
  [ ! -s "$stub/fx/calls" ] || fail "an unusable value asked GitHub: $(tr '\n' '|' <"$stub/fx/calls")"
}
