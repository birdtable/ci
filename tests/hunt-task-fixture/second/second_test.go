package second

import "testing"

// The canary's go-flake-hunt-task sets every-package, so this package must have a test that passes.
func TestRuns(t *testing.T) {
	if testing.Short() {
		t.Fatal("the task runs the whole test: want no -short")
	}
}
