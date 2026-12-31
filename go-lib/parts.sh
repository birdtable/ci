#!/usr/bin/env bash
# parts: the job that checks a domain split by parts=N. Each part left a record of the tests it listed
# and ran (part.sh); between them the parts of one job must have run every listed test once. Its page:
# docs/go-lib.md, "parts: a domain in N jobs". os-report is report-only, and is not checked.
#
# In (environment): UNIT_JOBS, LEG_JOBS and RACE_JOBS, the plan's unit, legs and race matrices; RECORDS,
# the folder of the parts' records; REACHED, split's reached packages a runner, for its packed jobs; TIMES_OUT,
# a file for each runner's test time a package; TESTS_OUT, a file for each runner's test time a test. A file
# of TIMES_OUT or TESTS_OUT that exists is main's last entry: a runner not taken keeps its times in it.
# Out: one line a job in the log and the job summary, with its parts' passed, failed and skipped counts
# summed; exit 1, with an ::error line each, on a part with no record, parts that listed different
# tests, or a test run no times or more than once. With TIMES_OUT, the output times, and with TESTS_OUT, the
# output tests: true when a time of this run's went into the file.
set -euo pipefail
# shellcheck source=go-lib/lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

records() {
  local f
  for f in "${RECORDS:?}"/*.json; do
    [ ! -f "$f" ] || cat "$f"
  done
}

lines=$(records | jq -r -s --argjson unit "${UNIT_JOBS:-[]}" --argjson legs "${LEG_JOBS:-[]}" \
  --argjson race "${RACE_JOBS:-[]}" '
  def shown: tostring | gsub("[^ -~]"; "?");
  def names: (.[:10] | map("\(.[0] | shown) \(.[1] | shown)") | join(", "))
    + (if length > 10 then ", and \(length - 10) more" else "" end);
  # often: each test that stands twice, with the times it ran over its jobs, as their records say.
  def often($r): map(. as $t | [$r[] | first(.again[]? | select(.[:2] == $t) | .[2])
      // (([.ran[] | select(. == $t)] | length) * (.rounds // 1))] | add
    | [$t[0], "\($t[1]) ran \(.) times for -count=\($r[0].rounds // 1)"]);
  . as $records
  | [($unit[] | . + {kind: "unit"}), ($legs[] | . + {kind: "os-leg"}), ($race[] | . + {kind: "race"})]
  | map(select(.parts != null and .packed != true)) | group_by([.kind, .runner, .domain])[]
  | .[0] as $job
  | "\($job.kind) \($job.runner) \($job.domain)" as $name
  | [$records[] | select(.kind == $job.kind and .runner == $job.runner and .domain == $job.domain)] as $r
  | [range(1; $job.parts + 1) | . as $i | select(all($r[]; .part != $i))] as $missing
  | if $missing != [] then
      "red\tparts: \($name): no record of part \($missing | map(tostring) | join(", ")) of \($job.parts): that part did not finish its tests"
    elif ($r | map(.listed | sort) | unique | length) != 1 then
      "red\tparts: \($name): its parts listed different tests, so no split of them holds"
    else
      ($r[0].listed | sort) as $listed
      | ([$r[].ran[]] | sort) as $ran
      | ($listed - $ran) as $never
      | [$ran | group_by(.)[] | select(length > 1) | .[0]] as $twice
      | (($ran | unique) - $listed) as $unlisted
      | (if $never != [] then "red\tparts: \($name): ran in no part (\($never | length)): \($never | names)" else empty end),
        (if $twice != [] then "red\tparts: \($name): ran more than once (\($twice | length)): \($twice | often($r) | names)" else empty end),
        (if $unlisted != [] then "red\tparts: \($name): ran and was not listed (\($unlisted | length)): \($unlisted | names)" else empty end),
        "ok\tparts: \($name): \($job.parts) parts, \($listed | length) tests listed, \($ran | length) runs: \([$r[].passed] | add) passed, \([$r[].failed] | add) failed, \([$r[].skipped] | add) skipped"
    end' | tr -d '\r')

# A system's packed jobs (split's time, size, packages and folders) are checked as one: every reached
# package in a job, whole once or in shares that cover it once, each job's record of its own packages, and
# every test listed ran once.
# shellcheck disable=SC2016 # jq's own variables
reached=${REACHED:-}
[ -n "$reached" ] || reached='{}'
packed=$(records | jq -r -s --argjson unit "${UNIT_JOBS:-[]}" --argjson legs "${LEG_JOBS:-[]}" \
  --argjson reached "$reached" '
  def shown: tostring | gsub("[^ -~]"; "?");
  def names: (.[:10] | map("\(.[0] | shown) \(.[1] | shown)") | join(", "))
    + (if length > 10 then ", and \(length - 10) more" else "" end);
  def dirs: map(shown) | .[:10] | join(", ");
  def often($r): map(. as $t | [$r[] | first(.again[]? | select(.[:2] == $t) | .[2])
      // (([.ran[] | select(. == $t)] | length) * (.rounds // 1))] | add
    | [$t[0], "\($t[1]) ran \(.) times for -count=\($r[0].rounds // 1)"]);
  def words: if type == "string" then [splits(" +") | select(. != "")] else . // [] end;
  . as $records
  | [($unit[] | . + {kind: "unit"}), ($legs[] | . + {kind: "os-leg"})]
  | map(select(.packed == true)) | group_by([.kind, .runner])[]
  | .[0] as $job
  | "\($job.kind) \($job.runner)" as $name
  | map(. + {pkgs: (.pkgs | words | sort), shares: (.shares // [])}) as $e
  | [$records[] | select(.kind == $job.kind and .runner == $job.runner and .packed == true)] as $r
  | [$e[] | . as $x | select(all($r[]; .domain != $x.domain or .part != $x.part)) | "\(.domain) \(.part)/\(.parts)"] as $missing
  | ($reached[$job.runner] // [] | sort) as $reach
  | ([$e[].shares[]] | group_by(.pkg) | map({key: .[0].pkg, value: .}) | from_entries) as $shared
  | [$e[] | . as $x | .pkgs[] | select($shared[.] == null)] as $whole
  | ([$e[].pkgs[]] | unique) as $planned
  | [$reach[] | select(. as $d | ($planned | index([$d])) == null)] as $unplanned
  | ($planned - $reach) as $unreached
  | [$whole | group_by(.)[] | select(length > 1) | .[0]] as $doubled
  | [$shared | to_entries[] | select((.value | map(.of) | unique | length) != 1
      or (.value | map(.k) | sort) != [range(1; .value[0].of + 1)]) | .key] as $badshares
  | [$e[] | . as $x | select(any($r[]; .domain == $x.domain and .part == $x.part and (.pkgs | sort) != $x.pkgs))
      | "\(.domain) \(.part)/\(.parts)"] as $otherpkgs
  | [$r[].listed[]] as $all
  | [$all | group_by(.[0])[] | .[0][0] as $p
      | select(([$r[] | [.listed[] | select(.[0] == $p)] | sort | select(. != [])] | unique | length) > 1) | $p] as $differ
  | ($all | unique) as $listed
  | ([$r[].ran[]] | sort) as $ran
  | ($listed - $ran) as $never
  | [$ran | group_by(.)[] | select(length > 1) | .[0]] as $twice
  | (($ran | unique) - $listed) as $unlisted
  | if $missing != [] then
      "red\tparts: \($name): no record of \($missing | join(", ")): that job did not finish its tests"
    else
      (if $unplanned != [] then "red\tparts: \($name): reached and in no job (\($unplanned | length)): \($unplanned | dirs)" else empty end),
      (if $unreached != [] then "red\tparts: \($name): in a job and not reached (\($unreached | length)): \($unreached | dirs)" else empty end),
      (if $doubled != [] then "red\tparts: \($name): whole in more than one job (\($doubled | length)): \($doubled | dirs)" else empty end),
      (if $badshares != [] then "red\tparts: \($name): shares that do not cover their package once (\($badshares | length)): \($badshares | dirs)" else empty end),
      (if $otherpkgs != [] then "red\tparts: \($name): a job listed packages other than its own: \($otherpkgs | join(", "))" else empty end),
      (if $differ != [] then "red\tparts: \($name): jobs listed the tests of a package differently (\($differ | length)): \($differ | dirs)" else empty end),
      (if $never != [] then "red\tparts: \($name): ran in no job (\($never | length)): \($never | names)" else empty end),
      (if $twice != [] then "red\tparts: \($name): ran more than once (\($twice | length)): \($twice | often($r) | names)" else empty end),
      (if $unlisted != [] then "red\tparts: \($name): ran and was not listed (\($unlisted | length)): \($unlisted | names)" else empty end),
      "ok\tparts: \($name): \($e | length) jobs over \($reach | length) reached packages, \($listed | length) tests listed, \($ran | length) runs: \([$r[].passed] | add) passed, \([$r[].failed] | add) failed, \([$r[].skipped] | add) skipped"
    end
  ' | tr -d '\r')
[ -z "$packed" ] || lines="${lines:+$lines
}$packed"

# A runner's times are taken only when every unit and os-leg job of it that left a record passed
# (job-state.sh writes each job's state); a record with no state did not. taken is those records, and
# $runners their runners.
# shellcheck disable=SC2016 # jq's own variables
taken='map(select(.kind == "unit" or .kind == "os-leg")) | group_by(.runner) | map(select(all(.[]; .state == "success")))'

# keep writes the file $1: the entry the run restored there, with each runner of $2 put in place of its old
# times. An entry that is not one JSON object is left out. $3 is the output that says a runner was put in,
# which the save reads, since hashFiles sees no file outside the workspace. Both entries reach jq on stdin: one
# argument holds 128 KiB on Linux, and an entry is up to 1 MiB.
keep() {
  local old
  old=$([ ! -f "$1" ] || jq -c -s 'if length == 1 and (.[0] | type) == "object" then .[0] else {} end' "$1" 2>/dev/null) || old=
  [ -n "$old" ] || old='{}'
  printf '%s\n%s\n' "$old" "$2" | jq -c -s '.[0] + .[1]' >"$1"
  if jq -e 'any(.[]; length > 0)' >/dev/null <<<"$2"; then out "$3" true; else out "$3" false; fi
}

# TIMES_OUT: each runner's test time a package, summed over its jobs, for split's time basis on a later run.
if [ -n "${TIMES_OUT:-}" ]; then
  new=$(records | jq -s -c "$taken"' | map({key: .[0].runner, value: ([.[] | .times // {} | to_entries[]] | group_by(.key)
      | map({key: .[0].key, value: (map(.value) | add)}) | from_entries)}) | map(select(.value != {})) | from_entries')
  keep "$TIMES_OUT" "$new" times
  left=$(records | jq -r -s 'map(select(.kind == "unit" or .kind == "os-leg")) | group_by(.runner)
    | map(select(any(.[]; .state != "success")) | .[0].runner | tostring | gsub("[^ -~]"; "?")) | join(", ")' | tr -d '\r')
  if [ -n "$left" ]; then
    echo "parts: test times not taken, a job of the runner did not pass: $left"
    summary "parts: test times not taken, a job of the runner did not pass: $left"
  fi
fi

# TESTS_OUT: runner -> ./folder -> {tests, rest}, for the shares of a package that split's time basis cuts: tests
# holds the seconds of each top-level test of 1 s and more, rest the sum of the shorter ones. A test that more
# than one job ran, of a package in two domains, has the mean of them.
if [ -n "${TESTS_OUT:-}" ]; then
  new=$(records | jq -s -c '
    def cents: . * 100 | round / 100;
    '"$taken"'
    | map({key: .[0].runner, value: ([.[] | .tests // {} | to_entries[]] | group_by(.key)
      | map({key: .[0].key, value: ([.[].value | to_entries[]] | group_by(.key)
        | map({key: .[0].key, value: (map(.value) | add / length)})
        | {tests: (map(select(.value >= 1) | .value |= cents) | from_entries),
           rest: (map(select(.value < 1) | .value) | add // 0 | cents)})}) | from_entries)}) | map(select(.value != {})) | from_entries')
  keep "$TESTS_OUT" "$new" tests
fi

[ -n "$lines" ] || red "parts: the plan names this job, and no test job of it is in parts"
while IFS=$'\t' read -r kind line; do
  if [ "$kind" = red ]; then
    bad "$line"
  else
    echo "$line"
    summary "$line"
  fi
done <<<"$lines"
exit "$failed"
