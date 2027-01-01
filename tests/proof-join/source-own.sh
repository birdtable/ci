# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2154
# With no source-script the commit is the run's own, and a github.sha that is not a full sha is red.
# shellcheck source=tests/proof-join/common.sh
. "$root/tests/proof-join/common.sh"
check() {
  run go-lib/proof-join-source.sh JOB=source SOURCE_SCRIPT= "DEFAULT_SOURCE=$S"
  want_exit 0
  want_out source "$S"
  for s in '' main 1111111 "$S$S"; do
    run go-lib/proof-join-source.sh JOB=source SOURCE_SCRIPT= "DEFAULT_SOURCE=$s"
    want_exit 1
    want_says 'github.sha is not a full 40-hex commit sha'
    want_out source '<unset>'
  done
}
break_file=go-lib/proof-join-source.sh
break_from='  hex40 "$source" || refuse "github.sha'
break_to='  true || refuse "github.sha'
