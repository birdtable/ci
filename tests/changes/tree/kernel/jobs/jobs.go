// Package jobs imports clock.
package jobs

import "example.com/tree/kernel/clock"

// At returns the clock's time.
func At() int { return clock.Now() }
