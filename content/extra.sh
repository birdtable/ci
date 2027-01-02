#!/usr/bin/env bash
# content/extra.sh: content.yml's extra-checks setting, refused before any job runs, and the globs of
# the entries that name paths. The setting is go-lib's (docs/go-lib.md, "extra-checks"), read by the
# same function, but a content run has one system, ubuntu-latest, and an entry may name an artifact it hands out
# or takes, which content/artifact.sh reads, with validate's pair. An entry's timeout is at most 10 minutes,
# and 60 in a run started by hand (workflow_dispatch), which keeps no pull request waiting.
#
# In (environment): EXTRA_CHECKS (the setting; empty or [] for none), EVENT_NAME (the run's event),
# VALIDATE_ARTIFACT and VALIDATE_ARTIFACT_NAME (validate's folder and its artifact's name; empty for none).
# Out ($GITHUB_OUTPUT, stdout when unset): extra-paths, the lines "extra-check:<task> <glob>" that the
# changes action reads as whole-tree checks. Red on a setting it refuses, naming it.
set -euo pipefail
# shellcheck source=go-lib/lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../go-lib/lib.sh"
# shellcheck source=content/artifact.sh
. "$(dirname "${BASH_SOURCE[0]}")/artifact.sh"

[ -n "${EXTRA_CHECKS:-}" ] || EXTRA_CHECKS='[]'
less=$(artifact_less "$EXTRA_CHECKS")
most=10
[ "${EVENT_NAME:-}" != workflow_dispatch ] || most=60
why=$(extra_checks_refusal "$less" '["ubuntu-latest"]' 'content.yml (ubuntu-latest alone)' toolchain "$most") ||
  red "content: refused: $why"
why=$(validate_artifact_refusal "${VALIDATE_ARTIFACT:-}" "${VALIDATE_ARTIFACT_NAME:-}") || red "content: refused: $why"
why=$(artifact_refusal "$EXTRA_CHECKS" "${VALIDATE_ARTIFACT_NAME:-}") || red "content: refused: $why"
lines=$(extra_checks "$less" |
  jq -r '[.[] | .task as $t | .paths[] | "extra-check:\($t) \(.)"] | unique | .[]' | tr -d '\r')
[ -z "$lines" ] || printf 'extra-paths<<EXTRA_PATHS\n%s\nEXTRA_PATHS\n' "$lines" >>"${GITHUB_OUTPUT:-/dev/stdout}"

# tools-file: the repository's one file of tool versions, in place of an entry's toolchain files. A path
# from the repository's root as the toolchain files are, and not with go-version-file or node-version-file
# (the file's keys are read in the job, content/toolchain.sh).
if [ -n "${TOOLS_FILE:-}" ]; then
  tools_ok=false
  if [[ $TOOLS_FILE =~ ^[A-Za-z0-9._/-]+$ && $TOOLS_FILE != /* && $TOOLS_FILE != -* ]]; then
    case /$TOOLS_FILE/ in */./* | */../* | *//*) ;; *) tools_ok=true ;; esac
  fi
  $tools_ok ||
    red "content: refused: tools-file, $TOOLS_FILE, is not a path from the repository's root of [A-Za-z0-9._/-], with no . or .. part"
  jq -e '[.[] | objects | select(has("go-version-file") or has("node-version-file"))] == []' <<<"${EXTRA_CHECKS:-[]}" >/dev/null ||
    red "content: refused: tools-file is set, and extra-checks holds go-version-file or node-version-file: name the versions one way"
fi
