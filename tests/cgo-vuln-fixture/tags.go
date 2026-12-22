// Package cgovulnfixture builds only with cgo and calls a function with a known advisory, on purpose:
// canary.yml's cgo-vuln job is green only when the scan is red and names it. golang.org/x/text is
// pinned at v0.3.7 for that; do not update it.
package cgovulnfixture

import "golang.org/x/text/language"

// Tags returns how many tags an Accept-Language header names, at least as many as first gives.
func Tags(header string) (bool, error) {
	tags, _, err := language.ParseAcceptLanguage(header)
	return len(tags) >= int(first()), err
}
