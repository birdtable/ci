# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# make-lib's settings: a row's targets, runner, timeout and paths are checked before any job runs, and a
# setting that would run something other than a make target on a GitHub-hosted runner for 10 minutes at
# most is refused, naming it. The rows' paths become changes' whole-tree checks, and osv-lockfiles
# OSV-Scanner's arguments.

# want_heredoc <name> <value>: the multi-line output <name>, as written to GITHUB_OUTPUT, which got does
# not read.
want_heredoc() {
  local have
  have=$(awk -v k="$1" '$0 ~ "^" k "<<" { d = substr($0, length(k) + 3); on = 1; next } on && $0 == d { exit } on' "$out_dir/output")
  [ "$have" = "$2" ] || fail "$1: want '$2', got '$have'"
}
check() {
  run make-lib/settings.sh \
    'TARGETS=[{"target":"tsan","runner":"macos-26"},{"target":["test","coverage","lint"],"timeout":9,"paths":["README.md","docs/images/**"]}]' \
    $'OSV_LOCKFILES=Package.resolved\nsub/go.sum'
  want_exit 0
  want_heredoc target-paths $'target-2 README.md\ntarget-2 docs/images/**'
  want_heredoc osv-args $'--lockfile=Package.resolved\n--lockfile=sub/go.sum'
  # Each check's name is one the changes action takes, by the action's own pattern.
  local re
  re=$(grep -m1 "^check_name_re=" "$root/actions/changes/run.sh" | cut -d"'" -f2)
  [ -n "$re" ] || fail "actions/changes/run.sh holds no check_name_re"
  [[ target-2 =~ $re ]] || fail "the changes action refuses the check name target-2 ($re)"

  run make-lib/settings.sh
  want_exit 0
  want_heredoc target-paths ''
  want_heredoc osv-args $'--recursive\n./'

  run make-lib/settings.sh 'TARGETS=[{"target":"test","timeout":11}]'
  want_exit 1
  want_says 'targets holds a timeout that is not a whole number of minutes from 1 to 10'

  run make-lib/settings.sh 'TARGETS=[{"target":"test","timeout":2.5}]'
  want_exit 1
  want_says 'targets holds a timeout that is not a whole number of minutes from 1 to 10'

  run make-lib/settings.sh 'TARGETS=[{"target":"test","runner":"self-hosted"}]'
  want_exit 1
  want_says 'targets names a runner that is not a GitHub-hosted label'

  # A name with a space is two targets to make; one with a leading - is an option, one with = a variable.
  local t
  for t in '"test coverage"' '"-j99"' '"CC=evil"' '["test", "--eval=x"]' '[]'; do
    run make-lib/settings.sh "TARGETS=[{\"target\":$t}]"
    want_exit 1
    want_says 'refused: targets'
  done

  run make-lib/settings.sh 'TARGETS=[{"target":"test","shell":"bash"}]'
  want_exit 1
  want_says 'targets is not a JSON list of'

  run make-lib/settings.sh 'TARGETS=[{"target":"test"},{"target":["test"]}]'
  want_exit 1
  want_says 'targets names the same targets twice on one runner'

  run make-lib/settings.sh 'TARGETS=[{"target":"test","paths":["a b"]}]'
  want_exit 1
  want_says 'targets holds paths that are not a list of globs without spaces'

  run make-lib/settings.sh TOOLCHAIN=swift-version-file
  want_exit 1
  want_says "toolchain is 'swift-version-file', and make-lib installs no toolchain yet"

  run make-lib/settings.sh MACOS_MAX_PARALLEL=0
  want_exit 1
  want_says "macos-max-parallel is '0', which is not a whole number of 1 or more"

  for t in /etc/passwd ../go.sum -rf a//b ./go.sum 'a b'; do
    run make-lib/settings.sh "OSV_LOCKFILES=$t"
    want_exit 1
    want_says "refused: osv-lockfiles holds '$t'"
  done
}
break_file=make-lib/lib.sh
break_from='. >= 1 and . <= 10)'
break_to='. >= 1)'
