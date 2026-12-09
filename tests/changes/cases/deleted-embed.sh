# shellcheck shell=bash disable=SC2016,SC2034
# (A case is sourced by tests/changes/lib.sh; its break strings are run.sh text, taken literally.)
# A file embedded at the base and deleted at the head is package data: it runs the package that
# embedded it (read from the base's graph), not the docs job alone. The package embeds the whole
# folder, so only the document changes and the head still builds.
prepare() {
	printf '# notes\n' >internal/assets/files/notes.md
	printf 'package assets\n\nimport "embed"\n\n//go:embed files\nvar Files embed.FS\n' >internal/assets/notes.go
}
change() { rm internal/assets/files/notes.md; }
check() {
	want full false
	want test true
	want_has pkgs ./internal/assets
}
break_from='		has "$deleted" "$f" && base_embeds'
break_to=''
