// Package cgoonlyfixture builds only with cgo: this file has no C, and needs a type the cgo file
// declares.
package cgoonlyfixture

// Doubled returns twice the sum of ns.
func Doubled(ns ...int) int {
	var total count
	for _, n := range ns {
		total += count(n)
	}
	return int(twice(total))
}
