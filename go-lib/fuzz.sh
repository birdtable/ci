#!/usr/bin/env bash
# fuzz: go-nightly.yml's fuzz job. Every fuzz target of each module, one at a time, for FUZZTIME each,
# on Linux. Its page: docs/go-nightly.md, "Jobs" and "Failure messages".
#
# A target is a func Fuzz<Name>(f *testing.F) in a _test.go file of a package go list names. Each runs
# alone (go test -run '^$' -fuzz '^<Name>$'), since go test fuzzes one target at a time. A target that
# fails is red, and go test has written its input under the package's testdata/fuzz/<Name>, which the
# job uploads. The job stops starting targets when one more would end past its deadline (two minutes
# short of MINUTES from JOB_START); each one not reached is named in the summary, and is not red.
#
# In (environment): MODULES (JSON list), FUZZTIME (a Go duration), MINUTES (the job's
# timeout-minutes), JOB_START (the epoch second the job started). Run from the caller's checkout.
# Out: one line per target, a red line per failing target, each starting "fuzz:", and exit 1 on any.
set -uo pipefail
# shellcheck source=go-lib/lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

fuzztime=${FUZZTIME:-1m}
secs=$(dur_secs "$fuzztime") || red "fuzz: fuzztime $fuzztime is not a Go duration of h, m and s"
deadline=$((${JOB_START:-$(date +%s)} + ${MINUTES:-60} * 60 - 120))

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
      (cd "$m" && go test -run '^$' -fuzz "^$name\$" -fuzztime "$fuzztime" "$pkg") ||
        bad "fuzz: $pkg $name failed: the input is above, and go test wrote it to $pkg's testdata/fuzz/$name"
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
