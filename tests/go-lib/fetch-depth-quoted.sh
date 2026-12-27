# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# The rules on a job's checkout see a uses: in quotes: a copy of go-lib.yml with one checkout of the caller in
# quotes keeps the fetch-depth rule, and is red once that checkout's fetch-depth setting is out.
check() {
  local q
  for q in "'" '"'; do
    mkdir -p "$work/quoted"
    Q=$q perl -0777 -pe 's/uses: (actions\/checkout@[0-9a-f]+)([^\n]*\n(?:(?!      - )[^\n]*\n)*?[ ]+fetch-depth: \$\{\{ inputs\.fetch-depth \}\}\n)/uses: $ENV{Q}$1$ENV{Q}$2/ or die "no checkout\n"' \
      "$CI/.github/workflows/go-lib.yml" >"$work/quoted/go-lib.yml" || fail "quoted: go-lib.yml has no checkout with the fetch-depth setting"
    run go-lib/rules.sh "WORKFLOW=quoted/go-lib.yml"
    want_not_says 'checks the caller out without fetch-depth: 0 or the fetch-depth setting'
    perl -0777 -pi -e 's/(uses: ["\x27]actions\/checkout@[^\n]*\n(?:(?!      - )[^\n]*\n)*?)[ ]+fetch-depth: [^\n]*\n/$1/ or die "no fetch-depth line\n"' \
      "$work/quoted/go-lib.yml" || fail "mutate: the quoted checkout has no fetch-depth setting"
    run go-lib/rules.sh "WORKFLOW=quoted/go-lib.yml"
    want_exit 1
    want_says 'checks the caller out without fetch-depth: 0 or the fetch-depth setting'
  done
}
break_file=go-lib/rules.sh
break_from='if (code ~ /uses:[ \t]*["\047]?actions\/checkout@/) costep = NR'
break_to='if (code ~ /uses:[ \t]*actions\/checkout@/) costep = NR'
