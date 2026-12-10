#!/usr/bin/env bash
# own-ci: a repository's workflows are thin callers of birdtable/ci. Its page: docs/own-ci.md.
#
# Every job of every file in .github/workflows is a call (a job-level uses: of
# birdtable/ci/.github/workflows/) or one of the standard's two jobs, whose steps are each a uses: of
# birdtable/ci/actions/verdict or actions/nightly-report. Anything with steps of its own is red. So
# is a permission to write, but for a call of go-release.yml at a commit (contents) and the
# nightly's report job (issues, actions). Red too on anything it cannot read.
#
# In (environment): WORKFLOWS_DIR, a folder of workflow files to read; when unset they are read from
# the REPO (GITHUB_REPOSITORY) at REF (GITHUB_SHA; empty: its default branch) with gh api, which
# needs GH_TOKEN with contents: read. NONE_OK=true (the sweep) makes a repository with no workflow
# folder green. Needs yq (mikefarah, v4) and jq. Out: one line per broken rule, and exit 1 on any.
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
    if [ "${NONE_OK:-}" = true ] && grep -q 'HTTP 404' "$tmp/err"; then
      echo "own-ci: green: no workflow"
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
  jq -c --arg file "$name" '{file: $file, permissions: .permissions, jobs: .jobs}' <<<"$doc" >>"$tmp/all"
done

report=$(jq -r '
  def uses: (.uses // "") | tostring | ascii_downcase;
  # The scopes a permissions: asks to write, [] when none; only a name GitHub could give is printed.
  def writes:
    .permissions as $p
    | if $p == null or $p == "read-all" then []
      elif ($p | type) != "object" then ["all"]
      else [$p | to_entries[] | select(.value != "read" and .value != "none")
            | .key | if test("^[a-z-]+\\z") then . else "?" end]
      end;
  def steps_all(re): (.steps // []) as $s
    | (has("uses") | not) and ($s | length) > 0 and all($s[]; (has("run") | not) and (uses | test(re)));
  def standard: steps_all("^birdtable/ci/actions/(verdict|nightly-report)@[0-9a-f]{40}\\z");
  def why:
    if has("uses") then
      if uses | startswith("birdtable/ci/.github/workflows/") then empty
      else "calls a workflow that is not birdtable/ci'\''s" end
    elif standard then empty
    elif steps_all("^birdtable/ci/actions/(verdict|nightly-report)@") then
      "names an action of birdtable/ci at a ref that is not a 40-hex commit"
    else "has steps of its own (\([.steps[]? | select(has("run"))] | length) run:); a job is a call of birdtable/ci"
    end;
  def write_why:
    writes as $w
    | if $w == [] then empty
      elif (uses | test("^birdtable/ci/\\.github/workflows/go-release\\.yml@[0-9a-f]{40}\\z")) and $w == ["contents"] then empty
      elif steps_all("^birdtable/ci/actions/nightly-report@[0-9a-f]{40}\\z") and ($w - ["issues", "actions"]) == [] then empty
      else "asks to write: \($w | join(", "))"
      end;
  .file as $file
  | (select(writes != []) | "\($file): the top-level permissions ask to write: \(writes | join(", "))"),
    (.jobs | to_entries[] | .key as $id | .value | (why, write_why) | "\($file): \($id): \(.)")' "$tmp/all") ||
  red "a workflow could not be judged"

if [ -n "$report" ]; then
  while IFS= read -r line; do
    echo "::error title=own-ci::$line"
  done <<<"$report"
  echo "own-ci: red: a workflow is a call of birdtable/ci, with: and nothing of its own (docs/own-ci.md)"
  exit 1
fi
echo "own-ci: green"
