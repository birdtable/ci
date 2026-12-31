# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# What the attest cases share: a real signature, checked by the real gh. A pull request can sign nothing, so
# the release here is another project's: pinact v5.0.2, whose release files were signed as go-release signs,
# by a workflow in a repository of its own. attest/ holds one of its files, the attestation GitHub keeps for
# it and the trusted root of the public record it is in, so nothing is fetched. gh on the PATH is a wrapper:
# it answers what release-publish.sh asks GitHub, and hands every attestation verify to the real gh, with
# that root. Everything the check is told to expect is a value of that release.
file=pinact_5.0.2_checksums.txt
tag=v5.0.2
repo=suzuki-shunsuke/pinact
sha=916099054848d14535ac3c20366361b6e98aa268
signer=suzuki-shunsuke/go-release-workflow/.github/workflows/release.yaml
signer_sha=059116b437911b78b0130d0f219fe80de1eae4e8
mainsha=0123456789abcdef0123456789abcdef01234567
real_gh=$(command -v gh) || { echo "the attest cases need gh" >&2; exit 1; }

sum256() { if command -v sha256sum >/dev/null 2>&1; then sha256sum "$1" | awk '{print $1}'; else shasum -a 256 "$1" | awk '{print $1}'; fi; }

signed_stage() { # check's artifact with the signed file, sign's attestation, and GitHub with no release yet
  rm -rf "$work/stage" "$work/attestation" "$stub/calls"
  mkdir -p "$work/stage/assets" "$work/attestation" "$work/no-config" "$stub"
  cp "$suite_dir/attest/$file" "$work/stage/assets/"
  cp "$suite_dir/attest/bundle.json" "$work/attestation/attestation.json"
  put stage/notes.md '### Added' '' '- a signature'
  echo '[]' >"$stub/releases"
  # $stub/older-gh there: gh as its versions before the signer's name was held whole, which looked for a
  # certificate whose signer starts with it.
  # The gh found may itself be a wrapper that hands on to the next gh on the PATH: this one is taken off the
  # PATH first, and says so if it is reached again.
  stub_cmd gh "[ -z \"\${ATTEST_REAL_GH:-}\" ] || { echo 'the attest cases: gh handed the call back to its own wrapper' >&2; exit 1; }
printf '%s\n' \"\$*\" >>'$stub/calls'
case \"\$*\" in
'attestation verify '*)
  args=()
  while [ \$# -gt 0 ]; do
    if [ -e '$stub/older-gh' ] && [ \"\$1\" = --signer-workflow ]; then
      args+=(--cert-identity-regex \"^https://github.com/\$2\")
      shift 2
    else
      args+=(\"\$1\")
      shift
    fi
  done
  export ATTEST_REAL_GH=1 PATH=\"\${PATH#'$stub:'}\"
  GH_CONFIG_DIR='$work/no-config' GH_NO_UPDATE_NOTIFIER=1 exec '$real_gh' \"\${args[@]}\" --custom-trusted-root '$suite_dir/attest/trusted_root.jsonl' ;;
'api repos/$repo/commits/refs/tags/'*' --jq .sha') echo \"\${TAG_AT:-\$SHA}\" ;;
'api --paginate repos/$repo/releases') cat '$stub/releases' ;;
'api repos/$repo/git/ref/heads/main') echo '{\"ref\": \"refs/heads/main\", \"object\": {\"type\": \"commit\", \"sha\": \"$mainsha\"}}' ;;
'api repos/$repo/compare/$mainsha...'*) echo '{\"status\": \"behind\", \"behind_by\": 2}' ;;
'api repos/$repo/contents/.changes/'*) echo file ;;
'release create '* | 'release upload '*) ;;
*) echo 'gh: Not Found (HTTP 404)' >&2; exit 1 ;;
esac"
  rm -f "$stub/older-gh"
}

signed_draft() { # $1 the file GitHub holds as attestation.json, $2 the one it holds as the asset: an earlier attempt's draft
  jq -n -c --arg t "$tag" --rawfile b "$work/stage/notes.md" --arg f "$file" \
    --arg a "sha256:$(sum256 "$1")" --arg d "sha256:$(sum256 "$2")" \
    '[{id: 42, tag_name: $t, name: $t, draft: true, prerelease: false, body: $b, assets: [
      {name: $f, state: "uploaded", digest: $d}, {name: "attestation.json", state: "uploaded", digest: $a}]}]' >"$stub/releases"
}

pub() { # $1 step, $2... NAME=value over the defaults
  run go-lib/release-publish.sh "STEP=$1" "TAG=$tag" "REPO=$repo" GH_TOKEN=x "SHA=$sha" "VERSION=$tag" \
    MODE=release PRERELEASE=false STAGE=stage "ASSETS=[\"$file\"]" "CHECKSUMS=$file" NOTES_DIR=.changes \
    ATTEST=true BUNDLE=attestation/attestation.json "SIGNER=$signer" "SIGNER_SHA=$signer_sha" "${@:2}"
}

held() { # the release as it is passes: what each case changes one thing of
  signed_stage
  pub hold
  want_exit 0
  want_says "publish: $tag at $sha, 1 assets held to $file, each signed by $signer at $signer_sha; no release of $tag yet"
}

refused() { # $1 what the refusal says: hold refuses, by the file's name
  want_exit 1
  want_says "go-release: publish: $file is not signed by $1"
  want_not_says "no release of"
}
break_file=go-lib/release-publish.sh
