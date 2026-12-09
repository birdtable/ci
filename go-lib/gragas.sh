#!/usr/bin/env bash
# gragas: the repository's rule checks, as its .gragas/pin.yaml names them, run once per call by the
# first static job. gragas: advisory lists the findings and the step's red does not fail the job;
# blocking fails it. A repository that pins no gragas has nothing to run: advisory says so and
# passes, blocking is red. Its page: docs/go-lib.md, "Settings" and "Failure messages". The steps
# are go-run's test.yml's: gragas reads its rulebook through the git its settings file names.
#
# In (environment): GRAGAS (advisory or blocking), HOME. Run from the caller's checkout.
# Out: gragas's own lines, and exit 1 when it finds or cannot run.
set -uo pipefail
# shellcheck source=go-lib/lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

if ! gragas=$(tool gragas ''); then
  [ "${GRAGAS:-advisory}" = blocking ] &&
    red "static: gragas: gragas is blocking, and the repository pins no gragas (tools.lock or tools/gragas.mod)"
  echo "static: gragas: the repository pins no gragas, so there is nothing to run"
  exit 0
fi
mkdir -p "$HOME/.config/gragas"
printf 'version: 1\nprograms:\n  git: %s\n' "$(command -v git)" >"$HOME/.config/gragas/settings.yaml"
# shellcheck disable=SC2086 # gragas is a command and its arguments
$gragas fetch --apply || red "static: gragas: gragas fetch failed"
# shellcheck disable=SC2086
$gragas check --plain || red "static: gragas: the findings are above (gragas: ${GRAGAS:-advisory})"
