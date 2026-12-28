# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# With go-lib/go-tools.shape empty the rules are red and say so: awk alone would read no text and pass any
# workflow. Cut short it is red too, at the first line the text no longer has.
check() {
  local copy=$work/copy
  mkdir -p "$work"
  cp -R "$CI" "$copy"
  : >"$copy/go-lib/go-tools.shape"
  CI=$copy run go-lib/rules.sh "WORKFLOW=$copy/.github/workflows/go-tools.yml"
  want_exit 1
  want_says 'rules: go-lib/go-tools.shape is missing, not readable or empty, so nothing holds '
  head -5 "$CI/go-lib/go-tools.shape" >"$copy/go-lib/go-tools.shape"
  CI=$copy run go-lib/rules.sh "WORKFLOW=$copy/.github/workflows/go-tools.yml"
  want_exit 1
  want_says 'go-tools.yml is not its one shape: want nothing more'
}
break_file=go-lib/rules.sh
break_from='[ -r "$shape" ] && [ -s "$shape" ] ||'
break_to='true ||'
