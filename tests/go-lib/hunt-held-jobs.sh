# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# The three hunt jobs tell the test step the repository's visibility, on the step, and test-counts that it
# is a hunt; no job says so at its own level, and no other job of any workflow says either.
check() {
  local got want='' f j
  got=$(cd "$CI/.github/workflows" && awk '/^  [a-z][a-zA-Z0-9_-]*:$/ { job = $1 }
    /HUNT_VISIBILITY|^          (hunt: true|task-events:)/ { print FILENAME, job, $0 }' ./*.yml | grep -v ' #')
  for f in go-flake-hunt.yml:hunt: go-flake-hunt.yml:hunt-macos: go-lib.yml:hunt:; do
    j=./${f%%:*}' '${f#*:}
    want+="$j           HUNT_VISIBILITY: \${{ github.event.repository.visibility }}
$j           hunt: true
$j           task-events: \${{ inputs.task != '' }}
"
  done
  [ "$got" = "${want%$'\n'}" ] || fail "want the step's line and the two inputs in the three hunt jobs alone"
}
break_file=.github/workflows/go-flake-hunt.yml
break_from='hunt-by-os).macos }}'
break_to='hunt-by-os).macos }}
    env:
      HUNT_VISIBILITY: at-the-job'
