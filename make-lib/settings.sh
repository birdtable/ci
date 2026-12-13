#!/usr/bin/env bash
# make-lib/settings.sh: make-lib.yml's settings, refused before any job runs, and what the jobs read of
# them. Its page: docs/make-lib.md.
#
# In (environment): TARGETS (the targets setting), TOOLCHAIN (the toolchain setting; empty for none),
# OSV_LOCKFILES (newline-separated paths; empty to scan the whole tree), MACOS_MAX_PARALLEL.
# Out ($GITHUB_OUTPUT, stdout when unset): target-paths, the lines "target-<n> <glob>" that the changes
# action reads as whole-tree checks, and osv-args, OSV-Scanner's arguments one a line. Red on a setting
# it refuses, naming it.
set -euo pipefail
# shellcheck source=make-lib/lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

why=$(make_rows_refusal "${TARGETS:-[]}") || red "refused: $why"

# toolchain: nothing is installed, and the record step names what the runner has. A setup kind
# (swift-version-file, the first named) is not taken yet: docs/make-lib.md, "toolchain".
TOOLCHAIN=${TOOLCHAIN:-} OSV_LOCKFILES=${OSV_LOCKFILES:-}
[ -z "${TOOLCHAIN//[[:space:]]/}" ] ||
  red "refused: toolchain is '$TOOLCHAIN', and make-lib installs no toolchain yet: leave it empty, and the runner's own toolchain is recorded and used"

[[ ${MACOS_MAX_PARALLEL:-2} =~ ^[1-9][0-9]*$ ]] ||
  red "refused: macos-max-parallel is '${MACOS_MAX_PARALLEL:-}', which is not a whole number of 1 or more"

# osv-lockfiles: each a path inside the repository, written from its root as [A-Za-z0-9._/-]+, not
# absolute, with no . or .. part and no leading -; OSV-Scanner reads each as a lockfile.
args=$'--recursive\n./'
if [ -n "${OSV_LOCKFILES//[[:space:]]/}" ]; then
  args=
  while IFS= read -r p; do
    p=${p%$'\r'}
    [ -n "${p//[[:space:]]/}" ] || continue
    [[ $p =~ ^[A-Za-z0-9._/-]+$ && $p != /* && $p != -* ]] ||
      red "refused: osv-lockfiles holds '$p', which is not a path from the repository's root of [A-Za-z0-9._/-]"
    IFS=/ read -ra parts <<<"$p"
    for part in "${parts[@]}"; do
      case $part in '' | . | ..) red "refused: osv-lockfiles holds '$p', which has an empty, . or .. part" ;; esac
    done
    args+="--lockfile=$p"$'\n'
  done <<<"$OSV_LOCKFILES"
  args=${args%$'\n'}
fi

lines=$(make_rows "${TARGETS:-[]}" | jq -r '[.[] | .check as $c | .paths[] | "\($c) \(.)"] | .[]' | tr -d '\r')
{
  [ -z "$lines" ] || printf 'target-paths<<TARGET_PATHS\n%s\nTARGET_PATHS\n' "$lines"
  printf 'osv-args<<OSV_ARGS\n%s\nOSV_ARGS\n' "$args"
} >>"${GITHUB_OUTPUT:-/dev/stdout}"
echo "make-lib: $(make_rows "${TARGETS:-[]}" | jq -r 'length') target row(s); osv-scanner $(tr '\n' ' ' <<<"$args")"
