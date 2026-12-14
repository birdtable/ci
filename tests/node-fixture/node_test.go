package nodefixture

import "testing"

func TestMajor(t *testing.T) {
	if Major != 24 {
		t.Fatalf("Major is %d, want 24", Major)
	}
}
