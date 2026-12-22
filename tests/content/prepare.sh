#!/bin/sh
# The canary's prepare script: canary.yml's content-workflow job calls content.yml on this
# repository with prepare: tests/content/prepare.sh, as a content repository installs the checker
# its validate command runs (docs/presets.md, "A prepare script"). A pinned gragas release, checked
# against its sha256 before it is unpacked; validate then runs gragas from PATH.
set -eu
version=0.1.0
sum=ae8077c5a8923f35f0f017d5329d0134a4ccbc3682725ae79b13ef82b8878b15
name="gragas_${version}_linux_amd64"
url="https://github.com/birdtable/gragas/releases/download/v$version/$name.tar.gz"
dir="$RUNNER_TEMP/gragas"
mkdir -p "$dir"
curl -fsSL --retry 3 --retry-all-errors -o "$dir/gragas.tgz" "$url"
printf '%s  %s\n' "$sum" "$dir/gragas.tgz" >"$dir/gragas.sum"
sha256sum -c "$dir/gragas.sum"
tar -xzf "$dir/gragas.tgz" -C "$dir" --strip-components=1 "$name/gragas"
printf '%s\n' "$dir" >>"$GITHUB_PATH"
