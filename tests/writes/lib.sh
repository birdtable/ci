#!/usr/bin/env bash
# The writes suite: bash tests/run.sh writes from the repository's root. It runs tests/writes/check.sh,
# the pull_request write rule, on this repository's own tree, where it must be green, and on small
# repositories it builds: each grant of a write in a workflow a pull request starts must be red with its
# message, and each workflow that may grant one must be green.
#
# yq is named by YQ, or found on PATH; standard-test's shellcheck job names its pinned copy. A yq that is
# not there is a failure, never a case left out. Needs bash besides.
set -euo pipefail
cd "$(dirname "$0")/../.."
here=$PWD
check="$here/tests/writes/check.sh"

fails=0
pass() { echo "ok   $1"; }
fail() { echo "FAIL $1: $2"; fails=$((fails + 1)); }

yq=${YQ:-$(command -v yq || true)}
if [ -z "$yq" ] || [ ! -x "$yq" ]; then
  echo "FAIL writes/tools: no yq: name it by YQ, or put it on PATH"
  echo "1 failed"
  exit 1
fi
export YQ=$yq

scratch=$(mktemp -d)
trap 'rm -rf "${scratch:?}"' EXIT
n=0

# repo $1...: a repository folder of its own whose one workflow, w.yml, holds the lines given; its path in $r.
repo() {
  n=$((n + 1))
  r="$scratch/r$n"
  mkdir -p "$r/.github/workflows"
  printf '%s\n' "$@" >"$r/.github/workflows/w.yml"
}

# green $1 (the case) $2 (a root): check.sh exits 0.
green() {
  local out status=0
  out=$(bash "$check" "$2" 2>&1) || status=$?
  if [ "$status" -eq 0 ]; then pass "$1"; else fail "$1" "exit $status, want 0: $out"; fi
}

# red $1 (the case) $2 (a root) $3 (text the output must hold): check.sh exits 1 and says it.
red() {
  local out status=0
  out=$(bash "$check" "$2" 2>&1) || status=$?
  if [ "$status" -ne 1 ]; then
    fail "$1" "exit $status, want 1: $out"
  elif ! grep -qF -- "$3" <<<"$out"; then
    fail "$1" "the output does not say '$3': $out"
  else
    pass "$1"
  fi
}

jobs=(jobs: '  a:' '    runs-on: ubuntu-latest' '    steps:' '      - run: "true"')

# This repository as it is: every workflow is read, and none a pull request starts writes. canary.yml,
# public-text-pr.yml and standard-test.yml are started by a pull request, so the rule must count at
# least 3: a matcher that finds no trigger reads nothing and would pass anything.
floor=3
status=0
out=$(bash "$check" "$here" 2>&1) || status=$?
started=$(sed -n 's/^writes: [0-9]* workflows read, \([0-9]*\) started by a pull request, none grants a write$/\1/p' <<<"$out")
if [ "$status" -ne 0 ]; then
  fail tree "exit $status, want 0: $out"
elif [ -z "$started" ] || [ "$started" -lt "$floor" ]; then
  fail tree "${started:-no} workflows started by a pull request, want at least $floor: $out"
else
  pass tree
fi

# canary-release.yml, the one workflow here that grants a write, with a pull_request trigger added: red.
n=$((n + 1))
r="$scratch/r$n"
mkdir -p "$r/.github/workflows"
perl -pe 's/^  push:$/  pull_request:\n  push:/' .github/workflows/canary-release.yml >"$r/.github/workflows/canary-release.yml"
if grep -qx '  pull_request:' "$r/.github/workflows/canary-release.yml"; then
  red canary-release-on-pull-request "$r" '.github/workflows/canary-release.yml: a pull request starts it, and it grants contents: write'
else
  fail canary-release-on-pull-request "canary-release.yml has no '  push:' line to add pull_request before"
fi

# Each form of on: that names a pull request, each place a grant can be, each way of writing it.
repo 'on: pull_request' 'permissions:' '  contents: write' "${jobs[@]}"
red on-string-top-level "$r" 'w.yml: a pull request starts it, and it grants contents: write'

repo 'on: [push, pull_request]' 'permissions: {}' "${jobs[@]}" '    permissions:' '      pull-requests: write'
red on-list-job-level "$r" 'grants pull-requests: write'

repo 'on:' '  pull_request_target:' '    types: [opened]' 'permissions: write-all' "${jobs[@]}"
red pull-request-target-write-all "$r" 'grants write-all'

repo 'on:' '  pull_request:' '    branches: [main]' 'permissions:' '  contents: read' '  id-token: write' "${jobs[@]}"
red on-map-one-scope-of-two "$r" 'grants id-token: write'

# Each other trigger that runs the pull request's own copy of the file.
for t in pull_request_review pull_request_review_comment merge_group; do
  repo "on: [$t]" 'permissions:' '  contents: write' "${jobs[@]}"
  red "on-$t" "$r" 'w.yml: a pull request starts it, and it grants contents: write'
done

# An anchor and an alias hide neither a trigger nor a grant: each file is read exploded.
repo 'name: &t pull_request' 'on: *t' 'permissions:' '  contents: write' "${jobs[@]}"
red trigger-behind-alias "$r" 'w.yml: a pull request starts it, and it grants contents: write'

repo 'on: pull_request' "${jobs[@]}" '    env: &w' '      contents: write' '    permissions: *w'
red grant-behind-alias "$r" 'grants contents: write'

repo 'on: pull_request' "${jobs[@]}" '    env: &w' '      contents: read' '    permissions: *w'
green read-behind-alias "$r"

repo 'on: pull_request' 'jobs:' '  call:' '    uses: ./.github/workflows/other.yml' '    permissions:' '      contents: write'
red calling-job-grants "$r" 'grants contents: write'

# What may stand: reads on a pull request, and writes where no pull request starts the file.
repo 'on: pull_request' 'permissions:' '  contents: read' '  pull-requests: read' "${jobs[@]}"
green pull-request-reads "$r"

repo 'on: pull_request' 'permissions: read-all' "${jobs[@]}"
green pull-request-read-all "$r"

repo 'on: [push, workflow_dispatch]' 'permissions:' '  contents: write' "${jobs[@]}"
green push-and-dispatch-write "$r"

repo 'on:' '  workflow_call:' '    inputs: {}' 'permissions:' '  contents: read' "${jobs[@]}" '    permissions:' '      contents: write'
green workflow-call-write "$r"

# A folder with no workflow is red: a rule that read nothing passes nothing.
n=$((n + 1))
r="$scratch/r$n"
mkdir -p "$r/.github/workflows"
red no-workflow "$r" 'holds no workflow'

if [ "$fails" -gt 0 ]; then
  echo "$fails failed"
  exit 1
fi
