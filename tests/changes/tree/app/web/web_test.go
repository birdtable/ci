package web_test

import (
	"testing"

	"example.com/tree/app/web"
	"example.com/tree/kernel/clock"
)

func TestPage(t *testing.T) {
	if web.Page() == "" || clock.Now() != 1 {
		t.Fatal("page")
	}
}
