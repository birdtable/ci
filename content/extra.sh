#!/usr/bin/env bash
# content/extra.sh: content.yml's extra-checks setting, refused before any job runs, and the globs of
# the entries that name paths. The setting is go-lib's (docs/go-lib.md, "extra-checks"), read by the
# same function, but a content run has one system, ubuntu-latest.
#
# In (environment): EXTRA_CHECKS (the setting; empty or [] for none).
# Out ($GITHUB_OUTPUT, stdout when unset): extra-paths, the lines "extra-check:<task> <glob>" that the
# changes action reads as whole-tree checks. Red on a setting it refuses, naming it.
set -euo pipefail
# shellcheck source=go-lib/lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../go-lib/lib.sh"

[ -n "${EXTRA_CHECKS:-}" ] || exit 0
why=$(extra_checks_refusal "$EXTRA_CHECKS" '["ubuntu-latest"]' 'content.yml (ubuntu-latest alone)' toolchain) ||
  red "content: refused: $why"
lines=$(extra_checks "$EXTRA_CHECKS" |
  jq -r '[.[] | .task as $t | .paths[] | "extra-check:\($t) \(.)"] | unique | .[]' | tr -d '\r')
[ -z "$lines" ] || printf 'extra-paths<<EXTRA_PATHS\n%s\nEXTRA_PATHS\n' "$lines" >>"${GITHUB_OUTPUT:-/dev/stdout}"
