// Package assets embeds a file.
package assets

import _ "embed"

//go:embed files/logo.txt
var Logo string
