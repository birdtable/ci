#!/usr/bin/env bash
# go-tools: go-tools.yml's run and inputs, refused before the caller's code is fetched. Its page:
# docs/go-tools.md.
#
# In (environment): EVENT and REF, the run's own; PREPARE and TOOLS_BIN, the call's inputs. Nothing is
# read from the repository: it is not checked out yet.
# Out: one line saying what runs; exit 1, naming the cause, on a run it refuses.
#
# Only a push to main runs: on main's schedule or dispatch setup-go-lib/save would write the Go cache
# too, from a job that built no package, and on any other event or ref it writes nothing.
set -uo pipefail
export LC_ALL=C
# shellcheck source=go-lib/lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

refuse() { red "go-tools: $1, so nothing runs"; }

[ "${EVENT-}" = push ] || refuse "the event is '${EVENT-}', not a push"
[ "${REF-}" = refs/heads/main ] || refuse "the ref is '${REF-}', not refs/heads/main"
[ -n "${PREPARE-}" ] || refuse "prepare is empty"
[[ $PREPARE =~ ^[A-Za-z0-9._/-]+$ ]] || refuse "prepare holds a character outside [A-Za-z0-9._/-]: name a file from the repository's root"
case /$PREPARE/ in
//* | */../* | */./* | /-*) refuse "prepare is not a plain path from the repository's root" ;;
esac
[ -n "${TOOLS_BIN-}" ] || refuse "tools-bin is empty"

echo "go-tools: on main's push, $PREPARE fills $TOOLS_BIN when its entry is a miss"
