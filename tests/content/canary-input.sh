#!/usr/bin/env bash
# canary.yml's content-input job: the extra-check that takes an artifact. CI_INPUT_FILE is the file
# content-handout's validate wrote, the commit under test, fetched into a folder outside the checkout.
set -euo pipefail
: "${CI_INPUT_FILE:?}"
# shellcheck source=/dev/null
. "$(dirname "${BASH_SOURCE[0]}")/../git-env.sh"
[ "$(cat "$CI_INPUT_FILE")" = "$(git rev-parse HEAD)" ] || { echo "::error title=canary::content-input: the file is not the one validate wrote"; exit 1; }
case $CI_INPUT_FILE in "$PWD"/*) echo "::error title=canary::content-input: the file lies in the checkout"; exit 1 ;; esac
echo "canary: the earlier job's file reached the script"
