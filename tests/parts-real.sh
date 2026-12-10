#!/usr/bin/env bash
# parts=N on a real go: tests/go-lib's parts cases stub go, so this holds what they assume of it, what
# go test -json -list prints and how -run picks. A small module, three parts of test.sh, then parts.sh:
# every test, one two packages share included, ran exactly once; and a record with its tests taken out
# is red. standard-test's go-lib-scripts job runs it.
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
echo "parts-real: green"
