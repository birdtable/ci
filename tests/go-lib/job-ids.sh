# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# Each job's id is plain: the workflows as they are keep it, and a copy of content.yml whose first job has its id
# written in any other way is red, naming the file and the line. Comments and blank lines between jobs are let by.
planted() { # $1 what stands in place of the first job's line; ID is its id. Sets at, the line.
  local wf=$CI/.github/workflows/content.yml
  mkdir -p "$work/ids"
  cp "$CI/.github/workflows/go-lib.yml" "$work/ids/"
  at=$(awk '/^jobs:/ { j = 1; next } j && /^  [a-z][a-z0-9-]*:$/ { print NR; exit }' "$wf")
  AT=$at TO=$1 perl -ne 'if ($. == $ENV{AT}) { my ($id) = /^  ([a-z0-9-]+):$/ or die "no job\n"; my $to = $ENV{TO}; $to =~ s/ID/$id/; $_ = "$to\n" } print' \
    "$wf" >"$work/ids/content.yml" || fail "content.yml has no job"
  run go-lib/rules.sh WORKFLOW=ids/go-lib.yml
}
spelled() { # $1 the form, $2 the line
  planted "$2"
  want_exit 1
  grep -qF "rules: ids/content.yml:$at: a job id that is not plain" "$out_dir/log" || {
    fail "$1: want the job id's line $at named"
    log_lines
  }
}
check() {
  local at
  run go-lib/rules.sh "WORKFLOW=$CI/.github/workflows/go-lib.yml"
  want_exit 0
  spelled "a capital" '  Own-job:'
  spelled "an underscore" '  own_job:'
  spelled "a quoted id" '  "ID":'
  spelled "a comment after the colon" '  ID: # the first'
  spelled "a mapping after the colon" '  ID: {}'
  spelled "a space after the colon" '  ID: '
  spelled "one space before the id" ' ID:'
  spelled "four spaces before the first id" '    ID:'
  planted $'\n# a comment at the margin\n  # one at the id\n  ID:'
  want_not_says 'a job id that is not plain'
}
break_file=go-lib/rules.sh
break_from='$0 !~ /^  [a-z][a-z0-9-]*:$/ {'
break_to='$0 !~ /^ *["\047]?[A-Za-z_][A-Za-z0-9_-]*["\047]?:/ {'
