# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# A pull request cut before its repository moved onto go-lib gets the new caller and its old tree: a
# file the base has and it lacks says to merge. A head that holds the move and lacks the file is the
# change's own, and keeps the missing-file message.
check() {
  local before moved
  put go.mod 'module example.test/a'
  before=$(commit_work before)
  put .github/workflows/ci.yml 'uses: birdtable/ci/.github/workflows/go-lib.yml@main'
  put .github/ci/domains.txt 'app ...'
  put scripts/prepare.sh 'echo prepared'
  put scripts/leg.sh 'echo leg'
  put tools.lock
  moved=$(commit_work move)

  # The head cut before the move: its tree holds none of them.
  in_work git update-ref HEAD "$before"
  in_work rm .github/ci/domains.txt scripts/prepare.sh scripts/leg.sh tools.lock
  run go-lib/settings.sh "CI_BASE=$moved" BASE_REF=main PREPARE=scripts/prepare.sh
  want_exit 1
  want_says "go-lib: this pull request's tree predates the repository's move (.github/ci/domains.txt is on main, not here): merge main into the branch"
  put .github/ci/domains.txt 'app ...'
  run go-lib/settings.sh "CI_BASE=$moved"
  want_exit 1
  want_says "(tools.lock is on main, not here)"
  put tools.lock
  run go-lib/settings.sh "CI_BASE=$moved" PREPARE=scripts/prepare.sh
  want_exit 1
  want_says "(scripts/prepare.sh is on main, not here): merge main into the branch"
  run go-lib/settings.sh "CI_BASE=$moved" 'LEG_SCRIPT={"windows-latest":"scripts/leg.sh"}'
  want_exit 1
  want_says "(scripts/leg.sh is on main, not here): merge main into the branch"

  # A head that holds the move and deletes the files itself.
  in_work git update-ref HEAD "$moved"
  in_work rm .github/ci/domains.txt tools.lock
  run go-lib/settings.sh "CI_BASE=$moved" PREPARE=scripts/prepare.sh
  want_exit 1
  want_says 'go-lib: refused: prepare script scripts/prepare.sh does not exist'
  want_not_says 'predates'
  run go-lib/settings.sh "CI_BASE=$moved"
  want_exit 0
}
break_file=go-lib/settings.sh
break_from='git merge-base --is-ancestor "$move" HEAD'
break_to='true'
