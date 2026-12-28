# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# The gate step gets toJSON(needs) in one environment variable, which holds 131072 bytes at most on Linux, and with
# it every output of changes: each copy of the tables, every quote escaped. With the tables at their limit, the
# changes part stays under 98304 bytes, in go-lib and in go-nightly, which leaves 32 KiB for the other jobs.
# shellcheck source=/dev/null
. "$suite_dir/split-deal-common.sh"

outputs_json() { # the last run's $GITHUB_OUTPUT as one JSON object, name -> value
  jq -R -s -c 'gsub("\r"; "") | reduce split("\n")[] as $l ({o: {}};
    if .end then (if $l == .end then del(.end) else .o[.key] += $l + "\n" end)
    elif ($l | test("^[a-z-]+<<")) then ($l | split("<<")) as $p | .key = $p[0] | .end = $p[1] | .o[$p[0]] = ""
    elif ($l | contains("=")) then ($l | index("=")) as $i | .o[$l[:$i]] = $l[$i + 1:]
    else . end) | .o' <"$out_dir/output"
}

# needs_bytes prints the bytes of the changes part of NEEDS: the outputs that workflow $1 lists under its job changes,
# read from the file, so that a copy added there counts. An output of split or plan that its script did not write is
# an error; the outputs of the other steps are $work/given.json's, else empty.
needs_bytes() {
  sed -n '/^  changes:$/,/^    steps:$/p' "$CI/.github/workflows/$1" | sed -n '/^    outputs:$/,/^    steps:$/p' |
    jq -R -s --slurpfile split "$work/split.json" --slurpfile plan "$work/plan.json" --slurpfile given "$work/given.json" '
      {split: $split[0], plan: $plan[0]} as $steps
      | [gsub("\r"; "") | split("\n")[] | capture("^      (?<name>[a-z0-9-]+): \\$\\{\\{ (?<from>.*) \\}\\}$")
          | [.from | capture("steps\\.(?<step>[a-z0-9-]+)\\.outputs\\.(?<out>[a-z0-9-]+)")] as $f
          | (if $f == [] then error("no step in " + .from) else $f[0] end) as $s
          | $steps[$s.step] as $o
          | {key: .name, value: (if $o == null then $given[0][$s.out] // ""
              elif $o | has($s.out) then $o[$s.out]
              else error("no output " + $s.step + "." + $s.out) end)}]
      | from_entries | if has("unit") and has("legs") then {changes: {result: "success", outputs: .}} else error("no legs") end' |
    wc -c | tr -d ' '
}

check() {
  repo
  # Two runners of 20 jobs each, every job with a share. Names of 8 bytes: the shorter the name, the more its two
  # escaped quotes weigh.
  put times.json "{\"macos-latest\":$seconds,\"macos-15\":$seconds}"
  jq -n -c '{"./kern": {rest: 1, tests: ([range(3000) | {key: "Test\(. + 1000)", value: (4000 - .)}] | from_entries)}}
    | {"macos-latest": ., "macos-15": .}' >"$work/tests.json"
  jq -n -c '{os: "[\"macos-latest\",\"macos-15\"]", domains: "[\"engine\",\"cli\",\"gate\",\"rest\"]", "race-parts": "[\"engine\"]"}' \
    >"$work/given.json"
  local w n tables night
  for w in go-lib.yml go-nightly.yml; do
    run go-lib/split.sh "${in[@]}" 'OS=["macos-latest","macos-15"]' 'SPLIT={"macos":{"by":"time","parts":20}}'
    want_exit 0
    outputs_json >"$work/split.json"
    tables=$(jq '.split | fromjson | [.[].jobs[].shares[].deal | tojson | length] | add' "$work/split.json" | tr -d '\r')
    [ "$tables" -gt 23000 ] || fail "$w: the tables: want them at the limit, over 23000 bytes, got $tables"
    night=()
    [ "$w" = go-lib.yml ] || night=(NIGHTLY=true MOVED=true FUZZTIME=5m)
    run go-lib/plan.sh "${in[@]}" 'OS=["macos-latest","macos-15"]' FULL=true 'RACE_PARTS=["engine"]' \
      "SPLIT_PLAN=$(jq -r .split "$work/split.json" | tr -d '\r')" ${night[@]+"${night[@]}"}
    want_exit 0
    outputs_json >"$work/plan.json"
    n=$(needs_bytes "$w") || n=''
    [ "${n:-0}" -gt "$tables" ] || fail "$w: NEEDS: want the tables in it, got '$n' bytes"
    [ "${n:-0}" -lt 98304 ] || fail "$w: the changes part of NEEDS: want under 98304 bytes, got $n"
  done
}
break_file=go-lib/split.sh
break_from='plan_cap=24576'
break_to='plan_cap=65536'
