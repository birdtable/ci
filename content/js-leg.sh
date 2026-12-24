#!/usr/bin/env bash
# content/js-leg.sh: one leg of content.yml's js setting, run in the job on the caller's checkout at the
# commit under test (docs/content.md, "js"):
#
#   vitest      npm ci, then vitest over the files related to the change: --changed <base>, or every test
#               when the setting says "whole", changes ran everything (FULL true) or the run names no base
#   storybook   npm ci, then the command of the setting (npm run build-storybook): the job exists only
#               when a shared part the setting names changed. With playwright true, Chromium's system
#               packages (actions/playwright-system-packages) and then its headless shell are installed
#               first (the browsers are cached by the job)
#   node-test   node --test in the directory; npm ci first when it holds a package-lock.json
#   static      npm ci, then the command of the named static check (Biome, tsc, knip, npm audit, a licence
#               check): the caller's own command
#
# In (environment): LEG, DIR (a path from the repository's root), COMMAND (storybook's or static's; vitest's
# "whole"), PLAYWRIGHT (true or false), NAME (the job's name, for its summary), BASE (the commit the change is
# read against, empty for none), FULL (changes' full). The npm cache, ~/.npm, is restored by the job before
# this runs and saved by it on main alone. Red on a leg it does not know, or a directory without what it needs.
# The minutes the leg took are written to the job summary, passed or not.
set -euo pipefail
# shellcheck source=go-lib/lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../go-lib/lib.sh"
packages=$(cd "$(dirname "${BASH_SOURCE[0]}")/../actions/playwright-system-packages" && pwd)/install.sh

start=$SECONDS
summary() {
  local status s
  status=$?
  s=$((SECONDS - start))
  [ -z "${GITHUB_STEP_SUMMARY:-}" ] ||
    printf 'js %s: %d min %02d s of runner time, %s\n' "${NAME:-${LEG:-?}}" $((s / 60)) $((s % 60)) "$([ "$status" = 0 ] && echo passed || echo failed)" >>"$GITHUB_STEP_SUMMARY"
}
trap summary EXIT

case ${LEG:-} in vitest | storybook | node-test | static) ;; *) red "content: js: no leg '${LEG:-}'" ;; esac
[ -d "${DIR:-}" ] && [ ! -L "$DIR" ] || red "content: js $LEG: ${DIR:-}, is not a directory of the repository"
cd "$DIR"

install() {
  [ -f package.json ] && [ -f package-lock.json ] ||
    red "content: js $LEG: $DIR holds no package.json and package-lock.json: npm ci installs from the lockfile alone"
  npm ci --no-audit --no-fund
}

case $LEG in
vitest)
  install
  args=(run --passWithNoTests)
  if [ "${COMMAND:-}" != whole ] && [ "${FULL:-}" != true ] && [ -n "${BASE:-}" ]; then
    echo "content: js vitest: the tests related to the change since $BASE"
    args+=(--changed "$BASE")
  else
    echo "content: js vitest: every test (the setting says whole, a full run, or no base commit)"
  fi
  npx --no-install vitest "${args[@]}"
  ;;
storybook)
  install
  [ -n "${COMMAND:-}" ] || red "content: js storybook: no command"
  if [ "${PLAYWRIGHT:-}" = true ]; then
    # The system packages first, two tries each cut by the clock, then the browser in a call of its own,
    # cut too where the runner has timeout (a macOS runner has none of its own).
    DIR=. BROWSERS=chromium bash "$packages"
    limit=()
    ! command -v timeout >/dev/null || limit=(timeout --kill-after=10 120)
    ${limit[@]+"${limit[@]}"} npx --no-install playwright install --only-shell chromium || {
      status=$?
      [ "$status" != 124 ] && [ "$status" != 137 ] || echo "::error title=content::js storybook: the browser download was cut after 120 s"
      exit "$status"
    }
  fi
  bash -c "$COMMAND"
  ;;
node-test)
  [ ! -f package-lock.json ] || install
  node --test
  ;;
static)
  install
  [ -n "${COMMAND:-}" ] || red "content: js static: no command"
  bash -c "$COMMAND"
  ;;
esac
