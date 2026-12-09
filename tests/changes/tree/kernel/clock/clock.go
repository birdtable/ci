// Package clock is a leaf: three packages reach it.
package clock

// Now is fixed so the fixture never reads the time.
func Now() int { return 1 }
