#!/usr/bin/env bash
# parts=N on a real go: tests/go-lib's parts cases stub go, so this holds what they assume of it, what
# go test -json -list prints and how -run picks. A small module, three parts of test.sh, then parts.sh:
# every test, one two packages share included, ran exactly once; and a record with its tests taken out
# is red. Then the same module as split packs it: one job runs two packages whole and a share of the third, and
# another job runs the rest of the third. ./a holds a test named as one of the other share, so it runs in a call
# with no -run. Green the same way, also with the third's tests dealt by a list, and red when one test of a whole
# package is taken out of what ran. Then one job with room for all of it makes one go test call, which names an
# example and a fuzz seed too.
# standard-test's go-lib-scripts job runs it.
set -euo pipefail
root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

mkdir -p "$tmp/m/a" "$tmp/m/b" "$tmp/m/none" "$tmp/records"
cd "$tmp/m"
printf 'module example.com/m\n\ngo 1.22\n' >go.mod
cat >a/a_test.go <<'EOF'
package a

import (
	"fmt"
	"testing"
)

func TestOne(t *testing.T)    {}
func TestTwo(t *testing.T)    { t.Run("sub", func(t *testing.T) {}) }
func TestShared(t *testing.T) {}
func FuzzA(f *testing.F) {
	f.Add(1)
	f.Fuzz(func(t *testing.T, n int) {})
}

// go test vets an example's name: after the underscore, it names no identifier.
func Example_print() {
	fmt.Println("a")
	// Output: a
}
EOF
cat >b/b_test.go <<'EOF'
package b

import "testing"

func TestShared(t *testing.T) {}
func TestThree(t *testing.T)  {}
EOF
echo 'package none' >none/none.go

for i in 1 2 3; do
  JOB="unit all $i/3" PART=$i PARTS=3 PART_KIND=unit PART_RUNNER=ubuntu-latest CI_DOMAIN=all POLL=1 \
    CI_TEST_JSON=$tmp/events$i.json CI_PARTS_JSON=$tmp/records/$i.json GITHUB_OUTPUT=$tmp/output$i \
    bash "$root/go-lib/test.sh"
done

jobs='[{"runner":"ubuntu-latest","domain":"all","parts":3}]'
RECORDS=$tmp/records UNIT_JOBS=$jobs bash "$root/go-lib/parts.sh" | tee "$tmp/verdict"
grep -qF '3 parts, 7 tests listed, 7 runs' "$tmp/verdict"

# The red: the first record that ran a test, with its tests taken out.
for i in 1 2 3; do
  [ "$(jq '.ran | length' "$tmp/records/$i.json")" -gt 0 ] || continue
  jq -c '.ran = []' "$tmp/records/$i.json" >"$tmp/cut" && mv "$tmp/cut" "$tmp/records/$i.json"
  break
done
if RECORDS=$tmp/records UNIT_JOBS=$jobs bash "$root/go-lib/parts.sh"; then
  echo "parts-real: parts.sh stayed green with a part's tests taken out"
  exit 1
fi

# The packed plan: ./a (the example and the fuzz seed) and ./none (no test) whole in job 1, ./b shared, one of
# its two tests in each job: TestThree in job 1, TestShared, a name ./a has too, in job 2.
mkdir "$tmp/packed"
jobs='[{"runner":"ubuntu-latest","domain":"size","part":1,"parts":2,"packed":true,"pkgs":"./a ./b ./none","shares":[{"pkg":"./b","k":1,"of":2}]},
{"runner":"ubuntu-latest","domain":"size","part":2,"parts":2,"packed":true,"pkgs":"./b","shares":[{"pkg":"./b","k":2,"of":2}]}]'
for i in 1 2; do
  JOB="unit size $i/2" PART=$i PARTS=2 PACKED=true PART_KIND=unit PART_RUNNER=ubuntu-latest CI_DOMAIN=size POLL=1 \
    CI_PKGS=$(jq -r --argjson i "$i" '.[$i - 1].pkgs' <<<"$jobs") SHARES=$(jq -c --argjson i "$i" '.[$i - 1].shares' <<<"$jobs") \
    CI_TEST_JSON=$tmp/packed-events$i.json CI_PARTS_JSON=$tmp/packed/$i.json GITHUB_OUTPUT=$tmp/packed-output$i \
    bash "$root/go-lib/test.sh" | tee "$tmp/packed-log$i"
done
whole=$(grep -F ' -count=1 ' "$tmp/packed-log1" | grep -vF ' -run ' || true)
case $whole in
*' example.com/m/a') ;;
*)
  echo "parts-real: want job 1's ./a alone in a go test with no -run, got '$whole'"
  exit 1
  ;;
esac

reached='{"ubuntu-latest":["./a","./b","./none"]}'
RECORDS=$tmp/packed UNIT_JOBS=$jobs REACHED=$reached bash "$root/go-lib/parts.sh" | tee "$tmp/verdict"
grep -qF '2 jobs over 3 reached packages, 7 tests listed, 7 runs' "$tmp/verdict"

# The same plan with ./b's tests dealt the other way round than the hash has them, and a name that is gone: each job
# runs the test it was dealt, and every test still runs once.
mkdir "$tmp/dealt"
dealt=$(jq -c 'map(.shares |= map(.deal = [["TestShared", "TestGone"], ["TestThree"]]))' <<<"$jobs")
for i in 1 2; do
  JOB="unit size $i/2" PART=$i PARTS=2 PACKED=true PART_KIND=unit PART_RUNNER=ubuntu-latest CI_DOMAIN=size POLL=1 \
    CI_PKGS=$(jq -r --argjson i "$i" '.[$i - 1].pkgs' <<<"$dealt") SHARES=$(jq -c --argjson i "$i" '.[$i - 1].shares' <<<"$dealt") \
    CI_TEST_JSON=$tmp/dealt-events$i.json CI_PARTS_JSON=$tmp/dealt/$i.json GITHUB_OUTPUT=$tmp/dealt-output$i \
    bash "$root/go-lib/test.sh"
done
for i in 1 2; do
  ran=$(jq -r '[.ran[] | select(.[0] == "example.com/m/b") | .[1]] | join(" ")' "$tmp/dealt/$i.json")
  want=$([ "$i" = 1 ] && echo TestShared || echo TestThree)
  if [ "$ran" != "$want" ]; then
    echo "parts-real: want job $i to run the test of ./b it was dealt, $want, got '$ran'"
    exit 1
  fi
done
if ! jq -e '.tests["./b"] | has("TestShared")' "$tmp/dealt/1.json" >/dev/null; then
  echo "parts-real: job 1's record holds no seconds of the test of ./b it ran"
  exit 1
fi
RECORDS=$tmp/dealt UNIT_JOBS=$dealt REACHED=$reached bash "$root/go-lib/parts.sh" | tee "$tmp/verdict"
grep -qF '2 jobs over 3 reached packages, 7 tests listed, 7 runs' "$tmp/verdict"

# The red: one test of a whole package, taken out of what job 1 ran. ./b ran a test of the same name.
jq -c '.ran -= [["example.com/m/a", "TestShared"]]' "$tmp/packed/1.json" >"$tmp/cut" && mv "$tmp/cut" "$tmp/packed/1.json"
if RECORDS=$tmp/packed UNIT_JOBS=$jobs REACHED=$reached bash "$root/go-lib/parts.sh" >"$tmp/verdict"; then
  cat "$tmp/verdict"
  echo "parts-real: parts.sh stayed green with a whole package's test taken out"
  exit 1
fi
cat "$tmp/verdict"
grep -qF 'ran in no job (1): example.com/m/a TestShared' "$tmp/verdict"

# One call: ./b is this job's own as share 1 of 1, so no name is another share's and all of it goes in one go test.
mkdir "$tmp/one"
jobs='[{"runner":"ubuntu-latest","domain":"size","part":1,"parts":1,"packed":true,"pkgs":"./a ./b ./none","shares":[{"pkg":"./b","k":1,"of":1}]}]'
JOB="unit size" PART=1 PARTS=1 PACKED=true PART_KIND=unit PART_RUNNER=ubuntu-latest CI_DOMAIN=size POLL=1 \
  CI_PKGS='./a ./b ./none' SHARES='[{"pkg":"./b","k":1,"of":1}]' \
  CI_TEST_JSON=$tmp/one-events.json CI_PARTS_JSON=$tmp/one/1.json GITHUB_OUTPUT=$tmp/one-output \
  bash "$root/go-lib/test.sh" | tee "$tmp/one-log"
calls=$(grep -cF ' -count=1 ' "$tmp/one-log" || true)
if [ "$calls" != 1 ]; then
  echo "parts-real: want one go test call for a job whose tests fit in one, got $calls"
  exit 1
fi
RECORDS=$tmp/one UNIT_JOBS=$jobs REACHED=$reached bash "$root/go-lib/parts.sh" | tee "$tmp/verdict"
grep -qF '1 jobs over 3 reached packages, 7 tests listed, 7 runs' "$tmp/verdict"
echo "parts-real: green"
