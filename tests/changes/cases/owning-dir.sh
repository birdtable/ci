# shellcheck shell=bash disable=SC2016,SC2034
# (A case is sourced by tests/changes/lib.sh; its break strings are run.sh text, taken literally.)
# A file no row places counts for its owning directory's package (row 8): shell/conf/fish.yaml has no
# Go file beside it, so its nearest folder with one, shell/, owns it: not the module as a whole.
change() { printf 'more: 1\n' >>shell/conf/fish.yaml; }
check() {
	want full false
	want test true
	want_set pkgs ./shell
}
break_from='		if ! ignored "$d" && has "$go_dirs" "$d"; then owner_kind=pkg; owner_dir=$d; break; fi'
break_to='		if false; then owner_kind=pkg; owner_dir=$d; break; fi'
