# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# Each step that uses test-counts gives it names, false where another repository is tested: a copy of go-lib.yml,
# go-nightly.yml or go-flake-hunt.yml with the first such line gone, or always true, is red, naming the job.
check() {
  local w j to
  while read -r w j; do
    for to in '' '\n          names: true'; do
      mkdir -p "$work/$w"
      cp "$CI/.github/workflows/$w.yml" "$work/$w/"
      TO=$(printf '%b' "$to") perl -0777 -pi -e 's/\n {10}names: \$\{\{ inputs\.target-repository == \x27\x27 \}\}(?=\n)/$ENV{TO}/ or die "no such line\n"' "$work/$w/$w.yml" ||
        fail "mutate: $w.yml has no names line"
      run go-lib/rules.sh "WORKFLOW=$w/$w.yml"
      want_exit 1
      want_says "job $j: its test-counts step does not have names: "
    done
  done <<<'go-lib unit
go-nightly unit
go-flake-hunt hunt'
}
break_file=go-lib/rules.sh
break_from='/actions\/test-counts[ \t]*\n/ &&'
break_to='/actions\/test-counts[ \t]*\n/ && 0 &&'
