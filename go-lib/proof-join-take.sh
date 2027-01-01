#!/usr/bin/env bash
# proof-join-take: downloads the archive of each artifact go-lib/proof-join-run.sh chose, by its id, and holds it to the
# sha256 GitHub recorded when it was uploaded. This step holds the token, so it opens no archive:
# go-lib/proof-join-unpack.sh does, in the step after it, which has none. Its page: docs/proof-join.md.
#
# In (environment): REPO (owner/name), STATE (the folder with proof-run.json), GH_TOKEN (reads actions).
# Out: $STATE/archives/<artifact>.zip, each the archive GitHub recorded, or exit 1.
set -uo pipefail
here=$(dirname "${BASH_SOURCE[0]}")
# shellcheck source=go-lib/proof-join-lib.sh
. "$here/proof-join-lib.sh"
# shellcheck source=go-lib/tree-runs.sh
. "$here/tree-runs.sh"

[[ ${REPO:-} =~ ^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$ ]] || refuse "the repository is not owner/name"
list=$(chosen '.artifact, .id, .digest') || refuse "there is no list of artifacts to take"
mkdir "$STATE/archives" || refuse "could not make a folder for the archives"

n=0
while IFS=$'\t' read -r artifact id digest; do
  zip=$STATE/archives/$artifact.zip
  # Cut one byte past the limit while it is written, whatever size GitHub gave.
  ask "repos/$REPO/actions/artifacts/$id/zip" | head -c $((max_archive + 1)) >"$zip"
  ends=("${PIPESTATUS[@]}")
  size=$(($(wc -c <"$zip")))
  [ "$size" -le "$max_archive" ] || refuse "the archive of $artifact is over the limit of $max_archive bytes"
  [ "${ends[0]}" = 0 ] || refuse "could not download the artifact $artifact, $id, which takes actions: read: $(asked)"
  [ "${ends[1]}" = 0 ] || refuse "could not write the archive of $artifact"
  got=$(sha256_of "$zip")
  [ "sha256:$got" = "$digest" ] || refuse "the archive of $artifact has the sha256 $got, and GitHub recorded $digest"
  say "$artifact, artifact $id: $size bytes, sha256 $got, as recorded"
  n=$((n + 1))
done <<<"$list"
say "$n archives taken"
