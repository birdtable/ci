#!/usr/bin/env bash
# leaks: hatch's and gitleaks' scan of the commits a pull request or a push brings, run by the content
# preset's own scripts at go-lib's commit, so the two presets scan in one form: content/tools.sh
# fetches the pinned tools, content/secrets.sh scans by the base's rules file. Its page:
# docs/go-lib.md, "leaks".
#
# In: $1 the folder the tools go into; EVENT, BASE, HEAD, BEFORE, SHA, SECRETS_CONFIG as content/secrets.sh reads
# them. Run from the caller's checkout, with go-lib's own checkout outside it.
set -euo pipefail
# shellcheck source=go-lib/lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

tools=${1:?leaks: the tools folder}
content=$(cd "$(dirname "${BASH_SOURCE[0]}")/../content" && pwd) || red "leaks: go-lib's checkout holds no content folder"
bash "$content/tools.sh" "$tools" gitleaks hatch || red "leaks: gitleaks and hatch could not be fetched: the error is above"
exec bash "$content/secrets.sh" "$tools/bin/hatch" "$tools/bin/gitleaks" "$tools/gitleaks-base.toml"
