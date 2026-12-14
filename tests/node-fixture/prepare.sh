#!/usr/bin/env bash
# The canary's node-prepare: setup-node-npm set up the Node tests/node-fixture/.nvmrc names (given that file,
# or node-version 24) before it, from actions/setup-node's tool cache, and npm's cache folder is npm's own.
set -euo pipefail
want=$(awk 'NF { print $1; exit }' tests/node-fixture/.nvmrc)
want=${want#v}
node=$(command -v node)
got=$(node --version)
echo "prepare: node $got at $node, npm cache $(npm config get cache)"
[ "${got#v}" = "$want" ] || [[ ${got#v} == "$want".* ]] || { echo "::error title=node-fixture::Node is $got, not $want, as tests/node-fixture/.nvmrc names"; exit 1; }
# On Windows, bash names the tool cache (C:\hostedtoolcache\windows) as /c/hostedtoolcache/windows.
cache=$RUNNER_TOOL_CACHE
if command -v cygpath >/dev/null; then cache=$(cygpath -u "$cache"); fi
case $node in "$cache"/*) ;; *) echo "::error title=node-fixture::node is $node, not actions/setup-node's, under $cache"; exit 1 ;; esac
