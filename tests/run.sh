#!/usr/bin/env bash
# The standard's own script tests: bash tests/run.sh from the repository's root. Needs bash and jq.
#
# verdict: each tests/verdict/<name>.json is run through actions/verdict/run.sh. Its "rules" say
# what run.sh must do: exit 1 and print "says", or exit 0 with "allowed-skips" (and print "says"
# when given). The whole action, alls-green included, runs on every fixture in standard-test.yml's
# verdict-fixtures job, which checks "expect".
#
# test-counts: each tests/test-counts/<name>.jsonl, a go test -json stream, is judged by
# actions/test-counts/run.sh against <name>.want. standard-test.yml's test-counts-fixtures job runs
# the whole action on each.
#
# validate-sha: each tests/validate-sha/<name>.json is run through actions/validate-sha/run.sh
# before, with GitHub's recorded answer given by a gh on PATH; then run.sh after in a scratch
# repository. standard-test.yml's validate-sha job runs the whole action against this repository.
#
# tree-proof: each tests/tree-proof/<name>.json is run through actions/tree-proof/run.sh with
# GitHub's recorded answers given by a gh on PATH. standard-test.yml's tree-proof job runs the whole
# action against this repository, which holds no proof.
set -euo pipefail
cd "$(dirname "$0")/.."

fails=0
pass() { echo "ok   $1"; }
fail() { echo "FAIL $1: $2"; fails=$((fails + 1)); }

for f in tests/verdict/*.json; do
  name=$(basename "$f" .json)
  out=$(mktemp)
  set +e
  NEEDS=$(jq -c '.needs' "$f") \
    MAY_SKIP=$(jq -c '.["may-skip"] // []' "$f") \
    SKIP=$(jq -c 'if has("skip") then .skip else empty end' "$f") \
    HUNT=$(jq -r '.hunt // ""' "$f") \
    GITHUB_OUTPUT=/dev/stdout \
    bash actions/verdict/run.sh >"$out" 2>&1
  status=$?
  set -e
  want_exit=$(jq -r '.rules.exit // 0' "$f")
  says=$(jq -r '.rules.says // ""' "$f")
  if [ "$status" != "$want_exit" ]; then
    fail "$name" "run.sh exit $status, want $want_exit: $(tr '\n' ' ' <"$out")"
  elif [ -n "$says" ] && ! grep -qF -- "$says" "$out"; then
    fail "$name" "no line '$says' in: $(tr '\n' ' ' <"$out")"
  elif [ "$want_exit" = 0 ] &&
    [ "$(grep '^allowed-skips=' "$out")" != "allowed-skips=$(jq -c '.rules["allowed-skips"]' "$f")" ]; then
    fail "$name" "$(grep '^allowed-skips=' "$out" || echo 'no allowed-skips'), want $(jq -c '.rules["allowed-skips"]' "$f")"
  else
    pass "verdict/$name"
  fi
  rm -f "$out"
done

# test-counts: each tests/test-counts/<name>.jsonl, a stream go test -json wrote, is judged by
# actions/test-counts/run.sh; <name>.want says the exit, an ::error line it must print ("says"),
# and the counts line, which must be in the log and the summary. A red run's log must stop workflow
# commands before any test's output and resume them at the end.
for f in tests/test-counts/*.jsonl; do
  name=$(basename "$f" .jsonl)
  want=tests/test-counts/$name.want
  [ -f "$want" ] || { fail "test-counts/$name" "no $want"; continue; }
  out=$(mktemp) gho=$(mktemp) ghs=$(mktemp)
  set +e
  JSON=$f GITHUB_OUTPUT=$gho GITHUB_STEP_SUMMARY=$ghs bash actions/test-counts/run.sh >"$out" 2>&1
  status=$?
  set -e
  want_exit=$(jq -r '.exit' "$want")
  says=$(jq -r '.says' "$want")
  counts=$(jq -r '.counts' "$want")
  first=$(grep -n -m1 '^::stop-commands::' "$out" | cut -d: -f1 || true)
  token=$(grep -m1 '^::stop-commands::' "$out" | sed 's/^::stop-commands:://' || true)
  if [ "$status" != "$want_exit" ]; then
    fail "test-counts/$name" "run.sh exit $status, want $want_exit: $(tr '\n' ' ' <"$out")"
  elif [ -n "$says" ] && ! grep -qxF -- "::error title=test-counts::$says" "$out"; then
    fail "test-counts/$name" "no line '::error title=test-counts::$says' in: $(grep '^::error' "$out" | tr '\n' ' ')"
  elif ! grep -qxF -- "$counts" "$out" || ! grep -qxF -- "$counts" "$ghs"; then
    fail "test-counts/$name" "no line '$counts' in the log and the summary: $(head -1 "$out")"
  elif [ "$(grep -c -E '^(passed|failed|skipped|unfinished)=[0-9]+$' "$gho")" != 4 ]; then
    fail "test-counts/$name" "outputs: $(tr '\n' ' ' <"$gho")"
  elif [ "$want_exit" = 1 ] && { [ -z "$token" ] || [ "$(tail -1 "$out")" != "::$token::" ] ||
    grep -q -v -E '^(tests: |::error title=test-counts::|::stop-commands::)' < <(head -n "$first" "$out"); }; then
    fail "test-counts/$name" "commands are not stopped around the tests' output: $(tr '\n' ' ' <"$out")"
  else
    pass "test-counts/$name"
  fi
  rm -f "$out" "$gho" "$ghs"
done

# validate-sha: each tests/validate-sha/<name>.json runs actions/validate-sha/run.sh before, with
# a gh on PATH that gives "answer", GitHub's recorded reply to the compare call, and records how it
# was called. A null answer means gh must not be called at all: the input is refused, or on-main
# is false. The run must exit with "exit" and print the line "says".
stub=$(mktemp -d)
cat >"$stub/gh" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"$GH_CALLS"
jq -j '.answer.stdout' "$GH_FIXTURE"
jq -j '.answer.stderr' "$GH_FIXTURE" >&2
exit "$(jq -r '.answer.exit' "$GH_FIXTURE")"
EOF
chmod +x "$stub/gh"
for f in tests/validate-sha/*.json; do
  name=$(basename "$f" .json)
  out=$(mktemp) calls=$(mktemp)
  sha=$(jq -r '.sha' "$f")
  set +e
  SHA=$sha ON_MAIN=$(jq -r '.["on-main"]' "$f") REPO=$(jq -r '.repo' "$f") \
    GH_FIXTURE=$f GH_CALLS=$calls PATH="$stub:$PATH" \
    bash actions/validate-sha/run.sh before >"$out" 2>&1
  status=$?
  set -e
  want_exit=$(jq -r '.exit' "$f")
  says=$(jq -r '.says' "$f")
  want_call=$(jq -r 'if .answer == null then "" else "api repos/\(.repo)/compare/main...\(.sha)" end' "$f")
  if [ "$status" != "$want_exit" ]; then
    fail "validate-sha/$name" "run.sh exit $status, want $want_exit: $(tr '\n' ' ' <"$out")"
  elif ! grep -qxF -- "$says" "$out"; then
    fail "validate-sha/$name" "no line '$says' in: $(tr '\n' ' ' <"$out")"
  elif [ "$(cat "$calls")" != "$want_call" ]; then
    fail "validate-sha/$name" "gh called as '$(tr '\n' ' ' <"$calls")', want '$want_call'"
  else
    pass "validate-sha/$name"
  fi
  rm -f "$out" "$calls"
done

# validate-sha after: green at the sha the checkout is at, red at any other.
repo=$(mktemp -d)
git -C "$repo" init -q
git -C "$repo" -c user.name=t -c user.email=t@example.invalid commit -q --allow-empty -m one
at=$(git -C "$repo" rev-parse HEAD)
if (cd "$repo" && SHA=$at bash "$OLDPWD/actions/validate-sha/run.sh" after) >/dev/null 2>&1 &&
  ! (cd "$repo" && SHA=0123456789abcdef0123456789abcdef01234567 bash "$OLDPWD/actions/validate-sha/run.sh" after) >/dev/null 2>&1; then
  pass "validate-sha after: HEAD must be the sha"
else
  fail "validate-sha after: HEAD must be the sha" "green at another sha, or red at its own"
fi
rm -rf "$stub" "$repo"

# tree-proof: each tests/tree-proof/<name>.json runs actions/tree-proof/run.sh with a gh on PATH
# that answers each API path from "answers": a recorded file (answers/, from birdtable/go-proc;
# the edited ones are named for what was changed) or an inline exit, stdout and stderr. A path with
# no answer is a failed call. GitHub must be asked exactly the answers' paths, in their order: no
# more (a refused run's artifacts are not asked for), no fewer (the proving run on page 3 is
# reached). The run must exit with "exit", print the line "says" and write "outputs" exactly.
stub=$(mktemp -d)
cat >"$stub/gh" <<'EOF'
#!/usr/bin/env bash
[ "$1" = api ] && [ "$#" = 2 ] || { echo "stub gh: takes api <path> alone, got: $*" >&2; exit 2; }
printf '%s\n' "$2" >>"$GH_CALLS"
answer=$(jq -c --arg p "$2" '.answers[$p] // empty' "$GH_CASE")
[ -n "$answer" ] || { echo "stub gh: no answer for $2 (HTTP 599)" >&2; exit 1; }
file=$(jq -r '.file // empty' <<<"$answer")
if [ -n "$file" ]; then
  cat "$(dirname "$GH_CASE")/$file"
  exit 0
fi
jq -j '.stdout' <<<"$answer"
jq -j '.stderr' <<<"$answer" >&2
exit "$(jq -r '.exit' <<<"$answer")"
EOF
chmod +x "$stub/gh"
for f in tests/tree-proof/*.json; do
  name=$(basename "$f" .json)
  out=$(mktemp) calls=$(mktemp) gho=$(mktemp) ghs=$(mktemp)
  set +e
  SHA=$(jq -r '.sha' "$f") WORKFLOWS=$(jq -r '.workflow' "$f") SOURCES=$(jq -r '.["proof-sources"]' "$f") \
    BATCH_BRANCH=$(jq -r '.["batch-branch"]' "$f") PAGES=$(jq -r '.pages' "$f") REPO=$(jq -r '.repo' "$f") \
    GH_CASE=$f GH_CALLS=$calls GITHUB_OUTPUT=$gho GITHUB_STEP_SUMMARY=$ghs PATH="$stub:$PATH" \
    bash actions/tree-proof/run.sh >"$out" 2>&1
  status=$?
  set -e
  want_exit=$(jq -r '.exit' "$f")
  says=$(jq -r '.says' "$f")
  want_calls=$(jq -r '.answers | keys_unsorted[]' "$f")
  got_out=$(jq -R -n -c '[inputs | capture("^(?<key>[a-z-]+)=(?<value>.*)$")] | from_entries | .["proof-jobs"] |= (fromjson? // .)' "$gho")
  want_out=$(jq -c '.outputs' "$f")
  if [ "$status" != "$want_exit" ]; then
    fail "tree-proof/$name" "run.sh exit $status, want $want_exit: $(tr '\n' ' ' <"$out")"
  elif ! grep -qxF -- "$says" "$out"; then
    fail "tree-proof/$name" "no line '$says' in: $(tr '\n' ' ' <"$out")"
  elif [ "$(cat "$calls")" != "$want_calls" ]; then
    fail "tree-proof/$name" "GitHub asked: $(tr '\n' ' ' <"$calls"); want: $(tr '\n' ' ' <<<"$want_calls")"
  elif [ "$(wc -l <"$gho" | tr -d ' ')" != 5 ] || [ "$got_out" != "$want_out" ]; then
    fail "tree-proof/$name" "outputs $(tr '\n' ' ' <"$gho"), want $want_out"
  elif [ "$want_exit" = 0 ] && ! grep -qxF "tree-proof: proved: tree $(jq -r '.outputs["proved-tree"]' "$f") ($(jq -r .sha "$f")'s) by $(jq -r '.outputs["proof-source"]' "$f") run $(jq -r '.outputs["proof-run"]' "$f" | sed 's|.*/||'): $(jq -r '.outputs["proof-run"]' "$f")" "$ghs"; then
    fail "tree-proof/$name" "no proof line in the summary: $(cat "$ghs")"
  elif grep -q -v -E '^(tree-proof: |::error title=tree-proof::)' "$out"; then
    fail "tree-proof/$name" "a line of the log is not tree-proof's own: $(grep -v -E '^(tree-proof: |::error title=tree-proof::)' "$out" | head -1)"
  else
    pass "tree-proof/$name"
  fi
  rm -f "$out" "$calls" "$gho" "$ghs"
done
rm -rf "$stub"

wf=.github/workflows/standard-test.yml

# Every fixture runs through the whole action in CI, and each job's matrix names no fixture that is
# gone. matrix <job> prints the job's fixture list, sorted.
matrix() {
  awk -v job="  $1:" '$0 == job {j = 1; next} j && /^  [A-Za-z_]/ {exit} j && /^ +fixture: \[/ {print; exit}' "$wf" |
    sed -E 's/.*\[(.*)\].*/\1/' | tr -d ' ' | tr ',' '\n' | sort | tr '\n' ' '
}
for pair in verdict-fixtures:tests/verdict/*.json test-counts-fixtures:tests/test-counts/*.jsonl; do
  job=${pair%%:*}
  files=$(for f in ${pair#*:}; do f=$(basename "$f"); echo "${f%.*}"; done | sort | tr '\n' ' ')
  if [ "$files" = "$(matrix "$job")" ]; then
    pass "$job runs every fixture"
  else
    fail "$job runs every fixture" "files: $files; matrix: $(matrix "$job")"
  fi
done

# verdict needs every other job of standard-test.yml, so no job can be red and the run still green.
jobs=$(awk '/^jobs:/ {in_jobs = 1; next} in_jobs && /^  [A-Za-z_][A-Za-z0-9_-]*:$/ {sub(/:$/, ""); sub(/^  /, ""); print}' "$wf" |
  grep -vx verdict | sort | tr '\n' ' ')
needs=$(awk '/^  verdict:$/ {v = 1} v && /^    needs: \[/ {print; exit}' "$wf" |
  sed -E 's/.*\[(.*)\].*/\1/' | tr -d ' ' | tr ',' '\n' | sort | tr '\n' ' ')
if [ "$jobs" = "$needs" ]; then
  pass "verdict needs every job"
else
  fail "verdict needs every job" "jobs: $jobs; needs: $needs"
fi

echo "$fails failed"
[ "$fails" = 0 ]
