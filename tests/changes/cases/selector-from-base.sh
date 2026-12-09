# shellcheck shell=bash disable=SC2016,SC2034
# (A case is sourced by tests/changes/lib.sh; its break strings are run.sh text, taken literally.)
# The selector is the base commit's (rule 7): a pull request that rewrites it is judged by the old one.
# The base's selector adds app/web; the head's would add nothing.
prepare() { printf 'echo example.com/tree/app/web\n' >cli/select.sh; }
change() { printf 'echo example.com/tree/cli\n' >cli/select.sh; }
settings() { export INPUT_SELECT_COMMAND='bash cli/select.sh'; }
check() {
	want full false
	want_set pkgs "./cli ./app/web"
}
break_from='				cd "$work/base"'
break_to='				cd "$head_dir"'
