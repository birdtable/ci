# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# What tag-push's cases share, sourced by each: a remote (a bare repository), a producer clone that
# commits to it, and a clone at the commit SRC, which is where the scripts run (the case's work folder).
# Called from a case's check, after tests/cases.sh has set CI, work, stub and out_dir.

g() { # $1 a folder, $2... git's arguments: git there with a fixed identity and no user config
  local d=$1
  shift
  (cd "$d" && GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 git -c user.name=t -c user.email=t@example.com \
    -c commit.gpgsign=false -c tag.gpgsign=false -c init.defaultBranch=main "$@")
}

cm() { # $1 a folder, $2 a file in it, $3 its text: commit it
  mkdir -p "$1/$(dirname "$2")"
  printf '%s\n' "$3" >"$1/$2"
  g "$1" add -- "$2"
  g "$1" commit -q -m "$3"
}

fresh() { # a remote with main at SRC and the annotated tag v0 on it, the producer clone, and the work clone at SRC
  base=$(dirname "$work")
  rem=$base/remote.git prod=$base/prod state=$base/state out=$base/out bundle=$base/bundle
  rm -rf "$work" "$rem" "$prod" "$state" "$out" "$bundle"
  mkdir -p "$base"
  git init -q --bare -b main "$rem"
  git clone -q "$rem" "$prod" 2>/dev/null
  cm "$prod" README 'first'
  SRC=$(g "$prod" rev-parse HEAD)
  g "$prod" tag -a v0 -m 'v0'
  g "$prod" push -q origin main refs/tags/v0 2>/dev/null
  git clone -q "$rem" "$work" 2>/dev/null
  g "$work" checkout -q --detach "$SRC"
}

digest_of() { # $1 a folder: its manifest digest, as tag-push-lib.sh makes it
  bash -c '. "$1/go-lib/tag-push-lib.sh"; dir_digest "$2"; printf "%s" "$digest"' _ "$CI" "$1"
}

remote_refs() { # the remote's refs, name and object
  git -C "$rem" for-each-ref --format='%(refname) %(objectname)'
}

made_v1() { # SRC and the work clone as make leaves them with the tag v1 a commit past source, and its artifacts in $out/o
  fresh
  run go-lib/tag-push-source.sh "SOURCE=$SRC" "STATE=$state"
  want_exit 0
  cm "$work" tree/build.txt 'built'
  g "$work" tag -a v1 -m one
  mkdir -p "$work/records"
  printf '{"v":1}\n' >"$work/records/x.json"
  run go-lib/tag-push-made.sh "SOURCE=$SRC" "STATE=$state" "OUT=$out/o" RUN_KEY=1-1 RECORDS=records/x.json
  want_exit 0
  bdig=$(digest_of "$out/o/bundle")
  rdig=$(digest_of "$out/o/records")
  v1=$(g "$work" rev-parse v1)
}

push_clone() { # the push job's checkout: a new clone of the remote at SRC, with none of make's tags
  rm -rf "$work"
  git clone -q "$rem" "$work" 2>/dev/null
  g "$work" checkout -q --detach "$SRC"
}

hold() { run go-lib/tag-push-push.sh STEP=hold "SOURCE=$SRC" 'TAGS=["v1"]' "BUNDLE_DIR=$out/o/bundle" "BUNDLE_DIGEST=${1-$bdig}" REMOTE="$rem"; }

records_ready() { # a fresh remote, and the records folder as make left it, with its digest
  fresh
  mkdir -p "$out/rec/records"
  printf '{"v":1}\n' >"$out/rec/records/x.json"
  rdig=$(digest_of "$out/rec")
}

rec() { run go-lib/tag-push-records.sh "STEP=$1" RECORDS=records/x.json "RECORDS_DIR=$out/rec" DEFAULT_BRANCH=main FIRST_TAG=v1 \
  "RECORDS_DIGEST=${rdig:-}" 'TAGS=["v1"]' GH_TOKEN=t REPO=o/r "SOURCE=$SRC" 'PR_TITLE=Release records for v1' REMOTE="$rem"; }

# The line gh writes where the settings let no workflow open a pull request, as a real run logged it.
no_workflow='pull request create failed: GraphQL: GitHub Actions is not permitted to create or approve pull requests (createPullRequest)'

gh_refused() { # $1 what gh writes to stderr before it exits 1
  stub_cmd gh "printf '%s\n' $(printf '%q' "$1") >&2; exit 1"
}
