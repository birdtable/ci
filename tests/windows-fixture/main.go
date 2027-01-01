// Command windowsfixture counts in C++ threads under a C++ mutex, which is what a MinGW without the posix
// thread model cannot build: canary's engine-windows-build job builds it on Linux for Windows, and its
// engine-windows job starts it there.
package main

// #include "threads.h"
import "C"

import (
	"fmt"
	"os"
)

func main() {
	n := int(C.counted(4, 10000))
	fmt.Printf("windows-fixture: 4 threads counted %d\n", n)
	if n != 40000 {
		os.Exit(1)
	}
}
