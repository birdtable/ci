#!/usr/bin/env bash
# validate-sha's two checks, before and after the checkout. See docs/validate-sha.md.
#
# bash run.sh before. In (environment): SHA, the input; ON_MAIN, true or false; REPO, owner/name;
# GH_TOKEN, a token that reads the repository's contents. Refuses anything but a full sha of 40
# lower-case hex digits and, when ON_MAIN is true, a commit that is not main's head or behind it,
# asking GitHub for refs/heads/main and then its compare API, so nothing is checked out first.
#
# bash run.sh after. In: SHA, and the checkout as the working directory. Red unless HEAD is SHA.
#
# Starting text: go-proc's release-tier.yml ("sha is a full commit sha", "the tree is the sha's",
# "the sha is on main"), whose on-main rule is the one every copy now keeps.
set -euo pipefail

red() {
  echo "::error title=validate-sha::$*"
  exit 1
}

case "${1:-}" in
before)
  # The input is not echoed until it is known to be 40 hex digits: it may be any text.
  sha=${SHA:-}
  if [ -z "$sha" ]; then
    red "sha is empty: pass the full 40-hex commit sha"
  elif [[ $sha =~ ^[0-9a-f]{40}$ ]]; then
    :
  elif [[ $sha =~ ^[0-9a-fA-F]{40}$ ]]; then
    red "sha has upper-case hex digits: pass it as git prints it, in lower case"
  elif [[ $sha =~ ^[0-9a-fA-F]{4,39}$ ]]; then
    red "sha is a short hash (${#sha} digits): pass the full 40-hex commit sha"
  else
    red "sha is not a commit sha (a branch, a tag or other text): pass the full 40-hex commit sha"
  fi

  case "${ON_MAIN:-}" in
  false)
    echo "validate-sha: $sha is a full sha; on-main is false, so it is not checked against main"
    exit 0
    ;;
  true) ;;
  *) red "on-main is neither true nor false" ;;
  esac

  [[ ${REPO:-} =~ ^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$ ]] || red "the repository is not owner/name"

  err=$(mktemp)
  trap 'rm -f "$err"' EXIT
  # main is read by its branch ref, never by its name: GitHub resolves the name "main" to a tag
  # named main when the repository has one, and whoever pushes that tag chooses its commit. So the
  # compare below names main's head by its sha.
  if ! ref=$(gh api "repos/$REPO/git/ref/heads/main" 2>"$err"); then
    if grep -q 'HTTP 404' "$err"; then
      red "$REPO has no branch main"
    fi
    red "could not ask GitHub for main's head: $(head -c 300 "$err" | LC_ALL=C tr -c ' -~' ' ')"
  fi
  main=$(jq -r 'if .ref == "refs/heads/main" and .object.type == "commit" then .object.sha else empty end' <<<"$ref" 2>/dev/null || true)
  [[ $main =~ ^[0-9a-f]{40}$ ]] || red "GitHub's answer for refs/heads/main names no commit"

  # compare/<main's head>...<sha>: identical when sha is main's head, behind when it is an ancestor
  # of it.
  if ! body=$(gh api "repos/$REPO/compare/$main...$sha" 2>"$err"); then
    if grep -q 'HTTP 404' "$err"; then
      red "$REPO has no commit $sha"
    fi
    # GitHub's text, cut and made printable, as tree-proof's asked() does: no control character
    # reaches the log, so it can start no line of its own.
    red "could not ask GitHub whether $sha is on main: $(head -c 300 "$err" | LC_ALL=C tr -c ' -~' ' ')"
  fi
  status=$(jq -r '.status // empty' <<<"$body" 2>/dev/null || true)
  case "$status" in
  identical) echo "validate-sha: $sha is main's head" ;;
  behind) echo "validate-sha: $sha is on main, $(jq -r '.behind_by' <<<"$body") commits behind its head" ;;
  ahead | diverged) red "$sha is not on main ($status): this job proves a commit on main alone" ;;
  *) red "GitHub's compare answer has no status this action knows: '${status:0:40}'" ;;
  esac
  ;;
after)
  sha=${SHA:-}
  head=$(git rev-parse HEAD) || red "the checkout has no HEAD"
  [ "$head" = "$sha" ] || red "the checkout is at $head, not $sha"
  echo "validate-sha: checked out at $sha"
  ;;
*)
  red "run.sh takes before or after"
  ;;
esac
