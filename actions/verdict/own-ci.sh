#!/usr/bin/env bash
# own-ci: a repository's workflows are thin callers of birdtable/ci. Its page: docs/own-ci.md.
#
# Red on a job, in any file of .github/workflows, that is not in the declared caller jobs and is
# not the standard's: a job-level uses: of birdtable/ci/.github/workflows/, or steps that are each a
# uses: of birdtable/ci/actions/. So a run: step is red in every job that is not declared. Red too
# on a declared id that no workflow has, and on anything it cannot read.
#
# In (environment): CALLER_JOBS, a JSON list of job ids; when unset (the sweep), the union of the
# caller-jobs of the repository's own verdict steps. WORKFLOWS_DIR, a folder of workflow files to
# read; when unset they are read from the REPO (GITHUB_REPOSITORY) at REF (GITHUB_SHA; empty: its
# default branch) with gh api, which needs GH_TOKEN with contents: read. Needs yq (mikefarah, v4)
# and jq. Out: one line per declared job and per broken rule, and exit 1 on any broken rule.
set -euo pipefail
shopt -s nullglob

red() {
  echo "::error title=own-ci::$*"
  exit 1
}

command -v yq >/dev/null || red "yq is not on PATH: run the verdict job on ubuntu-latest"

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

dir=${WORKFLOWS_DIR:-}
if [ -z "$dir" ]; then
  repo=${REPO:-${GITHUB_REPOSITORY:-}}
  ref=${REF-${GITHUB_SHA:-}}
  [[ $repo =~ ^[A-Za-z0-9._-]+/[A-Za-z0-9._-]+$ ]] || red "no repository to read"
  query=${ref:+?ref=$ref}
  dir=$tmp/workflows
  mkdir "$dir"
  if ! entries=$(gh api "repos/$repo/contents/.github/workflows$query" --jq '.[] | "\(.type) \(.name)"' 2>"$tmp/err"); then
    # The sweep meets repositories with no workflow at all; a verdict job runs from one.
    if [ -z "${CALLER_JOBS+x}" ] && grep -q 'HTTP 404' "$tmp/err"; then
      echo "own-ci: no workflow"
      exit 0
    fi
    red "cannot read the workflows of $repo: the job needs contents: read"
  fi
  while read -r type name; do
    case $name in *.yml | *.yaml) ;; *) continue ;; esac
    [[ $name =~ ^[A-Za-z0-9._-]+$ ]] || red "a workflow's file name holds a character this check does not read: rename it"
    [ "$type" = file ] || red "$name is not a plain file"
    gh api -H 'Accept: application/vnd.github.raw' "repos/$repo/contents/.github/workflows/$name$query" >"$dir/$name" ||
      red "cannot read $name of $repo"
  done <<<"$entries"
fi

files=("$dir"/*.yml "$dir"/*.yaml)
[ "${#files[@]}" -gt 0 ] || red "no workflow file to read"

# Aliases and merge keys are followed, so a job built from them is judged as GitHub runs it.
: >"$tmp/all"
for f in "${files[@]}"; do
  name=${f##*/}
  [[ $name =~ ^[A-Za-z0-9._-]+$ ]] || red "a workflow's file name holds a character this check does not read: rename it"
  doc=$(yq -o=json 'explode(.)' "$f" 2>/dev/null) || red "$name: not YAML this check can read"
  jq -e -s 'length == 1 and (.[0].jobs | type == "object" and all(.[];
      type == "object" and ((.steps // []) | type == "array" and all(.[]; type == "object"))))' \
    >/dev/null 2>&1 <<<"$doc" || red "$name: not one workflow with jobs"
  jq -e '.jobs | keys | all(.[]; test("^[A-Za-z_][A-Za-z0-9_-]*\\z"))' >/dev/null <<<"$doc" ||
    red "$name: a job id is not [A-Za-z_][A-Za-z0-9_-]*"
  jq -c --arg file "$name" '{file: $file, jobs: .jobs}' <<<"$doc" >>"$tmp/all"
done

id_list='type == "array" and all(.[]; type == "string" and test("^[A-Za-z_][A-Za-z0-9_-]*\\z"))'

if [ -n "${CALLER_JOBS+x}" ]; then
  jq -e "$id_list" >/dev/null 2>&1 <<<"$CALLER_JOBS" ||
    red "caller-jobs is not a JSON list of job ids, e.g. '[\"publish\"]'"
  declared=$(jq -c . <<<"$CALLER_JOBS")
else
  declared='[]'
  while IFS= read -r list; do
    list=$(jq -r . <<<"$list")
    jq -e "$id_list" >/dev/null 2>&1 <<<"$list" ||
      red "a verdict step's caller-jobs is not a JSON list of job ids written in the file"
    declared=$(jq -c --argjson more "$list" '. + $more | unique' <<<"$declared")
  done < <(jq -c '.jobs[] | .steps[]? | select((.uses // "" | ascii_downcase) | startswith("birdtable/ci/actions/verdict@"))
      | .with["caller-jobs"]? // empty | select(. != "")' "$tmp/all")
fi

report=$(jq -r -s --argjson declared "$declared" '
  def std_call: (.uses | type == "string") and (.uses | ascii_downcase | startswith("birdtable/ci/.github/workflows/"));
  def why:
    if has("uses") then
      if std_call then null else "calls a workflow that is not birdtable/ci'\''s, and is not in caller-jobs" end
    else (.steps // []) as $s
      | ($s | map(select(has("run"))) | length) as $runs
      | if $runs > 0 then "has \($runs) run: step(s) and is not in caller-jobs"
        elif ($s | length) > 0 and all($s[]; (.uses // "" | ascii_downcase | startswith("birdtable/ci/actions/"))) then null
        else "has steps of its own and is not in caller-jobs"
        end
    end;
  ([.[] | .jobs | keys[]] | unique) as $all
  | (.[] | .file as $file | .jobs | to_entries[] | .key as $id
      | if ($declared | index($id)) then "declared \($file): \($id)"
        else (.value | why) as $w | if $w then "red \($file): \($id): \($w)" else empty end
        end),
    ($declared - $all | .[] | "red caller-jobs names a job no workflow has: \(.)")' "$tmp/all") ||
  red "a workflow could not be judged"

broken=0
while IFS= read -r line; do
  case $line in
  "declared "*) echo "own-ci: declared caller job: ${line#declared }" ;;
  "red "*)
    echo "::error title=own-ci::${line#red }"
    broken=1
    ;;
  esac
done <<<"$report"
if [ "$broken" != 0 ]; then
  echo "own-ci: red: move the job to a birdtable/ci workflow, or list it in caller-jobs with why (docs/own-ci.md)"
  exit 1
fi
echo "own-ci: green"
