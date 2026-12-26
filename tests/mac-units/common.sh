# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# The helpers of this suite's cases: a repository whose base holds the copy's own table, and a change on it.

all_canary='go-run go-lib go-lib-lint-task go-lib-private node-prepare make-lib-workflow cgo cgo-nightly engine-darwin artifacts'

base_with() { # $@ files the base holds beside the table; sets base
  local f
  put tools/mac-units/units.txt
  cp "$CI/tools/mac-units/units.txt" "$work/tools/mac-units/units.txt"
  for f in "$@"; do put "$f" "$f, a line of its own" 'and one more'; done
  base=$(commit_work base)
}

judge() { # $1 the workflow; commits the working folder as the head and runs the script over the two
  head=$(commit_work head)
  judge_range "$base" "$head" "$1"
}

judge_range() { # $1 base, $2 head, $3 the workflow
  run tools/mac-units/run.sh BASE="$1" HEAD="$2" WORKFLOW="$3"
  want_exit 0
}

units_step() { # $1 workflow, $2 a yq path: that part of its mac-units job's units step
  "${YQ:-yq}" ".jobs.mac-units.steps[] | select(.id == \"units\") | $2" "$CI/.github/workflows/$1"
}

run_step() { # $1 workflow, $2... NAME=value: runs the script of its units step as the workflow has it
  mkdir -p "$work" "$stub" "$out_dir"
  : >"$out_dir/output"
  units_step "$1" .run >"$out_dir/step.sh"
  status=0
  (cd "$work" && env -i PATH="$stub:$PATH" HOME="${HOME:-/tmp}" RUNNER_TEMP="$out_dir" \
    GITHUB_OUTPUT="$out_dir/output" "${@:2}" bash --noprofile --norc -eo pipefail "$out_dir/step.sh") \
    >"$out_dir/log" 2>&1 || status=$?
  want_exit 0
}

b1=b1b1b1b1b1b1b1b1b1b1b1b1b1b1b1b1b1b1b1b1
c1=c1c1c1c1c1c1c1c1c1c1c1c1c1c1c1c1c1c1c1c1

pull_to() { # $1 the base branch, $2 the event's before, if it has one: a pull request's context, its base at b1
  jq -nc --arg ref "$1" --arg sha "$b1" --arg before "${2:-}" \
    '{event_name: "pull_request", event: ({pull_request: {base: {ref: $ref, sha: $sha}}}
      + if $before == "" then {} else {before: $before} end)}'
}

want_base() { # $1 workflow, $2 the github context, $3 the commit its units step asks git for a script; empty: none
  local name value vars asked
  vars=("GITHUB_EVENT_NAME=$(jq -r .event_name <<<"$2")")
  for name in $(units_step "$1" '.env | keys | .[]'); do
    value=$(units_step "$1" ".env.$name")
    if [[ $value == '${{'* ]]; then
      value=$(node "$root/tests/callers/expr.mjs" "$value" "$2" 2>&1) || { fail "$1: $name: no value: $value"; return; }
      value=$(jq -r '. // ""' <<<"$value")
    fi
    vars+=("$name=$value")
  done
  stub_cmd git 'echo "${2%%:*}" >>"$RUNNER_TEMP/asked"; exit 1'
  mkdir -p "$out_dir"
  : >"$out_dir/asked"
  run_step "$1" "${vars[@]}"
  asked=$(cat "$out_dir/asked")
  [ "$asked" = "$3" ] || fail "$1: the base read: want '$3', got '$asked', on $2"
}

want_left() { # $1 the jobs left out of macOS, in the table's order; empty: none is
  want_jq units 'length > 0' 'a yes or a no for each job'
  local no
  no=$(jq -r '[to_entries[] | select(.value == "no") | .key] | join(" ")' <<<"$(got units)" 2>/dev/null) || no='not JSON'
  [ "$no" = "$1" ] || fail "left out: want '$1', got '$no'"
  no=$(jq -r 'join(" ")' <<<"$(got skip)" 2>/dev/null) || no='not JSON'
  [ "$no" = "$1" ] || fail "skip: want '$1', got '$no'"
}

want_all() { # $1 what the line says of the reason; no table was read when units is {}
  [ "$(got skip)" = '[]' ] || fail "skip: want [], got '$(got skip)'"
  jq -e 'all(.[]; . == "yes")' >/dev/null 2>&1 <<<"$(got units)" || fail "units: want no job left out, got '$(got units)'"
  want_out line "macOS: every job runs: $1"
}
