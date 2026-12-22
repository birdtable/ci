# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# With cgo: true the nightly scans each system on its own runner, so a vuln-goos system with none is
# refused. Without cgo, and in go-lib.yml, every GOOS go knows stays allowed.
check() {
  run go-lib/settings.sh NIGHTLY=true CGO=true 'VULN_GOOS=["linux","freebsd"]'
  want_exit 1
  want_says "go-lib: refused: vuln-goos names 'freebsd', and with cgo: true each system is scanned on its own runner: linux, darwin or windows"
  run go-lib/settings.sh NIGHTLY=true CGO=true 'VULN_GOOS=["linux","darwin","windows"]'
  want_exit 0
  run go-lib/settings.sh NIGHTLY=true CGO=false 'VULN_GOOS=["freebsd"]'
  want_exit 0
  run go-lib/settings.sh CGO=true 'VULN_GOOS=["freebsd"]'
  want_exit 0
}
break_file=go-lib/settings.sh
break_from='    *) refuse "vuln-goos names '"'"'$g'"'"', and with cgo: true'
break_to='    *) true "vuln-goos names '"'"'$g'"'"', and with cgo: true'
