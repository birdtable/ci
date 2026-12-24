#!/usr/bin/env bash
# proof: names the tree a whole-tree run proved, as the call's proof-tree output. It uploads nothing:
# the caller's required job does, through the verdict action's proof: true, once every job it needs
# is green (SPEC §8). Its page: docs/go-lib.md, "Outputs".
#
# A tree is named only when gate is green, changes answered everything (full), the run is no hunt,
# and the run is a proof source: a push, the nightly, a dispatch or a merge-queue run, a batch (a pull
# request from the caller's own repository whose branch matches batch-branch, SPEC §8), or a pull
# request labelled ci:full when proof-from-label is true. Any other pull request run proves nothing,
# whole tree or not: its head is not a tree main holds unless it merges as it is. A fork's branch is
# never a batch, whatever its name: whoever opens the fork chooses the name.
#
# go-nightly.yml's proof also passes MOVED: a night over an unmoved main ran the vulnerability scan
# alone and tested nothing, so it names no tree, though gate is green and changes answered everything.
#
# A green whole-tree run with no macOS runner whose legs gate reads names no tree either, unless the
# caller's macos is never, the one value that says macOS is no part of the proof: nothing that reads the
# artifact asks which systems ran. An Intel macOS runner does not count, as its legs are report-only
# (os-report, which gate does not need). The run stays green. go-nightly.yml has no macos input and
# passes always.
#
# In (environment): GATE, FULL, HUNT, MOVED (true unless go-nightly.yml says false),
# TARGET_REPOSITORY, EVENT (github.event_name), LABELS (JSON list of the pull request's label names),
# PROOF_FROM_LABEL, BATCH_BRANCH (go-lib's batch-branch), HEAD_REF (the pull request's branch),
# HEAD_REPOSITORY (the repository its branch is in), REPOSITORY (github.repository),
# TREE (git rev-parse HEAD^{tree} of the tested commit).
# MACOS (the caller's macos input), OS (changes' os output: the JSON list of the run's runners).
# Out: proof-tree=<tree> or proof-tree= to $GITHUB_OUTPUT, and one line saying why.
set -uo pipefail
set -f # no pathname expansion: batch-branch's globs are data, and this runs in the caller's tree
# shellcheck source=go-lib/lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

# batch_glob_re prints one glob of batch-branch as an anchored regex, read as actions/changes/run.sh's
# glob_re reads it (* and ? stop at /, ** does not), so a branch proof calls a batch is one that changes
# ran whole.
batch_glob_re() {
  local g=$1 re='' i c
  for ((i = 0; i < ${#g}; i++)); do
    c=${g:i:1}
    case $c in
    '*')
      if [ "${g:i+1:1}" = '*' ]; then
        re="$re.*"
        i=$((i + 1))
      else
        re="${re}[^/]*"
      fi
      ;;
    '?') re="${re}[^/]" ;;
    [.+\(\)\|^\$\{\}\[\]\\]) re="$re\\$c" ;;
    *) re="$re$c" ;;
    esac
  done
  printf '^%s$' "$re"
}

# is_batch: the pull request is from this repository, not a fork, and its branch matches batch-branch.
is_batch() {
  local g
  [ -n "${BATCH_BRANCH:-}" ] && [ -n "${HEAD_REF:-}" ] && [ -n "${REPOSITORY:-}" ] || return 1
  [ "${HEAD_REPOSITORY:-}" = "$REPOSITORY" ] || return 1
  for g in $BATCH_BRANCH; do
    [[ $HEAD_REF =~ $(batch_glob_re "$g") ]] && return 0
  done
  return 1
}

none() {
  out proof-tree ''
  echo "proof: no tree: $*"
  exit 0
}

# prove names the tree, given that the run held a macOS runner that gate reads or the caller says
# macos: never. A list that cannot be read names none. Only a pull request has labels, and under
# macos: label ci:os adds macos-latest, so no other run is told to add it.
prove() {
  local list r mac=false why hint=''
  if [ "${MACOS:-}" != never ]; then
    list=$(jq -r 'if type == "array" and all(.[]; type == "string") then .[] else error("shape") end' \
      <<<"${OS:-}" 2>/dev/null) || list=''
    [ -n "$list" ] || none "the run's list of systems is empty, missing or not a JSON list of runners, so whether macOS ran is unknown"
    why="the run left macOS out, and only macos: never says the library is not tested there"
    while IFS= read -r r; do
      if is_intel_macos "$r"; then
        why="the run's only macOS runners are Intel ones, whose legs are report-only: gate does not read them"
      elif is_macos "$r"; then
        mac=true
      fi
    done <<<"$list"
    case ${EVENT:-}:${MACOS:-} in
    pull_request:label | pull_request_target:label) hint='; the ci:os label adds macos-latest, read at the next push or after draft and ready' ;;
    esac
    [ "$mac" = true ] || none "$why$hint"
  fi
  out proof-tree "$TREE"
  echo "proof: tree $TREE, $*"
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
  # tree-proof takes only a pull_request run as a batch, so a pull_request_target run never is one.
  if [ "$EVENT" = pull_request ] && is_batch; then
    prove "a green whole-tree batch"
  fi
  labelled=$(jq -r 'if type == "array" then (index("ci:full") != null) else false end' <<<"${LABELS:-[]}" 2>/dev/null)
  [ "$labelled" = true ] || none "a pull request run proves nothing unless it is labelled ci:full"
  [ "${PROOF_FROM_LABEL:-false}" = true ] || none "a ci:full run proves nothing unless proof-from-label is true"
  ;;
'') none "no event" ;;
esac
prove "a green whole-tree run of $EVENT"
