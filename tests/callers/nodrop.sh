# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# A move drops nothing. Where the preset or input a file needs is not on main, the file is left exactly
# as it was and the notes name what it waits for: a nightly job go-nightly has no extra-checks input to
# run, a release job in the pull-request file, a flake hunt, and release.yml while go-release has no
# publish job. No task is written for a file that stays.
check() {
  put repo/go.mod 'module example.com/nodrop'
  put repo/.github/workflows/test.yml 'name: test' 'on:' '  pull_request:' 'jobs:' '  unit:' \
    '    runs-on: ubuntu-latest' '    steps:' '      - run: go test ./...' '  release:' \
    '    runs-on: ubuntu-latest' '    steps:' '      - run: goreleaser release --clean' '  hunt:' \
    '    runs-on: ubuntu-latest' '    steps:' '      - run: go test -count=100 ./...'
  put repo/.github/workflows/nightly.yml 'name: nightly' 'on:' '  schedule:' "    - cron: '17 2 * * *'" \
    'jobs:' '  explorer:' '    runs-on: ubuntu-latest' '    timeout-minutes: 90' '    steps:' \
    '      - run: go run ./cmd/explorer'
  put repo/.github/workflows/release.yml 'name: release' 'on:' '  push:' "    tags: ['v*']" 'jobs:' \
    '  build:' '    runs-on: ubuntu-latest' '    steps:' '      - run: make dist'
  cp -R "$work/repo" "$work/before"
  status=0
  (cd "$work" && env -i PATH="$PATH" HOME="${HOME:-/tmp}" ${YQ:+YQ="$YQ"} \
    node "$CI/tools/callers/generate.mjs" repo --pending go-lib:extra-checks --notes notes.md) >"$work/log" 2>&1 || status=$?
  [ "$status" = 0 ] || { fail "exit status: want 0, got $status: $(tr '\n' '|' <"$work/log")"; return; }
  local f
  for f in test.yml nightly.yml release.yml; do
    cmp -s "$work/before/.github/workflows/$f" "$work/repo/.github/workflows/$f" ||
      fail "$f: want it as it was, got $(grep 'uses:' "$work/repo/.github/workflows/$f" | head -1)"
  done
  [ ! -e "$work/repo/Taskfile.yml" ] || fail "want no Taskfile for files that stay, got $(grep -c 'desc:' "$work/repo/Taskfile.yml") tasks"
  local want
  for want in 'job `release` cuts a release or publishes' 'job `hunt` is a flake hunt' \
    'job `explorer` would move to tasks that nothing runs' 'go-release has no publish job yet' \
    "- go-release's publish" '- extra-checks on go-nightly' '- go-flake-hunt'; do
    grep -qF -- "$want" "$work/notes.md" || fail "the notes do not say: $want"
  done
}
# A file a caller would drop work from is written all the same.
break_file=tools/callers/generate.mjs
break_from='    if (acc.blocks.length) {'
break_to='    if (false) {'
