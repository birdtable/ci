# shellcheck shell=bash disable=SC2034,SC2154
# The helpers of this suite's cases: a repository whose base holds the copy's own table, and a change on it.

all_canary='go-run go-lib go-lib-lint-task go-lib-private node-prepare make-lib-workflow cgo cgo-nightly engine-darwin'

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

want_base() { # $1 workflow, $2 the github context, $3 the commit its mac-units step reads as BASE
  local e got
  e=$("${YQ:-yq}" '.jobs.mac-units.steps[] | select(.id == "units") | .env.BASE' "$CI/.github/workflows/$1")
  got=$(node "$root/tests/callers/expr.mjs" "$e" "$2" 2>&1) || got="no value: $got"
  [ "$got" = "\"$3\"" ] || fail "$1: BASE: want \"$3\", got $got, on $2"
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
