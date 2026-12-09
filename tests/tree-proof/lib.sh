#!/usr/bin/env bash
# The tree-proof suite: bash tests/run.sh tree-proof from the repository's root. Needs bash and jq.
# standard-test.yml's tree-proof job runs the whole action against this repository, which holds no
# proof.
set -euo pipefail
cd "$(dirname "$0")/../.."

fails=0
pass() { echo "ok   $1"; }
fail() { echo "FAIL $1: $2"; fails=$((fails + 1)); }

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
  SHA=$(jq -r '.sha' "$f") TAG_SHA=$(jq -r '.["tag-sha"]' "$f") WORKFLOW_PATHS=$(jq -r '.["workflow-paths"]' "$f") \
    SOURCES=$(jq -r '.["proof-sources"]' "$f") \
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

echo "$fails failed"
[ "$fails" = 0 ]
