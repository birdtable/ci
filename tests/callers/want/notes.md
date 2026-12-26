## Generated callers

Written by birdtable/ci `tools/callers/generate.mjs` from the workflows on main. A check of this pull request is a check of each `with:` value against the earlier file: every leg, system, domain, tag and target kept, or its drop named below.

| File | Was | Now |
|---|---|---|
| `flake-hunt.yml` | 1 job, 1 with steps | go-flake-hunt.yml |
| `public-text.yml` | 1 job, 0 with steps | public-text.yml@main |
| `release-tier.yml` | 1 job, 1 with steps | go-release-proof.yml |
| `test.yml` | 6 jobs, 5 with steps | go-lib.yml@main |

### Extra checks (Taskfile.yml)

| Task | From | Systems | Owed input |
|---|---|---|---|
| `release-tier` | `release-tier.yml` tier | ubuntu-latest, macos-latest | none: a product check |
| `check-checks` | `test.yml` checks | ubuntu-latest, windows-latest | none: a product check |
| `check-databases` | `test.yml` databases | ubuntu-latest | none: a product check |

### Dropped

| Job | Why |
|---|---|
| `flake-hunt.yml` hunt | go-flake-hunt's hunt job, over the inputs read from it |
| `test.yml` scope | go-lib selects what a change reaches (`select`) |
| `test.yml` govulncheck | go-lib's deps, once for each system of `vuln-goos` (darwin, linux, windows) |
| `test.yml` verdict | written again: the verdict action |

### To port by hand

- `release-tier.yml` tier (task `release-tier`): it set no timeout-minutes, and an extra-checks job has 10
- `test.yml` databases (task `check-databases`): it set no timeout-minutes, and an extra-checks job has 10; job `services:`, which a task does not start; step 2: `uses: example/duckdb-action@2222222222222222222222222222222222222222`; step 3 runs only `if: runner.os == 'Linux'`

### Left as they are

- `daily.yml`: kept as it is, since a caller would drop work: job `stress` has timeout-minutes 240, over the 10 an extra-checks job has, and a cap is not a run time: measure it, then move it at 10, or split it; job `hunt` is a flake hunt

### Notes

- `test.yml`: a label alone starts no run. ci:full goes on before the last push, or the pull request goes to draft and ready again; a drain is opened as a draft, gets its labels, and is then marked ready.
- `test.yml`: `workflow_dispatch` is not carried: a test caller runs on skein's triggers alone, and its ci job runs only on the merge queue, a drain's ready pull request or one labelled ci:full (birdtable/ci docs/own-ci.md).
- build-targets: 5 GOOS/GOARCH pairs, read from the vet and build loops of Taskfile.yml's vet, now go-lib's build-matrix; once this lands, those loops may go.

### Owed inputs

- go-flake-hunt
