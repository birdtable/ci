# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2154
# release-start.sh: a program with no LC_UUID is red though it starts, naming the linker flag and the
# settings it can come from; so is one with it in one of its two architectures alone. A program for
# another architecture than the runner's is held to its LC_UUID and not started; a file that is no
# Mach-O executable is passed over, and a folder of those alone is a warning.
# shellcheck source=tests/release/common.sh
. "$suite_dir/common.sh"
check() {
  program engine 'echo started'
  put .tools/engine/README 'not a program'
  start_check
  want_exit 0
  want_says 'go-release: engine darwin_arm64: .tools/engine/engine holds LC_UUID'
  want_says 'go-release: engine darwin_arm64: .tools/engine/engine starts (--version: exit 0)'
  want_not_says 'README'

  program engine '# no-uuid' 'echo started'
  start_check
  want_exit 1
  want_says '::error title=go-lib::go-release: engine darwin_arm64: .tools/engine/engine has no LC_UUID load command'
  want_says 'take -Wl,-no_uuid out of cgo-ldflags-darwin, cgo-ldflags and engine-command'"'"'s own linker flags'
  want_says '.tools/engine/engine starts (--version: exit 0)'
  want_summary 'has no LC_UUID load command'

  program engine '# universal' 'echo started'
  start_check
  want_exit 0
  program engine '# universal' '# no-uuid' 'echo started'
  start_check
  want_exit 1
  want_says 'has no LC_UUID load command'

  program engine 'echo started'
  start_check TARGET=darwin_amd64
  want_exit 0
  want_says 'go-release: engine darwin_amd64: .tools/engine/engine was not started: the runner is ARM64'
  want_not_says '| started'
  program engine '# no-uuid' 'echo started'
  start_check TARGET=darwin_amd64
  want_exit 1
  want_says 'has no LC_UUID load command'

  in_work rm .tools/engine/engine
  start_check
  want_exit 0
  want_says '::warning title=go-lib::go-release: engine darwin_arm64: .tools/engine holds no Mach-O executable'
  start_check TARGET=linux_arm64
  want_exit 1
  want_says 'the target is not darwin_amd64 or darwin_arm64'
  start_check ENGINE_PATH=nowhere
  want_exit 1
  want_says "engine-path 'nowhere' is not a folder"
}
break_file=go-lib/release-start.sh
break_from='archs > 0 && uuids == archs'
break_to='archs > 0'
