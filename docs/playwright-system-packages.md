# playwright-system-packages

`actions/playwright-system-packages` installs the system packages of Playwright's browsers with the
caller's own Playwright (`npx --no-install playwright install-deps`), so it runs after `npm ci`. A
slow package mirror gives apt no error to move on from, so each of two tries is cut by the clock. It
downloads no browser. content.yml's storybook leg runs the same script (`install.sh`), then installs
the browser in a call of its own ([content.md](content.md)). The clock, the mend of dpkg and the change of
mirror are `go-lib/apt-tries.sh`'s, which setup-go-lib's `system-packages` uses too.

```
  try 1: sudo timeout ── install-deps ── ok ──► done
      │ failed by itself ──► red with that exit
      │ cut by the clock
  dpkg --configure -a (again while dpkg holds its lock)
      │ GitHub-hosted runner with apt's mirror list in use: the list becomes archive.ubuntu.com
  try 2: the same ── ok ──► done
      │ cut ──► red: the package mirrors did not deliver
      └ failed by itself ──► red with that exit
```

apt's signature check is not touched. `/etc/apt/apt-mirrors.txt` is written only where
`RUNNER_ENVIRONMENT` is `github-hosted`, the file is there and apt's sources use it (`mirror+file:`).
Anywhere else (a self-hosted runner, or an image whose sources name their mirror directly) no system
file is changed, the second try goes to the same mirror, and the log says so. A self-hosted runner is
not refused. Outside Linux there is nothing to install. Each try's line names the hosts apt fetched
from (its own `Get:` lines, `none` without one), the exit and the seconds.

## Use

```yaml
      - run: npm ci
        working-directory: web
      - uses: birdtable/ci/actions/playwright-system-packages@main
        with:
          directory: web
          browsers: chromium webkit
      - run: npx --no-install playwright install chromium webkit
        working-directory: web
```

## Inputs

| Input | Type | Default | Allowed values | Who changes it | Example |
|---|---|---|---|---|---|
| `directory` | path | `.` | a folder inside the workspace, written from its root (no leading `/`, no `..`) | the caller | `web` |
| `browsers` | string | none, required | browser names of letters, digits and dashes, separated by spaces, none starting with a dash | the caller | `chromium webkit` |
| `try-seconds` | number | `150` | a whole number from 1 to 999 | the caller | `200` |

## Time

With the default, the worst case is two tries of 160 s (150 and 10 to kill) and 49 s for dpkg: 369 s.
The storybook leg adds its browser download, cut after 120 s and 10 to kill (where the runner has
`timeout`): 499 s, inside a 10 minute job. A larger `try-seconds` raises the sum by twice as much.

## Failures

| Message | Cause | Fix |
|---|---|---|
| `the package mirrors did not deliver the browsers' system packages` | the last try was cut by the clock | rerun later, or read the hosts in the log |
| `playwright install-deps failed with exit <n>` | it failed by itself; the step ends with that exit | read apt's lines above |
| `browsers is empty`, `browsers holds a name ...`, `try-seconds is not ...`, `directory is not ...` | a refused input, before anything runs as root | fix the input |
