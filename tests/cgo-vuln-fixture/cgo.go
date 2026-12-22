package cgovulnfixture

/*
static int one(void) { return 1; }
*/
import "C"

// quality is declared in a file cgo alone builds, so with CGO_ENABLED=0 the package does not type-check.
type quality int

func first() quality { return quality(C.one()) }
