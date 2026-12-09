#!/usr/bin/env bash
# proof: names the tree a whole-tree run proved, as the call's proof-tree output. It uploads nothing:
# the caller's required job does, through the verdict action's proof: true, once every job it needs
# is green (SPEC §8). Its page: docs/go-lib.md, "Outputs".
#
# A tree is named only when gate is green, changes answered everything (full), the run is no hunt,
# and the run is a proof source: a push, the nightly, a dispatch or a merge-queue run, or a pull
# request labelled ci:full when proof-from-label is true. Any other pull request run proves nothing,
# whole tree or not: its head is not a tree main holds unless it merges as it is.
#
# go-nightly.yml's proof also passes MOVED: a night over an unmoved main ran the vulnerability scan
# alone and tested nothing, so it names no tree, though gate is green and changes answered everything.
#
# In (environment): GATE, FULL, HUNT, MOVED (true unless go-nightly.yml says false),
# TARGET_REPOSITORY, EVENT (github.event_name), LABELS (JSON list of the pull request's label names),
# PROOF_FROM_LABEL, TREE (git rev-parse HEAD^{tree} of the tested commit).
# Out: proof-tree=<tree> or proof-tree= to $GITHUB_OUTPUT, and one line saying why.
set -uo pipefail
# shellcheck source=go-lib/lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

none() {
  out proof-tree ''
  echo "proof: no tree: $*"
  exit 0
}

[ "${GATE:-}" = success ] || none "gate is ${GATE:-not set}"
[ "${FULL:-false}" = true ] || none "changes answered a selection, not everything"
[ -z "${HUNT:-}" ] || none "a hunt proves nothing"
[ "${MOVED:-true}" = true ] || none "main has not moved: tonight tested nothing"
[ -z "${TARGET_REPOSITORY:-}" ] || none "the canary runs another repository's tree, and proves nothing"
[[ ${TREE:-} =~ ^[0-9a-f]{40}$ ]] || none "the tree id '${TREE:-}' is not 40 hex"
case ${EVENT:-} in
pull_request | pull_request_target)
  labelled=$(jq -r 'if type == "array" then (index("ci:full") != null) else false end' <<<"${LABELS:-[]}" 2>/dev/null)
  [ "$labelled" = true ] || none "a pull request run proves nothing unless it is labelled ci:full"
  [ "${PROOF_FROM_LABEL:-false}" = true ] || none "a ci:full run proves nothing unless proof-from-label is true"
  ;;
'') none "no event" ;;
esac
out proof-tree "$TREE"
echo "proof: tree $TREE, a green whole-tree run of $EVENT"
