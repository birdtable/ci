#!/usr/bin/env bash
# run.sh is the check step of public-text.yml, in one script so the private names list lives in this one
# step alone: decoded, read by check.mjs, and deleted by this script's EXIT trap, red, green or killed.
# So is the folder check.mjs writes the pull request's text to for gitleaks: it is under $work, its TMPDIR.
# It reads NAMES (the secret, one line of base64 of the plain list; empty when the caller passes none),
# NAMES_REQUIRED, RUNNER_TEMP and GITHUB_TOKEN from the step's env, and the clone from ./pr, of which check.mjs
# reads git's objects alone: nothing is checked out.
# The list reaches no other step: no output, no artifact, no summary, no GITHUB_ENV, no tracing. Every
# message here is a fixed line, and none holds a byte of the list.
set +x
set -eu
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
dir="$RUNNER_TEMP/names"
work="$RUNNER_TEMP/public-text-work"
trap 'rm -rf "$dir" "$work"' EXIT
mkdir -m 700 "$work"

names=()
if [ -z "${NAMES:-}" ]; then
  if [ "${NAMES_REQUIRED:-}" = true ]; then
    echo "::error title=public-text::this run has no private names list, which this repository requires, so the names were not read (a pull request from a fork or from Dependabot has no secrets)"
    exit 1
  fi
  echo "public-text: no private names list on this run, so the names are not read"
else
  # The runner masks a secret line by line, '\r' and '\n' alike, so a secret of more than one line is
  # refused: a bare name would become a mask, and a pull request could test a guess against it.
  case "$NAMES" in
    *$'\n'* | *$'\r'*)
      echo "::error title=public-text::the private names list secret is more than one line: it must be the plain list as one line of base64"
      exit 1
      ;;
  esac
  mkdir -m 700 "$dir"
  if ! (umask 077; printf '%s' "$NAMES" | base64 -d > "$dir/list") 2>/dev/null; then
    echo "::error title=public-text::the private names list secret is not base64, so the names were not read"
    exit 1
  fi
  echo "public-text: the private names list is on this run"
  names=(--names-list "$dir/list")
fi

# check.mjs holds the text of the whole diff and of every commit's patch at once, so node gets a heap limit of
# 9 GiB in place of its default, 4 GiB on the runner. The runner of a public repository has 16 GB, and what node
# holds outside its heap, gitleaks and the system need the rest. A check that needs more dies, and the step is red.
TMPDIR="$work" node --max-old-space-size=9216 "$here/check.mjs" --patterns "$here/patterns.json" --repo pr --gitleaks "$RUNNER_TEMP/gitleaks/gitleaks" --exceptions "$here/exceptions.json" ${names[@]+"${names[@]}"}
