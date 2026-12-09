# shellcheck shell=bash disable=SC2016,SC2034
# (A case is sourced by tests/changes/lib.sh; its break strings are run.sh text, taken literally.)
# The selector reads the head through CI_HEAD_DIR, CI_BASE, CI_HEAD and CI_CHANGED.
prepare() {
	cat >cli/select.sh <<'SH'
set -eu
[ -f "$CI_HEAD_DIR/cli/new.txt" ] || exit 3
[ "$(git -C "$CI_HEAD_DIR" rev-parse HEAD)" = "$CI_HEAD" ] || exit 4
git -C "$CI_HEAD_DIR" cat-file -e "$CI_BASE^{commit}" || exit 5
tr '\0' '\n' <"$CI_CHANGED" >"$CI_HEAD_DIR/../changed.txt"
echo example.com/tree/app/watch
SH
}
change() { printf 'x\n' >cli/new.txt; }
settings() { export INPUT_SELECT_COMMAND='bash cli/select.sh'; }
check() {
	want_status 0
	want full false
	want_set pkgs "./cli ./app/watch"
}
break_from='				export CI_HEAD_DIR="$head_dir" CI_BASE="$base" CI_HEAD="$head" CI_CHANGED="$work/changed"'
break_to='				export CI_HEAD_DIR="$PWD" CI_BASE="$base" CI_HEAD="$head" CI_CHANGED="$work/changed"'
