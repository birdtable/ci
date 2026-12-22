package cgoonlyfixture

/*
static int twice(int n) { return 2 * n; }
*/
import "C"

// count is declared in a file cgo alone builds, so with CGO_ENABLED=0 the package does not type-check.
type count int

func twice(n count) count { return count(C.twice(C.int(n))) }
