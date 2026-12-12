# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# split is refused before any job runs, with the reason, for a shape it does not take: a key that is not a
# system, a basis that does not exist, parts out of 1 to 20, a key the basis does not take, a domain the
# domains file does not have or in two jobs, a job named as a domain no job holds, a folder path that
# leaves the repository. Each basis's own shape passes.
check() {
  put go.mod 'module example.com/x'
  put .github/ci/domains.txt 'engine eng/...' 'cli cli/...' 'rest ...'
  run go-lib/settings.sh 'SPLIT=["macos"]'
  want_exit 1
  want_says 'split is not a JSON object of system to basis'
  run go-lib/settings.sh 'SPLIT={"darwin":{"by":"time","parts":4}}'
  want_exit 1
  want_says "split names 'darwin', which is not linux, macos, windows or *"
  run go-lib/settings.sh 'SPLIT={"macos":{"by":"speed","parts":4}}'
  want_exit 1
  want_says "split's macos has by 'speed', which is not domains, time, size, packages or folders"
  run go-lib/settings.sh 'SPLIT={"macos":{"by":"time","parts":21}}'
  want_exit 1
  want_says "split's macos (time) needs parts, a whole number from 1 to 20"
  run go-lib/settings.sh 'SPLIT={"macos":{"by":"size","parts":2.5}}'
  want_exit 1
  want_says "split's macos (size) needs parts, a whole number from 1 to 20"
  run go-lib/settings.sh 'SPLIT={"macos":{"by":"packages","parts":2,"groups":{}}}'
  want_exit 1
  want_says "split's macos (packages) has a key packages does not take: groups"
  run go-lib/settings.sh 'SPLIT={"*":{"by":"domains","jobs":{"big":["engine","gui"]}}}'
  want_exit 1
  want_says "split's * (domains) names the domain gui, which .github/ci/domains.txt does not"
  run go-lib/settings.sh 'SPLIT={"*":{"by":"domains","jobs":{"a":["engine"],"b":["engine","cli"]}}}'
  want_exit 1
  want_says "split's * (domains) puts the domain engine in two jobs"
  run go-lib/settings.sh 'SPLIT={"*":{"by":"domains","jobs":{"cli":["engine"]}}}'
  want_exit 1
  want_says "split's * (domains) names a job cli, which is also a domain no job holds, so two jobs would be cli"
  run go-lib/settings.sh 'SPLIT={"*":{"by":"domains","jobs":{"cli":["engine","cli"]}}}'
  want_exit 0
  run go-lib/settings.sh 'SPLIT={"windows":{"by":"folders","groups":{"e":["eng/../.."]}}}'
  want_exit 1
  want_says "split's windows (folders) holds the path eng/../.., which is not a path from the repository's root"
  run go-lib/settings.sh 'SPLIT={"windows":{"by":"folders","groups":{"bad name":["eng"]}}}'
  want_exit 1
  want_says "split's windows (folders) needs groups"

  run go-lib/settings.sh 'SPLIT={"macos":{"by":"time","parts":4},"linux":{"by":"domains","jobs":{"big":["engine","cli"]}},"windows":{"by":"folders","groups":{"e":["eng"]}},"*":{"by":"packages","parts":1}}'
  want_exit 0
  run go-lib/settings.sh SPLIT=
  want_exit 0
}
break_file=go-lib/settings.sh
break_from='jq -e '"'"'.parts | type == "number" and . == floor and . >= 1 and . <= 20'"'"''
break_to='jq -e '"'"'.parts | type == "number"'"'"''
