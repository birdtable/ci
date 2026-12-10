# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# A caller keeps every trigger its file ran on: a push to more branches than main, a schedule, a
# dispatch with its inputs, and a pull_request type beyond the preset's own.
check() {
  put repo/go.mod 'module example.com/triggers'
  put repo/.github/workflows/test.yml 'name: test' 'on:' '  push:' "    branches: [main, 'red/**']" \
    '  pull_request:' '    types: [opened, edited]' '  schedule:' "    - cron: '41 4 * * 1'" \
    '  workflow_dispatch:' '    inputs:' '      level:' '        type: string' '        default: full' \
    'jobs:' '  unit:' '    runs-on: ubuntu-latest' '    steps:' '      - run: go test ./...'
  status=0
  (cd "$work" && env -i PATH="$PATH" HOME="${HOME:-/tmp}" ${YQ:+YQ="$YQ"} \
    node "$CI/tools/callers/generate.mjs" repo --pending go-lib:extra-checks --notes notes.md) >"$work/log" 2>&1 || status=$?
  [ "$status" = 0 ] || { fail "exit status: want 0, got $status: $(tr '\n' '|' <"$work/log")"; return; }
  local t=$work/repo/.github/workflows/test.yml want
  grep -q 'uses: birdtable/ci/.github/workflows/go-lib.yml@' "$t" || { fail "test.yml: want a go-lib call"; return; }
  for want in "    branches: [main, 'red/**']" '    types: [opened, synchronize, reopened, ready_for_review, labeled, edited]' \
    '  schedule:' "    - cron: '41 4 * * 1'" '  workflow_dispatch:' '      level:' '        default: full'; do
    grep -qxF -- "$want" "$t" || fail "test.yml: want the line '$want', got on: $(awk '/^on:/{p=1} /^(concurrency|jobs):/{p=0} p' "$t" | tr '\n' '|')"
  done
}
# The schedule is not carried, so the weekly run stops.
break_file=tools/callers/generate.mjs
break_from="    if ('schedule' in t) out.text += emit(2, 'schedule', t.schedule);"
break_to='    // schedule dropped'
