# shellcheck shell=bash disable=SC2016,SC2034
# (A case is sourced by tests/changes/lib.sh; its break strings are run.sh text, taken literally.)
# A label-implies that is not an object from a ci: label to a list of ci: labels is refused, never read as a narrower one.
change() { printf 'more\n' >>README.md; }
settings() { export INPUT_LABEL_IMPLIES='{"ci:full":["macos-latest"]}'; }
check() {
	want_status 1
	want full '<unset>'
}
break_from='	refuse "label-implies is not a JSON object from a ci: label to a list of ci: labels"'
break_to='	true'
