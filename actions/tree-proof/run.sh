#!/usr/bin/env bash
# tree-proof's lookup of the green whole-tree run that proves one commit's tree. See docs/tree-proof.md.
#
# In (environment): SHA, the full commit sha; TAG_SHA, the tag's full commit sha, whose tree SHA's
# must be; WORKFLOW_PATHS, a JSON list of the caller's workflow files whose runs count; SOURCES, any
# of batch, push, nightly, merge_group, label and dispatch (a private repository's alone), separated by spaces, lines or commas;
# BATCH_BRANCH, the glob a batch pull request's branch matches (may be empty); PAGES, how many pages
# of 100 green runs to read for each file, 1 to 10; REPO, owner/name; GH_TOKEN, a token that reads
# the repository's contents and actions.
#
# Out: proved, proved-tree, proof-run, proof-source and proof-jobs to $GITHUB_OUTPUT (stdout when
# unset), written whether or not the tree is proven; the proof to $GITHUB_STEP_SUMMARY; each run of
# the tree that was not taken, and why, to the log; and exit 1 when no run proves the tree.
#
# The tree is SHA's, and it must be TAG_SHA's too, so the proof is the tag's own. A run proves the
# tree only when all of these hold: it is this repository's run of this repository's code (no fork),
# of one of the named workflow files; it is completed and green; its head commit has the tree; it
# is a batch (a pull request from a branch matching BATCH_BRANCH), a push to main, a schedule on
# main, a merge queue's run for main or another pull request's (label: a ci:full run), and that
# source is in SOURCES; it holds the artifact proved-tree-<tree>, which the caller's required job
# uploads only when the run tested the whole tree and every job it needs was green; and every one of
# its jobs, as GitHub lists them now, is green or skipped. The jobs are read by go-lib/run-jobs.sh, 30 a
# page, and a list that is not surely whole, or more than 300 jobs, is no proof.
#
# Starting text: go-proc's "test.yml is green at this tree" step in release-tier.yml (the lookup by
# head_commit.tree_id, newest first, ten pages of 100) and go-run's "a green test run at this tree"
# step in release-tier.yml (each candidate's jobs read, and the run taken only when they are green).
set -euo pipefail
# shellcheck source=go-lib/run-jobs.sh
. "$(dirname "${BASH_SOURCE[0]}")/../../go-lib/run-jobs.sh"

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

# The tag's commit: the proof is the tag's own, so sha's tree must be the tag's tree.
tag_sha=${TAG_SHA:-}
if [ -z "$tag_sha" ]; then
  red "tag-sha is empty: pass the tag's full 40-hex commit sha, as \${{ github.sha }} at a tag"
elif [[ ! $tag_sha =~ ^[0-9a-f]{40}$ ]]; then
  red "tag-sha is not a full 40-hex commit sha in lower case: pass it as git prints it"
fi

[[ ${REPO:-} =~ ^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$ ]] || red "the repository is not owner/name"

# workflow-paths: a JSON list of files under .github/workflows/. Each must be a plain file name, so
# none is read as a word list or a glob.
paths_text=$(printf '%s' "${WORKFLOW_PATHS:-}" | tr '\n\t' '  ')
[ -n "${paths_text// /}" ] ||
  red "workflow-paths is empty: pass a JSON list of the caller's workflow files, as [\".github/workflows/test.yml\"]"
listed_paths=$(jq -r 'if type == "array" and length > 0 and all(.[]; type == "string") then .[] else error("") end' \
  <<<"$paths_text" 2>/dev/null) ||
  red "workflow-paths is not a JSON list of file names: pass it as [\".github/workflows/test.yml\"]"
workflows=()
while IFS= read -r wf; do
  [[ $wf =~ ^\.github/workflows/[A-Za-z0-9_.-]+\.ya?ml$ ]] ||
    red "workflow-paths holds '$(shown "$wf")', not a file in .github/workflows: name it from the repository's root"
  [[ " ${workflows[*]-} " == *" $wf "* ]] || workflows+=("$wf")
done <<<"$listed_paths"
paths_list=$(printf '%s\n' "${workflows[@]}" | jq -R . | jq -s -c .)

sources=" "
read -r -a asked_sources <<<"$(printf "%s" "${SOURCES:-}" | tr ",\n\t" "   ")"
for s in ${asked_sources[@]+"${asked_sources[@]}"}; do
  case "$s" in
  batch | push | nightly | merge_group | label | dispatch) [[ $sources == *" $s "* ]] || sources+="$s " ;;
  *) red "proof-sources holds '$(shown "$s")': it takes batch, push, nightly, merge_group, label and dispatch" ;;
  esac
done
[ "$sources" != " " ] || red "proof-sources is empty: it takes batch, push, nightly, merge_group, label and dispatch"
sources_list=${sources# }
sources_list=${sources_list% }
sources_list=${sources_list// /,}

batch=${BATCH_BRANCH:-}
[[ -z $batch || $batch =~ ^[A-Za-z0-9._/*-]+$ ]] ||
  red "batch-branch '$(shown "$batch")' is not a branch glob: letters, digits, . _ / - and * alone"

[[ ${PAGES:-} =~ ^([1-9]|10)$ ]] ||
  red "pages is '$(shown "${PAGES:-}")', not 1 to 10: GitHub lists no more than 1,000 green runs"

# dispatch is a private repository's alone, and GitHub says whether it is private, never an input:
# a run someone with write access started by hand proves only where no one else can read the code.
if [[ $sources == *" dispatch "* ]]; then
  if ! body=$(ask "repos/$REPO"); then
    red "could not ask GitHub whether $REPO is private, which proof-sources dispatch needs: $(asked)"
  fi
  private=$(jq -r --arg repo "$REPO" \
    'if (.full_name | ascii_downcase) == ($repo | ascii_downcase) then .private else "unknown" end' \
    <<<"$body" 2>/dev/null || echo unknown)
  case $private in
  true) echo "tree-proof: $REPO is private, so a dispatched run may prove the tree" ;;
  false) red "proof-sources names dispatch, and $REPO is public: a dispatched run proves only a private repository's tree" ;;
  *) red "GitHub's answer for $REPO does not say whether it is private, which proof-sources dispatch needs" ;;
  esac
fi

# The tree, from GitHub: no checkout is needed, and the tree is the commit's, not a merge's.
if ! body=$(ask "repos/$REPO/git/commits/$sha"); then
  if grep -q 'HTTP 404' "$err"; then
    red "$REPO has no commit $sha"
  fi
  red "could not ask GitHub for $sha's tree: $(asked)"
fi
tree=$(jq -r --arg sha "$sha" 'select(.sha == $sha) | .tree.sha // empty' <<<"$body" 2>/dev/null || true)
[[ $tree =~ ^[0-9a-f]{40}$ ]] || { tree=; red "GitHub's answer for commit $sha names no tree"; }

# A proof of another tree is not the tag's: a tag on an untested commit is never proven by passing a
# tested commit as sha. The same tree on two commits is one tree, so that is proven.
if [ "$tag_sha" != "$sha" ]; then
  if ! body=$(ask "repos/$REPO/git/commits/$tag_sha"); then
    if grep -q 'HTTP 404' "$err"; then
      red "$REPO has no commit $tag_sha (tag-sha)"
    fi
    red "could not ask GitHub for the tag's commit $tag_sha: $(asked)"
  fi
  tag_tree=$(jq -r --arg sha "$tag_sha" 'select(.sha == $sha) | .tree.sha // empty' <<<"$body" 2>/dev/null || true)
  [[ $tag_tree =~ ^[0-9a-f]{40}$ ]] || red "GitHub's answer for the tag's commit $tag_sha names no tree"
  [ "$tag_tree" = "$tree" ] ||
    red "sha $sha has the tree $tree, and the tag's commit $tag_sha has the tree $tag_tree: a proof of sha would not be the tag's"
  echo "tree-proof: the tag's commit $tag_sha has the same tree as $sha"
fi
echo "tree-proof: $sha has the tree $tree; looking in ${workflows[*]} for a green run of it from $sources_list"
[[ $sources == *" batch "* && -z $batch ]] &&
  echo "tree-proof: batch-branch is empty, so no pull request run is taken for a batch"

read_runs=0
refused=0
seen=" "
for wf in "${workflows[@]}"; do
  # Page 0 is sha's own runs, asked by head_sha: GitHub's status-filtered listing can leave a green
  # run out for good, a push run green and listed by its head_sha alone. The pages after it are the green runs of
  # every commit, for another commit with the same tree. Every run is judged the same either way.
  for ((page = 0; page <= PAGES; page++)); do
    if [ "$page" = 0 ]; then
      path="repos/$REPO/actions/workflows/${wf##*/}/runs?head_sha=$sha&exclude_pull_requests=true&per_page=100"
      asking="$sha's runs of $wf"
    else
      path="repos/$REPO/actions/workflows/${wf##*/}/runs?status=success&exclude_pull_requests=true&per_page=100&page=$page"
      asking="page $page of $wf's green runs"
    fi
    if ! body=$(ask "$path"); then
      if grep -q 'HTTP 404' "$err"; then
        red "$REPO has no workflow file $wf"
      fi
      red "could not ask GitHub for $asking: $(asked)"
    fi
    n=$(jq '.workflow_runs | length' <<<"$body" 2>/dev/null || true)
    [[ $n =~ ^[0-9]+$ ]] || red "GitHub's answer for $asking is not a list of runs"
    if [ "$page" = 0 ]; then
      echo "tree-proof: $n run(s) of $wf at $sha by its head_sha"
    else
      [ "$n" -gt 0 ] || break
      read_runs=$((read_runs + n))
    fi

    # Each run of the tree, newest first, judged by everything its listing says. The first line is
    # its id, then "take <source>" or "refuse <why>"; every word from GitHub is shown as printable ASCII.
    while IFS= read -r run; do
      verdict=$(jq -r --arg repo "$REPO" --arg wf "$wf" --arg paths "$paths_list" --arg batch "$batch" --arg sources "$sources" --arg tag_sha "$tag_sha" '
        def shown: tostring | gsub("[^ -~]"; "?") | .[0:100];
        def person($a): ($a.type // "") == "User" and ($a.login // "" | tostring | test("^[A-Za-z0-9-]{1,39}$"));
        (if $batch == "" then null
         else "^" + ($batch | gsub("\\."; "\\.") | gsub("\\*"; ".*")) + "$" end) as $re
        | (.head_branch // "") as $branch
        | (if .event == "pull_request" and $re != null and ($branch | test($re)) then "batch"
           elif .event == "pull_request" then "label"
           elif .event == "push" and $branch == "main" then "push"
           elif .event == "schedule" and $branch == "main" then "nightly"
           elif .event == "merge_group" and ($branch | startswith("gh-readonly-queue/main/")) then "merge_group"
           elif .event == "workflow_dispatch" then "dispatch"
           else null end) as $source
        | "\(.id | shown)\t\(.head_sha | shown | .[0:12]) (\(.event | shown) on \($branch | shown))",
          (if (.id | tostring | test("^[0-9]+$") | not) then "refuse its id is not a number"
           elif (.repository.full_name // "") != $repo then
             "refuse it is a run of \(.repository.full_name | shown), not \($repo)"
           elif (.head_repository.full_name // "") != $repo then
             "refuse it ran the code of a fork, \(.head_repository.full_name | shown)"
           elif (.path // "") != $wf then
             "refuse it is a run of \(.path | shown), not \($wf): workflow-paths is \($paths)"
           elif .status != "completed" or .conclusion != "success" then
             "refuse it is not green: \(.status | shown), \(.conclusion | shown)"
           elif (.html_url // "" | tostring
                 | test("^https://github\\.com/" + ($repo | gsub("\\."; "\\.")) + "/actions/runs/[0-9]+$") | not) then
             "refuse its page is not one of \($repo)'"'"'s runs"
           elif $source == null then
             "refuse a \(.event | shown) run on \($branch | shown) is no proof source"
           elif ($sources | contains(" " + $source + " ") | not) then
             "refuse it is a \($source) run, and proof-sources leaves \($source) out"
           elif $source == "dispatch" and .head_sha != $tag_sha then
             "refuse a dispatch run proves only the tag'"'"'s own commit \($tag_sha[0:12]), and it ran \(.head_sha | shown | .[0:12])"
           elif $source == "dispatch" and ((person(.actor) and person(.triggering_actor)) | not) then
             "refuse a dispatch run proves only when a person started it, and its actor is \(.actor.login | shown) (\(.actor.type | shown)), started by \(.triggering_actor.login | shown) (\(.triggering_actor.type | shown))"
           elif $source == "dispatch" then "take \($source) \(.id) \(.html_url) \(.actor.login) \(.triggering_actor.login)"
           else "take \($source) \(.id) \(.html_url)" end)
      ' <<<"$run")
      { IFS=$'\t' read -r id about; IFS= read -r judged; } <<<"$verdict"
      [[ $seen == *" $id "* ]] && continue
      seen+="$id "

      if [[ $judged == take\ dispatch\ * ]]; then
        # A dispatched run proves only when the person who started it, and the actor it ran as, can
        # write to the repository: GitHub's answer, asked for each of them now.
        read -r _ _ _ _ actor starter <<<"$judged"
        logins=("$actor")
        [ "$starter" = "$actor" ] || logins+=("$starter")
        for login in "${logins[@]}"; do
          [[ $judged == take\ * ]] || break
          if ! answer=$(ask "repos/$REPO/collaborators/$login/permission"); then
            if grep -q 'HTTP 404' "$err"; then
              judged="refuse a dispatch run proves only when a person with write access started it, and $login is no collaborator of $REPO"
              continue
            fi
            red "could not ask GitHub for $login's access to $REPO: $(asked)"
          fi
          access=$(jq -r --arg login "$login" \
            'if (.user.login // "" | ascii_downcase) == ($login | ascii_downcase) then .permission // "none" else "unknown" end' \
            <<<"$answer" 2>/dev/null || echo unknown)
          case $access in
          admin | write) echo "tree-proof: $login has $access access to $REPO" ;;
          *) judged="refuse a dispatch run proves only when a person with write access started it, and $login has $(shown "$access") access" ;;
          esac
        done
      fi
      if [[ $judged == take\ * ]]; then
        read -r _ source id url _ <<<"$judged"
        if ! arts=$(ask "repos/$REPO/actions/runs/$id/artifacts?name=proved-tree-$tree&per_page=100"); then
          red "could not ask GitHub for run $id's artifacts: $(asked)"
        fi
        held=$(jq --arg name "proved-tree-$tree" --arg id "$id" \
          '[.artifacts[]? | select(.name == $name and (.workflow_run.id | tostring) == $id)] | length' <<<"$arts" 2>/dev/null || true)
        if [ "${held:-0}" = 0 ]; then
          judged="refuse it holds no proved-tree-$tree: its required job uploaded none, so the run did not prove the whole tree green"
        else
          # A page that fails is red, and a list that is not whole is no proof. listed and unread are read_jobs'.
          got=0
          read_jobs "$id" tree-proof || got=$?
          [ "$got" != 1 ] || red "could not ask GitHub for run $id's jobs, $unread: $(asked)"
          # A name GitHub lists twice keeps its worst conclusion, so a red job is never hidden.
          jobs=$(jq -c '
            reduce (.jobs // [])[] as $j ({};
              ($j.name | tostring) as $k | ($j.conclusion // $j.status // "unknown" | tostring) as $c
              | if (.[$k] // "success") as $o | $o == "success" or $o == "skipped" then .[$k] = $c else . end)
          ' <<<"$listed" 2>/dev/null || echo '{}')
          # An empty why is proof, so a list that is not whole always has a reason.
          why=${unread:-the list of its jobs is not whole}
          [ "$got" != 0 ] || why=$(jq -r '
            def shown: tostring | gsub("[^ -~]"; "?") | .[0:100];
            (.jobs // []) as $j
            | if ($j | length) == 0 then "it lists no job"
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
