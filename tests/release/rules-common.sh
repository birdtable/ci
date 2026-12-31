# shellcheck shell=bash disable=SC2034,SC2154
# The broken copies of go-release.yml that the rules cases judge, and the run of rules.sh on one.
wf=.github/workflows/go-release.yml
# rules.sh reads every workflow beside the one it is given, so each copy is alone in work: a rule that names an
# earlier copy would answer for this one.
alone() { mkdir -p "$work" && find "$work" -maxdepth 1 -name '*.yml' -delete; }
mutate() { # $1 text of the file (its first place), $2 what it becomes, $3 the copy's name in work
  alone
  FROM=$1 TO=$2 perl -0777 -ne '$i = index($_, $ENV{FROM}); exit 1 if $i < 0;
    substr($_, $i, length $ENV{FROM}) = $ENV{TO}; print' "$CI/$wf" >"$work/$3" ||
    fail "mutate: '$1' is not in $wf"
  cp "$CI/.github/workflows/canary-publish-if.yml" "$work/"
}
mutate_again() { # $1 a copy mutate made, $2 text of it (its first place), $3 what it becomes
  FROM=$2 TO=$3 perl -0777 -i -pe '$i = index($_, $ENV{FROM}); die "not in the copy\n" if $i < 0; substr($_, $i, length $ENV{FROM}) = $ENV{TO}' "$work/$1" ||
    fail "mutate_again: '$2' is not in $1"
}
mutate_job() { # $1 job, $2 text in it (its first place there), $3 what it becomes, $4 the copy's name in work
  alone
  JOB=$1 FROM=$2 TO=$3 perl -0777 -ne '$j = index($_, "\n  $ENV{JOB}:\n"); exit 1 if $j < 0;
    $i = index($_, $ENV{FROM}, $j); exit 1 if $i < 0; substr($_, $i, length $ENV{FROM}) = $ENV{TO}; print' "$CI/$wf" >"$work/$4" ||
    fail "mutate_job: '$2' is not in job $1 of $wf"
  cp "$CI/.github/workflows/canary-publish-if.yml" "$work/"
}
fold_fixture() { # $1 text of canary-publish-if.yml in work, $2 what it becomes
  FROM=$1 TO=$2 perl -0777 -i -pe '$i = index($_, $ENV{FROM}); die "not in the fixture\n" if $i < 0; substr($_, $i, length $ENV{FROM}) = $ENV{TO}' "$work/canary-publish-if.yml" ||
    fail "fold_fixture: '$1' is not in canary-publish-if.yml"
}
rules() { run go-lib/rules.sh WORKFLOW="$1" PROFILE=go-release; }
