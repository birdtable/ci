# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# fuzz.sh in a public run: with no forms to show lines by, it is red before go test runs, since an empty
# pattern matches every line. The case's bash start file has a printf that prints nothing for the forms.
# shellcheck source=tests/nightly/fuzz-common.sh
. "$suite_dir/fuzz-common.sh"
check() {
  targets ': >"${0%/*}/ran"; echo "$word"; exit 1' FuzzOne
  printf '%s\n' 'printf() { case $1 in "^("*) ;; *) builtin printf "$@" ;; esac; }' >"$stub/start"
  fuzz VISIBILITY=public "BASH_ENV=$stub/start"
  want_exit 1
  want_no_word
  want_line '::error title=go-lib::fuzz: no forms'
  [ ! -e "$stub/ran" ] || fail 'go test ran: want fuzz.sh to stop before it'
}
break_file=go-lib/fuzz.sh
break_from='[ -n "$shown" ] || red "fuzz: no forms"'
break_to='[ -n "$shown" ] || true'
