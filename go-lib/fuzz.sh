#!/usr/bin/env bash
# fuzz: go-nightly.yml's fuzz job. Every fuzz target of each module, one at a time, for FUZZTIME each,
# on Linux. Its page: docs/go-nightly.md, "Jobs", "What the fuzz job shows" and "Failure messages".
#
# A target is a func Fuzz<Name>(f *testing.F) in a _test.go file of a package go list names. Each runs
# alone (go test -run '^$' -fuzz '^<Name>$'), since go test fuzzes one target at a time. A target that
# fails is red. The job stops starting targets when one more would end past its deadline (two minutes
# short of MINUTES from JOB_START); each one not reached is named in the summary, and is not red.
#
# What the job shows goes by VISIBILITY, the visibility of the repository the run is in. private or
# internal: go test's whole output, as it comes, and the job uploads testdata/fuzz on a red. Anything
# else, empty too: once a target ends, the lines of go test's output that are, whole, of a form below;
# and on a red, whether go test saved an input. Of each such red the script notes, for the job's next step
# (fuzz-seal.sh), the package, the target and the files go test added, in RUNNER_TEMP/fuzz-notes.jsonl, and
# gives the step's output failed-targets, how many there are. Neither is shown.
#
# In (environment): MODULES (JSON list), FUZZTIME (a Go duration), MINUTES (the job's
# timeout-minutes), JOB_START (the epoch second the job started), VISIBILITY, and RUNNER_TEMP, which
# holds go test's output while its target runs, and the notes. Run from the caller's checkout.
# Out: one line per target, a red line per failing target, each starting "fuzz:", and exit 1 on any.
set -uo pipefail
# shellcheck source=go-lib/lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

fuzztime=${FUZZTIME:-1m}
secs=$(dur_secs "$fuzztime") || red "fuzz: fuzztime $fuzztime is not a Go duration of h, m and s"
deadline=$((${JOB_START:-$(date +%s)} + ${MINUTES:-60} * 60 - 120))

# forms prints, as one extended regular expression, the lines shown for package $1, as go 1.27.5 prints
# them: internal/fuzz's elapsed lines, cmd/go's result line, and testing's FAIL, PASS and warnings.
forms() {
  local tab=$'\t' pkg elapsed count took
  # shellcheck disable=SC2001 # a set of characters, each kept behind a backslash
  pkg=$(sed 's/[][\.*^$+?(){}|]/\\&/g' <<<"$1")
  elapsed='fuzz: elapsed: ([0-9]+h)?([0-9]+m)?[0-9]+s'
  count='(gathering baseline coverage|testing seed corpus): [0-9]+/[0-9]+ completed(, now fuzzing with [0-9]+ workers)?'
  took='[0-9]+\.[0-9][0-9][0-9]s'
  printf '^(%s|%s|%s|%s|%s)$' \
    "$elapsed, ($count|minimizing|execs: [0-9]+ \\([0-9]+/sec\\)(, new interesting: [0-9]+ \\(total: [0-9]+\\))?)" \
    "ok  $tab$pkg$tab$took( \\[no (tests to run|fuzz tests to fuzz)\\])?" \
    "FAIL$tab$pkg($tab$took| \\[(build|setup) failed\\])" \
    'FAIL|PASS' \
    'testing: warning: no (tests to run|fuzz tests to fuzz)'
}

# inputs lists the files of folder $1, sorted, or nothing when there is no such folder.
inputs() {
  [ ! -d "$1" ] || find "$1" -type f | LC_ALL=C sort
}

# note adds one line of JSON to the notes: package $1, target $2 and the files $3, one a line, that go test
# added. It counts every call, so a note that was not written is missed by the step that reads them.
noted=0
note() {
  noted=$((noted + 1))
  jq -cn --arg package "$1" --arg target "$2" --arg files "$3" \
    '{$package, $target, files: ($files | split("\n") | map(select(. != "")))}' >>"$notes"
  [ -z "${GITHUB_OUTPUT:-}" ] || out failed-targets "$noted"
} 2>/dev/null

# fuzz_whole fuzzes target $3 of package $2 in module $1 and shows go test's output as it comes.
fuzz_whole() {
  (cd "$1" && go test -run '^$' -fuzz "^$3\$" -fuzztime "$fuzztime" "$2") ||
    bad "fuzz: $2 $3 failed: the input is above, and go test wrote it to $2's testdata/fuzz/$3"
}

# fuzz_forms fuzzes target $3 of package $2, in folder $4, in module $1, and shows the lines forms names.
# go test writes to a file, not to a pipe: the status is go test's own, and a process it leaves behind
# holds nothing up. The file is read as bytes, and a NUL as a byte no form has, since a grep may end a
# line at one. A grep that fails shows nothing.
fuzz_forms() {
  local out status=0 before after added shown saved=no
  # An empty pattern matches every line.
  shown=$(forms "$2")
  [ -n "$shown" ] || red "fuzz: no forms"
  out=$(mktemp "$RUNNER_TEMP/fuzz.XXXXXX") || red "fuzz: RUNNER_TEMP takes no file"
  before=$(inputs "$4/testdata/fuzz/$3")
  (cd "$1" && go test -run '^$' -fuzz "^$3\$" -fuzztime "$fuzztime" "$2") >"$out" 2>&1 || status=$?
  after=$(inputs "$4/testdata/fuzz/$3")
  tr '\0' '\1' <"$out" | LC_ALL=C grep -aE -e "$shown"
  rm -f "$out"
  [ "$status" -ne 0 ] || return 0
  added=$(LC_ALL=C comm -13 <(printf '%s\n' "$before") <(printf '%s\n' "$after"))
  [ -z "$added" ] || saved=an
  note "$2" "$3" "$added"
  bad "fuzz: $2 $3 failed: $saved input was saved; go test's other output is not shown"
}

notes=${RUNNER_TEMP:-}/fuzz-notes.jsonl
[ -z "${RUNNER_TEMP:-}" ] || rm -f "$notes" 2>/dev/null
found=0 ran=0 missed=()
while IFS= read -r m; do
  if ! listing=$(cd "$m" && go list -f '{{.ImportPath}}{{"\t"}}{{.Dir}}' ./...); then
    bad "fuzz: module $m: go list failed, as above"
    continue
  fi
  while IFS=$'\t' read -r pkg dir; do
    [ -n "$pkg" ] && [ -d "$dir" ] || continue
    for name in $(find "$dir" -maxdepth 1 -type f -name '*_test.go' -exec \
      sed -n 's/^func \(Fuzz[A-Za-z0-9_]*\)(.*\*testing\.F).*/\1/p' {} + | sort -u); do
      found=$((found + 1))
      if [ $(($(date +%s) + secs + 60)) -gt "$deadline" ]; then
        missed+=("$pkg $name")
        continue
      fi
      echo "fuzz: $pkg $name for $fuzztime"
      ran=$((ran + 1))
      case ${VISIBILITY:-} in
      private | internal) fuzz_whole "$m" "$pkg" "$name" ;;
      *) fuzz_forms "$m" "$pkg" "$name" "$dir" ;;
      esac
    done
  done <<<"$listing"
done < <(json_lines "${MODULES:-[\".\"]}")

if [ "${#missed[@]}" -gt 0 ]; then
  echo "::warning title=go-lib::fuzz: ${#missed[@]} of $found targets not reached before the job's deadline"
  summary "fuzz: not reached before the job's deadline: ${missed[*]}"
fi
echo "fuzz: $ran of $found targets fuzzed for $fuzztime each"
summary "fuzz: $ran of $found targets fuzzed for $fuzztime each"
exit "$failed"
