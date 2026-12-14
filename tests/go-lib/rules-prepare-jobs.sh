# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# In go-lib.yml, go-nightly.yml and go-release-proof.yml, every job that sets up Go with setup-go-lib loads the
# caller's packages (vet, lint, build, govulncheck, apidiff, gragas, the tests), so a step after it runs prepare,
# if: inputs.prepare != '' alone: a module that go:embeds what prepare writes loads nowhere else. The planner
# (changes) is not held to it: its graph falls back to everything when a package does not load. go-nightly's
# cache-write and cache-write-macos run prepare with tools-bin alone. A job whose prepare is gone, narrowed or
# before setup-go-lib is red.
break_file=go-lib/rules.sh
break_from='if (gosetup[j] && j != planner && !prepared[j]) bad('
break_to='if (0 && !prepared[j]) bad('
mutate_job() { # $1 the workflow's name, $2 a job, $3 a perl regex of that job's text, its first match replaced by $4
  mkdir -p "$work"
  JOB=$2 FROM=$3 TO=${4:-} perl -0777 -ne '
    my ($pre, $job, $post) = /\A(.*?\n)(  \Q$ENV{JOB}\E:\n.*?)((?:\n  [a-z][a-z0-9-]*:\n|\n[a-z]).*)?\z/s or exit 2;
    my $n = $job =~ s/$ENV{FROM}/q{"} . $ENV{TO} . q{"}/ee;
    exit 1 unless $n;
    print $pre, $job, $post // ""' \
    "$CI/.github/workflows/$1.yml" >"$work/$1.yml" || fail "mutate_job: '$3' is not in job $2 of $1.yml"
}
# The Node step and prepare, as one block of a job.
both='      # Node, before prepare[^\n]*\n      - name: set up Node[^\n]*\n(        [^\n]*\n)+      - name: prepare\n(        [^\n]*\n)+'
check() {
  local w j
  for w in go-lib go-nightly go-release-proof; do
    run go-lib/rules.sh "WORKFLOW=$CI/.github/workflows/$w.yml"
    want_exit 0
  done

  # Each job that loads packages with no prepare on main before #93: its Node step and prepare gone.
  for j in static gragas deps api build-matrix; do
    mutate_job go-lib "$j" "$both"
    run go-lib/rules.sh WORKFLOW=go-lib.yml
    want_exit 1
    want_says "job $j: sets up Go and loads the caller's packages, but runs no prepare after it"
  done
  mutate_job go-nightly deps "$both"
  run go-lib/rules.sh WORKFLOW=go-nightly.yml
  want_exit 1
  want_says "job deps: sets up Go and loads the caller's packages, but runs no prepare after it"
  for j in build-matrix api; do
    mutate_job go-release-proof "$j" "$both"
    run go-lib/rules.sh WORKFLOW=go-release-proof.yml
    want_exit 1
    want_says "job $j: sets up Go and loads the caller's packages, but runs no prepare after it"
  done

  # A test job too: unit's.
  mutate_job go-lib unit "$both"
  run go-lib/rules.sh WORKFLOW=go-lib.yml
  want_exit 1
  want_says "job unit: sets up Go and loads the caller's packages, but runs no prepare after it"

  # Narrowed: static's prepare on a push alone, its Node step narrowed with it.
  mutate_job go-lib static "if: inputs.prepare != '' && \\(inputs.node-version((?:.*\\n)+?)        if: inputs.prepare != ''\\n" \
    "if: inputs.prepare != '' && github.event_name == 'push' && (inputs.node-version\${1}        if: inputs.prepare != '' && github.event_name == 'push'\n"
  run go-lib/rules.sh WORKFLOW=go-lib.yml
  want_exit 1
  want_says "job static: sets up Go and loads the caller's packages, but runs no prepare after it"

  # Before setup-go-lib: deps sets up Go after its prepare.
  mutate_job go-lib deps "(      - name: set up Go, the cache \\(read\\) and the tools\\n(?:        [^\\n]*\\n)+)($both)" '$2$1'
  run go-lib/rules.sh WORKFLOW=go-lib.yml
  want_exit 1
  want_says "job deps: sets up Go and loads the caller's packages, but runs no prepare after it"

  # cache-write's narrowing is its own: unit given it is red.
  mutate_job go-nightly unit "if: inputs.prepare != '' && \\(inputs.node-version((?:.*\\n)+?)        if: inputs.prepare != ''\\n" \
    "if: inputs.prepare != '' && inputs.tools-bin != '' && (inputs.node-version\${1}        if: inputs.prepare != '' && inputs.tools-bin != ''\n"
  run go-lib/rules.sh WORKFLOW=go-nightly.yml
  want_exit 1
  want_says "job unit: sets up Go and loads the caller's packages, but runs no prepare after it"
}
