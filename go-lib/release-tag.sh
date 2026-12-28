#!/usr/bin/env bash
# release-tag: go-release-proof.yml's tag input, read on the remote. A release-proof run given a tag
# (its form was refused by release-plan.sh) wants it to be the tag of the commit the run proves: it
# asks GitHub for the tag's commit and is red unless that is SHA, so a task that is given VERSION=<tag>
# never runs for another commit. No tag, nothing to read. Its page: docs/go-release-proof.md.
#
# In (environment): TAG (empty, or vX.Y.Z or vX.Y.Z-rc.N, with a module's folder before it or none), SHA (the commit the run proves), REPO,
# GH_TOKEN. Out: nothing; exit 1 on a tag that is missing or names another commit.
set -uo pipefail
# shellcheck source=go-lib/lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

refuse() { red "go-release-proof: refused: $*"; }

[ -n "${TAG:-}" ] || exit 0
at=$(gh api "repos/$REPO/commits/refs/tags/$TAG" --jq .sha 2>&1) || refuse "GitHub names no commit for the tag $TAG in $REPO: $at"
[[ $at =~ ^[0-9a-f]{40}$ ]] || refuse "GitHub names no commit for the tag $TAG: '$at'"
[ "$at" = "$SHA" ] || refuse "the tag $TAG is at $at, not at the tag-sha $SHA"
echo "release-tag: $TAG is at $SHA"
