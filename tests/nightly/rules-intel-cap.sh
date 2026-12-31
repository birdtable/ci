# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# The workflow rules hold os-report, the Intel legs, to one Mac at a time, whatever macos-max-parallel says.
check() {
  run go-lib/rules.sh "WORKFLOW=$CI/.github/workflows/go-nightly.yml"
  want_exit 0
  perl -0777 -pe 's/(\n  os-report:\n.*?\n      max-parallel:) 1\n/$1 \${{ fromJSON(needs.changes.outputs.max-parallel) }}\n/s or die "no cap\n"' \
    "$CI/.github/workflows/go-nightly.yml" >"$work/cap.yml" || fail 'mutate: os-report has no cap of 1'
  run go-lib/rules.sh "WORKFLOW=$work/cap.yml" PROFILE=go-nightly
  want_exit 1
  want_says 'job os-report: strategy.max-parallel is not 1, one Intel Mac at a time'
}
break_file=go-lib/rules.sh
break_from='if (mp[j] != "      max-parallel: 1") '
break_to='if (0) '
