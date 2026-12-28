# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# Without go-lib/go-tools.shape, the text go-lib/rules.sh holds go-tools.yml to, the rules are red and say so.
check() {
  local copy=$work/copy
  mkdir -p "$work"
  cp -R "$CI" "$copy"
  rm "$copy/go-lib/go-tools.shape"
  CI=$copy run go-lib/rules.sh "WORKFLOW=$copy/.github/workflows/go-tools.yml"
  want_exit 1
  want_says 'rules: go-lib/go-tools.shape is missing, not readable or empty, so nothing holds '
}
break_file=go-lib/rules.sh
break_from='[ -r "$shape" ] && [ -s "$shape" ] ||'
break_to='true ||'
