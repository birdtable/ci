#!/usr/bin/env bash
# content/js-leg.sh: one leg of content.yml's js setting, run in the job on the caller's checkout at the
# commit under test (docs/content.md, "js"):
#
#   vitest      npm ci, then vitest over the files related to the change: --changed <base>, or every test
#               when changes ran everything (FULL true) or the run names no base commit
#   storybook   npm ci, then the command of the setting (npm run build-storybook): the job exists only
#               when a shared part the setting names changed
#   node-test   node --test in the directory; npm ci first when it holds a package-lock.json
#
# In (environment): LEG, DIR (a path from the repository's root), COMMAND (storybook's), BASE (the commit the change is
# read against, empty for none), FULL (changes' full). The npm cache, ~/.npm, is restored by the job before
# this runs and saved by it on main alone. Red on a leg it does not know, or a directory without what it needs.
set -euo pipefail
# shellcheck source=go-lib/lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../go-lib/lib.sh"

case ${LEG:-} in vitest | storybook | node-test) ;; *) red "content: js: no leg '${LEG:-}'" ;; esac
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
  if [ "${FULL:-}" != true ] && [ -n "${BASE:-}" ]; then
    echo "content: js vitest: the tests related to the change since $BASE"
    args+=(--changed "$BASE")
  else
    echo "content: js vitest: every test (full run, or no base commit)"
  fi
  npx --no-install vitest "${args[@]}"
  ;;
storybook)
  install
  [ -n "${COMMAND:-}" ] || red "content: js storybook: no command"
  bash -c "$COMMAND"
  ;;
node-test)
  [ ! -f package-lock.json ] || install
  node --test
  ;;
esac
