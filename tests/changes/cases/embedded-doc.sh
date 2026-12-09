# shellcheck shell=bash disable=SC2016,SC2034
# (A case is sourced by tests/changes/lib.sh; its break strings are run.sh text, taken literally.)
# A file a package embeds is package data (row 3), even when it looks like a document: changing it
# runs the package that embeds it, not the docs job alone.
prepare() {
	printf '# notes\n' >internal/assets/files/notes.md
	cat >internal/assets/notes.go <<'GO'
package assets

import _ "embed"

//go:embed files/notes.md
var Notes string
GO
}
change() { printf 'more\n' >>internal/assets/files/notes.md; }
check() {
	want full false
	want test true
	want docs false
	want_has pkgs ./internal/assets
}
break_from='		emb=$(embedded_by "$f")'
break_to='		emb='"''"
