// Package watch imports jobs, so it reaches clock through it.
package watch

import "example.com/tree/kernel/jobs"

// Tick returns the next tick.
func Tick() int { return jobs.At() + 1 }
