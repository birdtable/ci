#!/usr/bin/env bash
# tree-proof's lookup of the green whole-tree run that proves one commit's tree. See docs/tree-proof.md.
#
# In (environment): SHA, the full commit sha; WORKFLOWS, the caller's workflow files whose runs count,
# separated by spaces or lines; SOURCES, any of batch, push and nightly, separated by spaces, lines or
# commas; BATCH_BRANCH, the glob a batch pull request's branch matches (may be empty); PAGES, how many
# pages of 100 green runs to read for each file, 1 to 10; REPO, owner/name; GH_TOKEN, a token that
# reads the repository's contents and actions.
#
# Out: proved, proved-tree, proof-run, proof-source and proof-jobs to $GITHUB_OUTPUT (stdout when
# unset), written whether or not the tree is proven; the proof to $GITHUB_STEP_SUMMARY; each run of
# the tree that was not taken, and why, to the log; and exit 1 when no run proves the tree.
#
# A run proves the tree only when all of these hold: it is this repository's run of this repository's
# code (no fork), of one of the named workflow files; it is completed and green; its head commit has
# the tree; it is a batch (a pull request from a branch matching BATCH_BRANCH), a push to main or a
# schedule on main, and that source is in SOURCES; it holds the artifact proved-tree-<tree>, which
# the standard's proof job uploads only when the run tested the whole tree and every job was green;
# and every one of its jobs, as GitHub lists them now, is green or skipped.
#
# Starting text: go-proc's "test.yml is green at this tree" step in release-tier.yml (the lookup by
# head_commit.tree_id, newest first, ten pages of 100) and go-run's "a green test run at this tree"
# step in release-tier.yml (each candidate's jobs read, and the run taken only when they are green).
set -euo pipefail

output=${GITHUB_OUTPUT:-/dev/stdout}
summary=${GITHUB_STEP_SUMMARY:-/dev/stdout}

tree=
jobs='{}'

# The outputs are written on every path, so a caller that lets this step fail reads proved=false,
# never an empty value.
finish() {
  local proved=$1 run=$2 source=$3
  {
    echo "proved=$proved"
    echo "proved-tree=$tree"
    echo "proof-run=$run"
    echo "proof-source=$source"
    echo "proof-jobs=$jobs"
  } >>"$output"
}

red() {
  finish false "" ""
  echo "::error title=tree-proof::$*"
  exit 1
}

# Text from an input or from GitHub is shown as printable ASCII alone, cut to 100 characters, so it
# cannot carry a line break, and with it a workflow command, into the log.
shown() { printf '%s' "$1" | LC_ALL=C tr -c ' -~' '?' | head -c 100; }

err=$(mktemp)
trap 'rm -f "$err"' EXIT

# One read-only call. Its stdin is closed: the callers below read their own loops' input.
ask() { gh api "$1" 2>"$err" </dev/null; }
asked() { head -c 300 "$err" | LC_ALL=C tr -c ' -~' ' '; }

# The inputs. The sha is not echoed until it is known to be 40 hex digits: it may be any text.
sha=${SHA:-}
if [ -z "$sha" ]; then
  red "sha is empty: pass the full 40-hex commit sha"
elif [[ ! $sha =~ ^[0-9a-f]{40}$ ]]; then
  red "sha is not a full 40-hex commit sha in lower case: pass it as git prints it"
fi

[[ ${REPO:-} =~ ^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$ ]] || red "the repository is not owner/name"

read -r -a workflows <<<"$(printf '%s' "${WORKFLOWS:-}" | tr '\n\t' '  ')"
[ "${#workflows[@]}" -gt 0 ] || red "workflow is empty: name the caller's workflow file, as .github/workflows/test.yml"
for wf in "${workflows[@]}"; do
  [[ $wf =~ ^\.github/workflows/[A-Za-z0-9_.-]+\.ya?ml$ ]] ||
    red "workflow '$(shown "$wf")' is not a file in .github/workflows: name it from the repository's root"
done

sources=" "
read -r -a asked_sources <<<"$(printf "%s" "${SOURCES:-}" | tr ",\n\t" "   ")"
for s in ${asked_sources[@]+"${asked_sources[@]}"}; do
  case "$s" in
  batch | push | nightly) [[ $sources == *" $s "* ]] || sources+="$s " ;;
  *) red "proof-sources holds '$(shown "$s")': it takes batch, push and nightly" ;;
  esac
done
[ "$sources" != " " ] || red "proof-sources is empty: it takes batch, push and nightly"
sources_list=${sources# }
sources_list=${sources_list% }
sources_list=${sources_list// /,}

batch=${BATCH_BRANCH:-}
[[ -z $batch || $batch =~ ^[A-Za-z0-9._/*-]+$ ]] ||
  red "batch-branch '$(shown "$batch")' is not a branch glob: letters, digits, . _ / - and * alone"

[[ ${PAGES:-} =~ ^([1-9]|10)$ ]] ||
  red "pages is '$(shown "${PAGES:-}")', not 1 to 10: GitHub lists no more than 1,000 green runs"

# The tree, from GitHub: no checkout is needed, and the tree is the commit's, not a merge's.
if ! body=$(ask "repos/$REPO/git/commits/$sha"); then
  if grep -q 'HTTP 404' "$err"; then
    red "$REPO has no commit $sha"
  fi
  red "could not ask GitHub for $sha's tree: $(asked)"
fi
tree=$(jq -r --arg sha "$sha" 'select(.sha == $sha) | .tree.sha // empty' <<<"$body" 2>/dev/null || true)
[[ $tree =~ ^[0-9a-f]{40}$ ]] || { tree=; red "GitHub's answer for commit $sha names no tree"; }
echo "tree-proof: $sha has the tree $tree; looking in ${workflows[*]} for a green run of it from $sources_list"
[[ $sources == *" batch "* && -z $batch ]] &&
  echo "tree-proof: batch-branch is empty, so no pull request run is taken for a batch"

read_runs=0
refused=0
seen=" "
for wf in "${workflows[@]}"; do
  for ((page = 1; page <= PAGES; page++)); do
    path="repos/$REPO/actions/workflows/${wf##*/}/runs?status=success&exclude_pull_requests=true&per_page=100&page=$page"
    if ! body=$(ask "$path"); then
      if grep -q 'HTTP 404' "$err"; then
        red "$REPO has no workflow file $wf"
      fi
      red "could not ask GitHub for page $page of $wf's green runs: $(asked)"
    fi
    n=$(jq '.workflow_runs | length' <<<"$body" 2>/dev/null || true)
    [[ $n =~ ^[0-9]+$ ]] || red "GitHub's answer for page $page of $wf's runs is not a list of runs"
    [ "$n" -gt 0 ] || break
    read_runs=$((read_runs + n))

    # Each run of the tree, newest first, judged by everything its listing says. The first line is
    # its id, then "take <source>" or "refuse <why>"; every word from GitHub is shown as printable ASCII.
    while IFS= read -r run; do
      verdict=$(jq -r --arg repo "$REPO" --arg wf "$wf" --arg batch "$batch" --arg sources "$sources" '
        def shown: tostring | gsub("[^ -~]"; "?") | .[0:100];
        (if $batch == "" then null
         else "^" + ($batch | gsub("\\."; "\\.") | gsub("\\*"; ".*")) + "$" end) as $re
        | (.head_branch // "") as $branch
        | (if .event == "pull_request" and $re != null and ($branch | test($re)) then "batch"
           elif .event == "push" and $branch == "main" then "push"
           elif .event == "schedule" and $branch == "main" then "nightly"
           else null end) as $source
        | "\(.id | shown)\t\(.head_sha | shown | .[0:12]) (\(.event | shown) on \($branch | shown))",
          (if (.id | tostring | test("^[0-9]+$") | not) then "refuse its id is not a number"
           elif (.repository.full_name // "") != $repo then
             "refuse it is a run of \(.repository.full_name | shown), not \($repo)"
           elif (.head_repository.full_name // "") != $repo then
             "refuse it ran the code of a fork, \(.head_repository.full_name | shown)"
           elif (.path // "") != $wf then "refuse it is a run of \(.path | shown), not \($wf)"
           elif .status != "completed" or .conclusion != "success" then
             "refuse it is not green: \(.status | shown), \(.conclusion | shown)"
           elif (.html_url // "" | tostring
                 | test("^https://github\\.com/" + ($repo | gsub("\\."; "\\.")) + "/actions/runs/[0-9]+$") | not) then
             "refuse its page is not one of \($repo)'"'"'s runs"
           elif $source == null then
             "refuse a \(.event | shown) run on \($branch | shown) is no proof source"
           elif ($sources | contains(" " + $source + " ") | not) then
             "refuse it is a \($source) run, and proof-sources leaves \($source) out"
           else "take \($source) \(.id) \(.html_url)" end)
      ' <<<"$run")
      { IFS=$'\t' read -r id about; IFS= read -r judged; } <<<"$verdict"
      [[ $seen == *" $id "* ]] && continue
      seen+="$id "

      if [[ $judged == take\ * ]]; then
        read -r _ source id url <<<"$judged"
        if ! arts=$(ask "repos/$REPO/actions/runs/$id/artifacts?name=proved-tree-$tree&per_page=100"); then
          red "could not ask GitHub for run $id's artifacts: $(asked)"
        fi
        held=$(jq --arg name "proved-tree-$tree" --arg id "$id" \
          '[.artifacts[]? | select(.name == $name and (.workflow_run.id | tostring) == $id)] | length' <<<"$arts" 2>/dev/null || true)
        if [ "${held:-0}" = 0 ]; then
          judged="refuse it holds no proved-tree-$tree: its proof job did not find the whole tree green"
        else
          if ! listed=$(ask "repos/$REPO/actions/runs/$id/jobs?filter=latest&per_page=100"); then
            red "could not ask GitHub for run $id's jobs: $(asked)"
          fi
          # A name GitHub lists twice keeps its worst conclusion, so a red job is never hidden.
          jobs=$(jq -c '
            reduce (.jobs // [])[] as $j ({};
              ($j.name | tostring) as $k | ($j.conclusion // $j.status // "unknown" | tostring) as $c
              | if (.[$k] // "success") as $o | $o == "success" or $o == "skipped" then .[$k] = $c else . end)
          ' <<<"$listed" 2>/dev/null || echo '{}')
          why=$(jq -r '
            def shown: tostring | gsub("[^ -~]"; "?") | .[0:100];
            (.jobs // []) as $j
            | if ($j | length) == 0 then "it lists no job"
              elif (.total_count // 0) > ($j | length) then
                "it has \(.total_count | shown) jobs, and tree-proof reads 100"
              else [$j[] | select(.conclusion != "success" and .conclusion != "skipped")
                    | "\(.name | shown) is \(.conclusion // .status | shown)"]
                   | if length == 0 then "" else "job " + join(", job ") end end
          ' <<<"$listed" 2>/dev/null || echo "its jobs could not be read")
          if [ -z "$why" ]; then
            echo "tree-proof: run $id $about proves the tree: green, from $source, holding proved-tree-$tree"
            echo "tree-proof: proved: tree $tree ($sha's) by $source run $id: $url" >>"$summary"
            finish true "$url" "$source"
            exit 0
          fi
          judged="refuse $why"
        fi
      fi
      refused=$((refused + 1))
      echo "tree-proof: run $id $about is not proof: ${judged#refuse }"
    done < <(jq -c --arg tree "$tree" '.workflow_runs[] | select(.head_commit.tree_id == $tree)' <<<"$body")
  done
done

red "no green whole-tree run proves the tree $tree ($sha's): $read_runs green runs read, $refused of them of this tree and refused above"
