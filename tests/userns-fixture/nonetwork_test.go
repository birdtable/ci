// A test held to loopback by go-testkit's NoNetwork, with no system let off: on Linux, Main reruns it in a
// user and network namespace of its own, which an Ubuntu runner refuses until go-lib/userns.sh has run.
// canary.yml runs it on ubuntu-latest after that script.
package usernsfixture

import (
	"fmt"
	"net"
	"os"
	"testing"
	"time"

	"github.com/birdtable/go-testkit"
)

func TestMain(m *testing.M) {
	code, err := testkit.Main(m, testkit.NoNetwork())
	if err != nil {
		fmt.Fprintln(os.Stderr, err)
	}
	os.Exit(code)
}

func TestHeldToLoopback(t *testing.T) {
	if c, err := net.DialTimeout("tcp", "192.0.2.1:9", 2*time.Second); err == nil {
		c.Close()
		t.Fatal("a connection to 192.0.2.1:9 was made under NoNetwork")
	}
	l, err := net.Listen("tcp", "127.0.0.1:0")
	if err != nil {
		t.Fatal(err)
	}
	defer l.Close()
	c, err := net.DialTimeout("tcp", l.Addr().String(), 2*time.Second)
	if err != nil {
		t.Fatalf("loopback is closed under NoNetwork: %v", err)
	}
	c.Close()
}
