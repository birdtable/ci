# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# Every job after changes says !cancelled(): changes follows modules, which a default call skips, and the
# implicit success() of a later job is false while an ancestor was skipped. go-lib.yml as it is keeps that;
# a copy with !cancelled() taken out of the unit job's guard is red.
check() {
  run go-lib/rules.sh "WORKFLOW=$CI/.github/workflows/go-lib.yml"
  want_exit 0
  mkdir -p "$work/guard"
  cp "$CI/.github/workflows/go-lib.yml" "$work/guard/"
  perl -0777 -pi -e 's/(\n    if: \$\{\{ )!cancelled\(\) && (needs\.changes\.result == .success. && fromJSON\(needs\.changes\.outputs\.run\)\.unit \}\})/$1$2/ or die "no unit guard\n"' "$work/guard/go-lib.yml" ||
    fail "mutate: go-lib.yml has no unit guard with !cancelled()"
  run go-lib/rules.sh "WORKFLOW=guard/go-lib.yml"
  want_exit 1
  want_says 'job unit: if: is not'
}
break_file=go-lib/rules.sh
break_from='if (profile == "go-lib" && j != "parts") want = "${{ !cancelled() && " want " }}"'
break_to='if (0) want = want'
