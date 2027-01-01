#!/usr/bin/env bash
# The tree-proof suite: bash tests/run.sh tree-proof [case] from the repository's root. Needs bash and jq.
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
#
# A long job list is written short: an answer {"total": N, "jobs": [...]} is a page whose jobs are, in
# order, [from, to] for the green jobs "test part <n>" of id n and attempt 2, or a job as it is; and
# "proof-jobs" may be such a list, of [from, to] and {"<name>": "<conclusion>"}.
#
# A case with a "break" is run twice: as it is, and on a copy where "from", which is once in "file",
# reads "to". The case must be red there, so the line it is for is seen to do its work. A "given" is an
# edit of the same form that both runs have: a fault in one script, for a line of another that holds it.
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
if jq -e 'has("total")' >/dev/null <<<"$answer"; then
  jq -c '{total_count: .total, jobs: [.jobs[] | if type == "array" then range(.[0]; .[1] + 1)
    | {id: ., name: "test part \(.)", status: "completed", conclusion: "success", run_attempt: 2} else . end]}' <<<"$answer"
  exit 0
fi
jq -j '.stdout' <<<"$answer"
jq -j '.stderr' <<<"$answer" >&2
exit "$(jq -r '.exit' <<<"$answer")"
EOF
chmod +x "$stub/gh"
judge() { # $1 the case, $2 the folder whose tree-proof runs: prints what is wrong, nothing when it is right
  local f=$1 out calls gho ghs status want_exit says want_calls got_out want_out
  out=$(mktemp) calls=$(mktemp) gho=$(mktemp) ghs=$(mktemp)
  set +e
  SHA=$(jq -r '.sha' "$f") TAG_SHA=$(jq -r '.["tag-sha"]' "$f") WORKFLOW_PATHS=$(jq -r '.["workflow-paths"]' "$f") \
    SOURCES=$(jq -r '.["proof-sources"]' "$f") \
    BATCH_BRANCH=$(jq -r '.["batch-branch"]' "$f") PAGES=$(jq -r '.pages' "$f") REPO=$(jq -r '.repo' "$f") \
    GH_CASE=$f GH_CALLS=$calls GITHUB_OUTPUT=$gho GITHUB_STEP_SUMMARY=$ghs PATH="$stub:$PATH" \
    bash "$2/actions/tree-proof/run.sh" >"$out" 2>&1
  status=$?
  set -e
  want_exit=$(jq -r '.exit' "$f")
  says=$(jq -r '.says' "$f")
  want_calls=$(jq -r '.answers | keys_unsorted[]' "$f")
  got_out=$(jq -R -n -c '[inputs | capture("^(?<key>[a-z-]+)=(?<value>.*)$")] | from_entries | .["proof-jobs"] |= (fromjson? // .)' "$gho")
  want_out=$(jq -c '.outputs | .["proof-jobs"] |= if type == "array" then
    [.[] | if type == "array" then range(.[0]; .[1] + 1) | {"test part \(.)": "success"} else . end] | add else . end' "$f")
  if [ "$status" != "$want_exit" ]; then
    echo "run.sh exit $status, want $want_exit: $(tr '\n' ' ' <"$out")"
  elif ! grep -qxF -- "$says" "$out"; then
    echo "no line '$says' in: $(tr '\n' ' ' <"$out")"
  elif [ "$(cat "$calls")" != "$want_calls" ]; then
    echo "GitHub asked: $(tr '\n' ' ' <"$calls"); want: $(tr '\n' ' ' <<<"$want_calls")"
  elif [ "$(wc -l <"$gho" | tr -d ' ')" != 5 ] || [ "$got_out" != "$want_out" ]; then
    echo "outputs $(tr '\n' ' ' <"$gho"), want $want_out"
  elif [ "$want_exit" = 0 ] && ! grep -qxF "tree-proof: proved: tree $(jq -r '.outputs["proved-tree"]' "$f") ($(jq -r .sha "$f")'s) by $(jq -r '.outputs["proof-source"]' "$f") run $(jq -r '.outputs["proof-run"]' "$f" | sed 's|.*/||'): $(jq -r '.outputs["proof-run"]' "$f")" "$ghs"; then
    echo "no proof line in the summary: $(cat "$ghs")"
  elif grep -q -v -E '^(tree-proof: |::error title=tree-proof::)' "$out"; then
    echo "a line of the log is not tree-proof's own: $(grep -v -E '^(tree-proof: |::error title=tree-proof::)' "$out" | head -1)"
  fi
  rm -f "$out" "$calls" "$gho" "$ghs"
}
edit() { # $1 the case, $2 its edit's name, $3 the copy: makes the edit there, or fails
  local file text
  file=$(jq -r --arg e "$2" '.[$e].file' "$1")
  text=$(jq -e -j --arg e "$2" --rawfile s "$3/$file" '.[$e] as $b | ($s | split($b.from))
    | if length == 2 then join($b.to) + "." else error("not once") end' "$1" 2>/dev/null) || return 1
  printf '%s' "${text%.}" >"$3/$file"
}
for f in tests/tree-proof/*.json; do
  name=$(basename "$f" .json)
  # shellcheck disable=SC2053 # a case's name may be a glob, such as 'jobs-*'
  [ "$#" = 0 ] || [[ $name == $1 ]] || continue
  copy=$(mktemp -d)
  mkdir "$copy/actions" "$copy/go-lib"
  cp -R actions/tree-proof "$copy/actions/"
  cp go-lib/run-jobs.sh go-lib/tree-runs.sh "$copy/go-lib/"
  if jq -e 'has("given")' "$f" >/dev/null && ! edit "$f" given "$copy"; then
    why="its given's text is not in its file exactly once"
  else
    why=$(judge "$f" "$copy")
  fi
  if [ -z "$why" ] && jq -e 'has("break")' "$f" >/dev/null; then
    if ! edit "$f" break "$copy"; then
      why="its break's text is not in its file exactly once"
    elif [ -z "$(judge "$f" "$copy")" ]; then
      why="stays right with its line broken"
    fi
  fi
  rm -rf "$copy"
  if [ -z "$why" ]; then pass "tree-proof/$name"; else fail "tree-proof/$name" "$why"; fi
done
rm -rf "$stub"

echo "$fails failed"
[ "$fails" = 0 ]
