// Command engine is one C call into the C library, linked statically as a static engine is: canary's
// engine-image job builds it twice in go-release's default engine-image and compares the bytes.
package main

/*
#include <stdio.h>
static void hello(void) { puts("cgo-fixture engine"); }
*/
import "C"

func main() { C.hello() }
