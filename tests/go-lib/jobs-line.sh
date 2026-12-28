# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# Each workflow file has exactly one line that is `jobs:` and nothing more: the workflows as they are keep it, and a
# copy of content.yml with that line written another way, twice or not at all is red, naming the file.
spelled() { # $1 the form, $2 what stands in place of the jobs: line, $3 the plain lines it then has
  mkdir -p "$work/line"
  cp "$CI/.github/workflows/go-lib.yml" "$work/line/"
  TO=$2 perl -ne 'if (/^jobs:$/) { $n++; $_ = "$ENV{TO}\n" } print; END { die "no jobs: line\n" unless $n }' \
    "$CI/.github/workflows/content.yml" >"$work/line/content.yml" || fail "content.yml has no jobs: line"
  run go-lib/rules.sh WORKFLOW=line/go-lib.yml
  want_exit 1
  grep -qF "rules: line/content.yml: $3 lines are 'jobs:' and nothing more, want one" "$out_dir/log" || {
    fail "$1: want the file named, with $3 plain jobs: lines"
    log_lines
  }
}
check() {
  run go-lib/rules.sh "WORKFLOW=$CI/.github/workflows/go-lib.yml"
  want_exit 0
  spelled "a quoted key" '"jobs":' 0
  spelled "a space before the colon" 'jobs :' 0
  spelled "braces on one line" 'jobs: {a_b: {runs-on: x}}' 0
  spelled "a comment after it" 'jobs: # the jobs' 0
  spelled "a space after the colon" 'jobs: ' 0
  spelled "no such line" '# jobs' 0
  spelled "two of them" $'jobs:\njobs:' 2
}
break_file=go-lib/rules.sh
break_from='[ "$n" = 1 ] || { echo'
break_to='true || { echo'
