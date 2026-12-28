# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# In job gate the step that keeps the API call count is known by its contents, not by its name: a step of that name
# that does anything else is a step after proof like any other, and may not have continue-on-error.
wf=.github/workflows/go-lib.yml
check() {
  run go-lib/rules.sh "WORKFLOW=$CI/$wf"
  want_exit 0
  mkdir -p "$work"
  perl -0777 -ne '/\n  gate:\n/ or exit 1; my ($head, $job) = ($`, $& . $'\'');
    $job =~ s/(      - name: keep the API call count\n        if: always\(\)\n        continue-on-error: true\n)        uses: .*\n        with:\n(?:          .*\n)+/$1        run: .\/more.sh\n/ or exit 1;
    print $head, $job' "$CI/$wf" >"$work/named.yml" || fail "the step that keeps the API call count is not in job gate of $wf"
  run go-lib/rules.sh WORKFLOW=named.yml PROFILE=go-lib
  want_exit 1
  want_says "job gate: a step after proof besides the API call count, with the caller's files in the workspace"
  want_says 'job gate: a step with continue-on-error, so its failure would not be read'
}
break_file=go-lib/rules.sh
break_from='return t == countwant }'
break_to='return has(i, "      - name: keep the API call count") }'
