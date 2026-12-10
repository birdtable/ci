## Generated callers

Written by birdtable/ci `tools/callers/generate.mjs` from the workflows on main. A check of this pull request is a check of each `with:` value against the earlier file: every leg, system, domain, tag and target kept, or its drop named below.

| File | Was | Now |
|---|---|---|
| `daily.yml` | 5 jobs, 5 with steps | go-nightly.yml |
| `public-text.yml` | 1 job, 0 with steps | public-text.yml@main |
| `release-tier.yml` | 1 job, 1 with steps | go-release-proof.yml |
| `test.yml` | 6 jobs, 5 with steps | go-lib.yml@main |

### Extra checks (Taskfile.yml)

| Task | From | Systems | Owed input |
|---|---|---|---|
| `nightly-stress` | `daily.yml` stress | windows-latest | extra-checks on go-nightly |
| `ci-checks` | `test.yml` checks | ubuntu-latest, windows-latest | none: a product check |
| `ci-govulncheck` | `test.yml` govulncheck | ubuntu-latest | vuln-goos (birdtable/ci#39) |
| `ci-databases` | `test.yml` databases | ubuntu-latest | none: a product check |

### Dropped

| Job | Why |
|---|---|
| `daily.yml` moved | go-nightly's `only-if-moved` |
| `daily.yml` test | go-nightly's unit and os legs (`os-pr`, `os-extra`) |
| `daily.yml` hunt | a flake hunt by dispatch: owed go-flake-hunt |
| `daily.yml` govulncheck | go-nightly's deps |
| `release-tier.yml` tier | go-release-proof: the tag's proof from its pull request, nightly and os legs |
| `test.yml` scope | go-lib selects what a change reaches (`select`) |
| `test.yml` verdict | written again: the verdict action at a commit |

### To port by hand

- `release-tier.yml` tier: its own steps beyond the proof ('task release') have no go-release-proof input: port them, or drop each by name
- `test.yml` govulncheck (task `ci-govulncheck`): a matrix over `goos`, which the task runs once: loop over it in the task, or split it; env GOOS (step 'govulncheck') is a GitHub expression: `${{ matrix.goos }}`
- `test.yml` databases (task `ci-databases`): job `services:`, which a task does not start; step 2: `uses: example/duckdb-action@2222222222222222222222222222222222222222`; step 3 runs only `if: runner.os == 'Linux'`

### Left as they are

- `flake-hunt.yml`: no preset fits it (a dispatch tool or a reusable workflow of the repository's own)

### Notes

- go-nightly.yml has no extra-checks input yet: `nightly-stress` waits in the Taskfile, run by nothing until it has.
- build-targets: 5 GOOS/GOARCH pairs, read from the vet and build loops of Taskfile.yml's vet, now go-lib's build-matrix; once this lands, those loops may go.

### Owed inputs

- extra-checks on go-nightly
- go-flake-hunt
- extra-checks on go-release-proof
- vuln-goos (birdtable/ci#39)
