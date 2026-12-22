package cgoonlyfixture

import "testing"

func TestDoubled(t *testing.T) {
	if got := Doubled(1, 2); got != 6 {
		t.Fatalf("Doubled(1, 2) = %d, want 6", got)
	}
}
