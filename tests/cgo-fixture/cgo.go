// Package cgofixture is one C function called through cgo: a build with CGO_ENABLED=0 leaves it out.
package cgofixture

/*
static int add(int a, int b) { return a + b; }
*/
import "C"

// Add returns a+b, computed in C.
func Add(a, b int) int { return int(C.add(C.int(a), C.int(b))) }
