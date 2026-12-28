# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# A fuzz target is listed by its own name, and no seed or input of it is.
# shellcheck source=tests/actions/test-counts-names-common.sh
. "$suite_dir/test-counts-names-common.sh"
check() {
  listed "$(ev start a; ev run a FuzzX; ev run a FuzzX/seed#0; ev pass a FuzzX/seed#0
    ev run a FuzzX/771e938e4458e983; ev pass a FuzzX/771e938e4458e983; ev pass a FuzzX; ev pass a)" NAMES=true
  want_exit 0
  want_line 'test darwin pass example.invalid/tc/a FuzzX'
  want_not_says 'FuzzX/'
}
break_file=actions/test-counts/run.sh
break_from='contains("/") | not'
break_to='contains("#") | not'
