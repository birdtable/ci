#!/usr/bin/env node
// tools/callers/generate.mjs: rewrites a repository's workflows as thin callers of birdtable/ci's presets.
//
//   node tools/callers/generate.mjs <checkout> [--leave <file>,...] [--notes <file>]
//        [--pending <preset>:<input>,...] [--private [--pin <40-hex commit of main>]]
//
// It reads every file in <checkout>/.github/workflows, writes each one again in place as a caller of the
// preset its triggers name, and prints what it did as markdown for the pull request's body (or writes it
// to --notes). A caller is `uses:` plus `with:` and nothing else, apart from the verdict and nightly-report
// actions, so own-ci reads it as thin.
//
// A move drops nothing. A file is written again only where every job lands somewhere real: a preset's own
// work, a task that an input on this checkout's main runs, or a hand port. Where the preset or input a
// file needs is not on main (a task nothing would run, a flake hunt, a release or publish, a trigger the
// caller cannot carry), the file is left exactly as it is and the notes name what it waits for. Each
// file keeps its own triggers but the test caller (a call of go-lib or content), which takes skein's on: and
// its ci and verdict jobs' if: (actions/verdict/test-caller.yml), dropping the rest by name; and each takes
// birdtable/ci's standard concurrency block (actions/verdict/concurrency.yml), named for its file, in place
// of its own, which the notes name where it differed. A pin is never moved: a call at a commit
// keeps it, and a file written afresh takes the commit the repository's other birdtable/ci calls are
// pinned at, or main where none is. --pending names an input that lands before the callers do: it counts as
// present and is listed as owed. --private is for a private repository: its test caller runs
// on pull_request alone, with no if: on its call and always() on its verdict job, every other caller only by
// workflow_dispatch, with the file's inputs, and each calls its preset at --pin where it is given, or main.
// The files a caller is written for:
//
//   the file that runs on pull_request          go-lib.yml (content.yml where it called content.yml)
//   a file that runs on a schedule              go-nightly.yml
//   a file that calls go-release-proof, or a release-tier file      go-release-proof.yml
//                                               (a job with steps is an extra-checks task, up to 60 minutes)
//   a file run by hand whose one job is a hunt  go-flake-hunt.yml (test, count, race and systems read from
//                                               its go test line; a runner it does not take is left out, and
//                                               a job over its 10 minutes becomes shards)
//   release.yml                                 go-release.yml
//   public-text.yml                             public-text.yml
//
// The settings of an earlier call to the same preset are kept as they were. Every other job is one of:
//   - dropped, where the preset already does that work (each named, with the preset's job, in the notes);
//   - an `extra-checks` entry: the job's `run:` steps become a task in Taskfile.yml, on the job's runners,
//     with paths that run it on no fewer pull requests than the job ran on, and the input it waits for
//     named in the notes where one is owed;
//   - listed for a hand port, where the job holds something a task cannot (an action, a GitHub expression,
//     a service, a write to GitHub's files), so nothing is lost without a line saying so.
// A repository owns no CI: only a product check (a gate test, a contract, an explorer, a journey) becomes
// a task, named check-<job>, never ci-<anything>. A generic job (golangci-lint for each GOOS, a lint
// findings summary, a cross-build, a tool warm-up, or one that runs a .github/ci script or a ci-* task)
// is never moved. Where go-lib's input on main covers it, it is dropped and the input set from it:
// `lint-goos` from the systems it linted (linux kept), `build-targets` from the GOOS/GOARCH pairs it
// built, and any other line it ran named for a hand port. A tool warm-up is dropped, as tools are cached
// by the tools.lock route. Otherwise (a lint summary until lint-summary lands, a gap an input does not
// cover, a .github/ci script) it waits for what is owed for it, named, and its file stays as it is until
// then. No file is ever written under .github/ci.
// A file no preset fits (a dispatch tool, a reusable workflow of the repository's own) is left as it is,
// and the notes say why. Nothing here reads a secret or writes outside <checkout>. The presets' inputs
// and jobs are read from the .github/workflows of the birdtable/ci checkout this file is in.
//
// YAML is read through yq (mikefarah, v4): $YQ when it is set, or else the yq tools/callers/yq.lock pins
// for this system, fetched once into the user's cache and refused unless its sha256 is the pinned one.
// A yq that happens to be on PATH is never used: its version is nobody's choice.
import { readFileSync, writeFileSync, readdirSync, existsSync, realpathSync, statSync, mkdirSync, renameSync, chmodSync } from 'node:fs';
import { execFileSync } from 'node:child_process';
import { createHash } from 'node:crypto';
import { homedir } from 'node:os';
import { join, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';

const here = dirname(fileURLToPath(import.meta.url));
const ciRoot = join(here, '..', '..');

// ---- reading ----------------------------------------------------------------------------------------

let yqBin = process.env.YQ || '';

function yamlToJSON(file) {
  if (!yqBin) throw new Error('generate: no yq: set YQ, or run generate.mjs as a command, which fetches the pinned one');
  const out = execFileSync(yqBin, ['-o', 'json', '.', file], { encoding: 'utf8' });
  return JSON.parse(out || 'null');
}

// The yq yq.lock pins for this system: from the cache when its sha256 is the pinned one, else fetched
// from the release, checked, and only then put in the cache. Any other bytes are refused, not run.
async function pinnedYq() {
  const sys = { 'darwin/arm64': 'darwin_arm64', 'darwin/x64': 'darwin_amd64', 'linux/x64': 'linux_amd64', 'linux/arm64': 'linux_arm64', 'win32/x64': 'windows_amd64.exe' }[`${process.platform}/${process.arch}`];
  const lines = readFileSync(join(here, 'yq.lock'), 'utf8').split('\n').filter((l) => l && !l.startsWith('#')).map((l) => l.split(/\s+/));
  const row = sys && lines.find(([, asset]) => asset === `yq_${sys}`);
  if (!row) throw new Error(`generate: no yq: yq.lock pins none for ${process.platform}/${process.arch}; set YQ to a yq v4 binary`);
  const [version, asset, sum] = row;
  const sha = (bytes) => createHash('sha256').update(bytes).digest('hex');
  const cache = process.env.XDG_CACHE_HOME || (process.platform === 'win32' ? process.env.LOCALAPPDATA : '') || join(homedir(), '.cache');
  const dir = join(cache, 'birdtable-ci', `yq-${version}`);
  const bin = join(dir, asset);
  if (existsSync(bin)) {
    const got = sha(readFileSync(bin));
    if (got !== sum) throw new Error(`generate: refused: ${bin} is not the yq yq.lock pins (sha256 ${got}, want ${sum}); remove it and run again`);
    return bin;
  }
  const url = `https://github.com/mikefarah/yq/releases/download/v${version}/${asset}`;
  let bytes;
  try {
    const res = await fetch(url);
    if (!res.ok) throw new Error(`HTTP ${res.status}`);
    bytes = Buffer.from(await res.arrayBuffer());
  } catch (e) {
    throw new Error(`generate: no yq: fetching ${url} failed (${e.message}); set YQ to a yq v${version} binary, or run where github.com answers`);
  }
  const got = sha(bytes);
  if (got !== sum) throw new Error(`generate: refused: ${url} has sha256 ${got}, not the ${sum} yq.lock pins`);
  mkdirSync(dir, { recursive: true });
  const part = `${bin}.${process.pid}.part`;
  writeFileSync(part, bytes);
  chmodSync(part, 0o755);
  renameSync(part, bin);
  console.error(`generate: yq v${version} fetched to ${bin}, sha256 as yq.lock pins`);
  return bin;
}

// ---- writing YAML -----------------------------------------------------------------------------------

function scalar(v) {
  if (typeof v === 'boolean' || typeof v === 'number') return String(v);
  if (v === null || v === undefined) return "''";
  const s = String(v);
  if (/^[A-Za-z0-9_./@-]+$/.test(s) && !/^(true|false|null|yes|no|on|off|~|[0-9.]+)$/i.test(s)) return s;
  return `'${s.replace(/'/g, "''")}'`;
}

// key: value, at indent; a multi-line string as a block.
function entry(indent, key, v) {
  const pad = ' '.repeat(indent);
  if (typeof v === 'string' && v.includes('\n')) {
    const body = v.replace(/\n$/, '');
    const chomp = v.endsWith('\n') ? '|' : '|-';
    return `${pad}${key}: ${chomp}\n${body.split('\n').map((l) => (l ? `${pad}  ${l}` : '')).join('\n')}\n`;
  }
  return `${pad}${key}: ${scalar(v)}\n`;
}

// key: value at indent, for what a trigger holds: maps, lists of scalars, lists of maps (schedule).
function emit(indent, key, v) {
  const pad = ' '.repeat(indent);
  if (v === null || v === undefined || (typeof v === 'object' && !Array.isArray(v) && !Object.keys(v).length)) return `${pad}${key}:\n`;
  if (Array.isArray(v)) {
    if (v.every((x) => x === null || typeof x !== 'object')) return `${pad}${key}: [${v.map(scalar).join(', ')}]\n`;
    return `${pad}${key}:\n` + v.map((x) => `${pad}  - ${Object.entries(x).map(([k, y]) => emit(indent + 4, k, y)).join('').slice(indent + 4)}`).join('');
  }
  if (typeof v === 'object') return `${pad}${key}:\n` + Object.entries(v).map(([k, y]) => emit(indent + 2, k, y)).join('');
  return entry(indent, key, v);
}

// ---- what each job becomes --------------------------------------------------------------------------

// Jobs whose work the preset already does, by the name the libraries gave them.
const SAME = {
  'go-lib': {
    scope: 'go-lib selects what a change reaches (`select`)',
    changes: 'go-lib selects what a change reaches (`select`)',
    decide: "go-lib's proof and tree-proof",
    baseline: 'withdrawn: a red main is fixed, not excused',
    'proof-linked': "go-lib's proof",
    proved: "go-lib's proof",
    verdict: 'written again: the verdict action',
  },
  'go-nightly': {
    moved: "go-nightly's `only-if-moved`",
    gate: "go-nightly's gate",
    plan: "go-nightly's run plan",
    test: "go-nightly's unit and os legs (`os-pr`, `os-extra`)",
    arch: "go-nightly's os legs (`os-extra`)",
    systems: "go-nightly's os legs (`os-pr`, `os-extra`)",
    os: "go-nightly's os legs (`os-pr`, `os-extra`)",
    shuffle: "go-nightly's unit legs, which shuffle",
    fuzz: "go-nightly's fuzz, each target for `fuzztime`",
    race: "go-nightly's race (`race`)",
    live: "go-nightly's live tests (`live-tags`)",
    licences: "go-nightly's deps",
    report: 'written again: the nightly-report action',
    keeper: 'written again: the nightly-report action',
    verdict: 'written again: the verdict action',
  },
};

// A Linux-only govulncheck in a nightly is go-nightly's deps; one on more systems waits for vuln-goos.
function nightlyVulnIsDeps(job, systems) {
  return /govulncheck|^vuln$/.test(job) && systems.every((s) => s.startsWith('ubuntu'));
}

const QUIET_ACTIONS = [
  /^actions\/checkout@/,
  /^actions\/setup-go@/,
  /^actions\/cache(\/(restore|save))?@/,
  /^birdtable\/(\.github\/\.github|ci)\/actions\/setup-go-lib(\/save)?@/,
];

function isHunt(name, job) {
  return /(^|-)(hunt|flake|repeat)$/.test(name) || /inputs\.os/.test(String(job['runs-on'] ?? ''));
}

// A generic CI job, which a repository does not own, as { input, what }: the go-lib input that takes it
// (null where none is named yet) and what the job is. Null for a product check. lint-goos and
// cross-build (go-lib's build-targets) are inputs on main; lint-summary is owed until --pending names
// it; a tool warm-up is no input's, as tools are cached by the tools.lock route.
function genericOf(name, job) {
  const steps = job.steps ?? [];
  const run = steps.map((s) => String(s.run ?? '')).join('\n');
  const envs = JSON.stringify([job.env ?? {}, ...steps.map((s) => s.env ?? {})]);
  const perGoos = Object.keys(job.strategy?.matrix ?? {}).some((k) => /^goos$/i.test(k)) || /\bGOOS=/.test(run) || /"GOOS":/.test(envs);
  const lint = /golangci-lint/.test(run);
  if (/warm/i.test(name) || /\bci-warm\b/.test(run)) return { input: 'tool-cache', what: 'a tool warm-up' };
  if ((/lint/i.test(name) && /summary/i.test(name)) || (lint && /GITHUB_STEP_SUMMARY/.test(run))) return { input: 'lint-summary', what: 'a lint findings summary' };
  if (lint && perGoos) return { input: 'lint-goos', what: 'golangci-lint for each GOOS' };
  if (VET_BUILD.test(run) && perGoos) return { input: 'cross-build', what: 'a cross-build' };
  const own = run.match(/(?:^|[\s"'/])(\.github\/ci\/[\w./-]+)/m) ?? run.match(/\btask\s+(ci-[\w:-]+)/);
  if (own) return { input: null, what: `\`${own[1]}\`, CI of the repository's own` };
  return null;
}

// The GOOS/GOARCH pairs one job's own loops and literals build or vet.
function pairsOfJob(job) {
  const run = (job.steps ?? []).map((s) => String(s.run ?? '')).join('\n');
  const pairs = [...run.matchAll(/\bfor\s+\w+\s+in\s+([^;\n]+)/g)].flatMap((m) => m[1].trim().split(/\s+/).filter((w) => PAIR.test(w)));
  for (const m of run.matchAll(/GOOS=([a-z0-9]+)\s+GOARCH=([a-z0-9]+)/g)) pairs.push(`${m[1]}/${m[2]}`);
  return pairs;
}

// The GOOS values one job lints or builds for: its matrix's goos, GOOS=<literal> in its runs or env, and
// the words of a loop whose variable GOOS is set from. Only values go knows.
const GOOS = new Set(['aix', 'android', 'darwin', 'dragonfly', 'freebsd', 'illumos', 'ios', 'js', 'linux', 'netbsd', 'openbsd', 'plan9', 'solaris', 'wasip1', 'windows']);
function goosOfJob(job) {
  const run = (job.steps ?? []).map((s) => String(s.run ?? '')).join('\n');
  const out = new Set();
  const m = job.strategy?.matrix ?? {};
  for (const [k, v] of Object.entries(m)) if (/^goos$/i.test(k) && Array.isArray(v)) v.forEach((g) => out.add(String(g)));
  for (const inc of Array.isArray(m.include) ? m.include : []) for (const [k, v] of Object.entries(inc ?? {})) if (/^goos$/i.test(k)) out.add(String(v));
  for (const x of run.matchAll(/\bGOOS=["']?([a-z0-9]+)\b/g)) out.add(x[1]);
  if (/\bGOOS=["']?\$/.test(run)) for (const f of run.matchAll(/\bfor\s+\w+\s+in\s+([^;\n]+)/g)) f[1].trim().split(/\s+/).forEach((w) => out.add(w.split('/')[0]));
  for (const env of [job.env ?? {}, ...(job.steps ?? []).map((s) => s.env ?? {})]) if (typeof env.GOOS === 'string') out.add(env.GOOS);
  return [...out].filter((g) => GOOS.has(g)).sort();
}

// The commands of a job's runs that are neither its generic work (a command `work` matches) nor bare
// shell around it (cd, export, echo, set, a loop's head, do, done): what a drop as an input would
// lose, for the notes to name. Each line is split into its commands on newlines, &&, ||, ; and |, so
// a test chained after the build, or after a cd, is named as well. echo, export and set are bare only
// when they run nothing: one holding $( or a backtick is named. Every uses: step is named too, but the
// checkout, Go and cache set-up the preset does itself.
function otherLines(job, work) {
  const shell = /^(#.*|for\s.*|do|done|fi|then|else|set(\s.*)?|export\s.*|echo(\s.*)?|cd(\s.*)?|\{|\}|[\w-]+\(\)\s*\{?|true|:)?$/;
  const runs = (c) => c.includes('$(') || c.includes('`');
  const cmds = (job.steps ?? []).flatMap((s) => String(s.run ?? '').split(/\n|&&|\|\||;|\|/))
    .map((c) => c.trim().replace(/^(do|then|else)\s+/, '').trim());
  const uses = (job.steps ?? []).filter((s) => s.uses && !QUIET_ACTIONS.some((re) => re.test(s.uses)))
    .map((s) => `uses: ${s.uses}${s.with ? ` with ${JSON.stringify(s.with)}` : ''}`);
  return [...new Set([...cmds.filter((c) => (runs(c) || !shell.test(c)) && !work.test(c)), ...uses])];
}

function systemsOf(job, flags) {
  const ro = job['runs-on'];
  if (typeof ro === 'string' && !ro.includes('${{')) return [ro];
  if (typeof ro === 'string' && /\$\{\{\s*matrix\.os\s*\}\}/.test(ro)) {
    const m = job.strategy?.matrix ?? {};
    const list = [...(Array.isArray(m.os) ? m.os : []), ...((m.include ?? []).map((i) => i.os).filter(Boolean))];
    if (list.length) return [...new Set(list)];
  }
  flags.push(`runs-on \`${JSON.stringify(ro)}\`: read as ubuntu-latest`);
  return ['ubuntu-latest'];
}

// The systems a govulncheck job scanned: its matrix's goos values, or its runners' systems, and any
// GOOS=<literal> in its runs; Linux always, as the preset's deps ran it before vuln-goos. Null where a
// runner names no system the generator knows.
const RUNNER_GOOS = { ubuntu: 'linux', windows: 'windows', macos: 'darwin' };
function vulnGoosOf(job) {
  const m = job.strategy?.matrix ?? {};
  const out = new Set(['linux']);
  const listed = [...(Array.isArray(m.goos) ? m.goos : []), ...(m.include ?? []).map((i) => i.goos).filter(Boolean)];
  listed.forEach((g) => out.add(String(g)));
  if (!listed.length) {
    for (const r of systemsOf(job, [])) {
      const g = RUNNER_GOOS[r.split('-')[0]];
      if (!g) return null;
      out.add(g);
    }
  }
  const runs = (job.steps ?? []).map((st) => st.run ?? '').join('\n');
  for (const [, g] of runs.matchAll(/\bGOOS=([a-z0-9]+)\b/g)) out.add(g);
  return [...out].sort();
}

// The module folders a govulncheck job's runs name with -C.
function vulnDirsOf(job) {
  const runs = (job.steps ?? []).map((st) => st.run ?? '').filter((r) => /govulncheck/.test(r)).join('\n');
  return [...new Set([...runs.matchAll(/\s-C\s+['"]?([^\s'"]+)/g)].map((x) => x[1].replace(/^\.\//, '')))];
}

// A step that runs after an earlier step failed: GitHub's always(), !cancelled(), failure(), or
// success() || failure(). A job with such a step, or a continue-on-error one, runs on past a red step
// and is red at the end, so its task does the same and never stops at the first failure.
const AFTER_RED = /^\s*(?:\$\{\{\s*)?(always\(\)|!\s*cancelled\(\)|failure\(\)|success\(\)\s*\|\|\s*failure\(\)|failure\(\)\s*\|\|\s*success\(\))\s*(?:\}\})?\s*$/;

// The steps of a job that runs on past a red step, as one command: each step in a subshell of its own
// under set -e (as GitHub's bash -e runs a step), a red step marks the task red and the steps after it
// run as GitHub would run them, and the task's status is red at the end when any step was.
function runAll(steps) {
  let s = 'set +e\nfailed=0\n';
  for (const st of steps) {
    const label = st.label.replace(/[^\w .,:\/'-]/g, '_');
    const guard = st.when === 'always' ? '' : st.when === 'failure' ? 'if [ "$failed" = 1 ]; then\n' : 'if [ "$failed" = 0 ]; then\n';
    s += `# ${label}\n${guard}(\n  set -e\n${st.run.replace(/\n$/, '').split('\n').map((l) => (l ? `  ${l}` : '')).join('\n')}\n)\n`;
    s += st.coe
      ? `[ $? -eq 0 ] || echo "${label} failed, and may (continue-on-error)" >&2\n`
      : `[ $? -eq 0 ] || { echo "${label} failed: the steps after it run, and the task is red at the end" >&2; failed=1; }\n`;
    if (guard) s += 'fi\n';
  }
  return `${s}exit "$failed"\n`;
}

// A job's run steps as one task; what a task cannot hold goes to flags.
function taskOf(file, name, job, wfEnv, wfDefaults) {
  const flags = [];
  const env = {};
  const addEnv = (src, where) => {
    for (const [k, v] of Object.entries(src ?? {})) {
      if (String(v).includes('${{')) { flags.push(`env ${k} (${where}) is a GitHub expression: \`${v}\``); continue; }
      if (k in env && env[k] !== String(v)) flags.push(`env ${k} differs between steps: \`${env[k]}\` kept, \`${v}\` (${where})`);
      else env[k] = String(v);
    }
  };
  addEnv(wfEnv, 'workflow');
  addEnv(job.env, 'job');
  for (const key of ['services', 'container']) if (job[key]) flags.push(`job \`${key}:\`, which a task does not start`);
  const dims = Object.keys(job.strategy?.matrix ?? {}).filter((k) => !['os', 'include', 'exclude'].includes(k));
  if (dims.length) flags.push(`a matrix over ${dims.map((d) => `\`${d}\``).join(', ')}, which the task runs once: loop over it in the task, or split it`);
  const cmds = [];
  const steps = [];
  const baseDir = job.defaults?.run?.['working-directory'] ?? wfDefaults?.run?.['working-directory'];
  const baseShell = job.defaults?.run?.shell ?? wfDefaults?.run?.shell;
  for (const [i, st] of (job.steps ?? []).entries()) {
    const label = st.name ? `step '${st.name}'` : `step ${i + 1}`;
    if (st.uses) {
      // go-lib checks out the caller alone: a checkout of another repository is the job's own.
      const other = /^actions\/checkout@/.test(st.uses) ? st.with?.repository : undefined;
      if (other !== undefined && !/^\$\{\{\s*github\.repository\s*\}\}$/.test(String(other))) {
        flags.push(`${label} checks out \`${other}\`, which go-lib's checkout does not: port it by hand`);
        continue;
      }
      if (!QUIET_ACTIONS.some((re) => re.test(st.uses))) flags.push(`${label}: \`uses: ${st.uses}\`${st.with ? ` with ${JSON.stringify(st.with)}` : ''}`);
      continue;
    }
    if (st.run === undefined) continue;
    const after = st.if === undefined ? null : String(st.if).match(AFTER_RED)?.[1];
    if (st.if !== undefined && !after) flags.push(`${label} runs only \`if: ${st.if}\``);
    const coe = st['continue-on-error'];
    if (st['timeout-minutes'] !== undefined) flags.push(`${label} has timeout-minutes ${st['timeout-minutes']}, which the task does not keep: only the job's own does`);
    if (coe !== undefined && coe !== true && coe !== false) flags.push(`${label} has \`continue-on-error: ${coe}\``);
    const shell = st.shell ?? baseShell;
    if (shell && !/^(bash|sh)\b/.test(shell)) flags.push(`${label} runs in \`${shell}\``);
    addEnv(st.env, label);
    let run = String(st.run);
    if (run.includes('${{')) flags.push(`${label} holds a GitHub expression`);
    if (/GITHUB_(OUTPUT|ENV|PATH|STEP_SUMMARY)/.test(run)) flags.push(`${label} writes a GitHub file ($GITHUB_OUTPUT, $GITHUB_ENV, $GITHUB_PATH or $GITHUB_STEP_SUMMARY)`);
    // GitHub runs an explicit `shell: bash` as `bash -eo pipefail {0}`; Task sets errexit, not pipefail.
    if (String(shell ?? '').trim() === 'bash') run = `set -o pipefail\n${run}`;
    const dir = st['working-directory'] ?? baseDir;
    if (dir) run = `cd ${dir}\n${run}`;
    cmds.push(run.endsWith('\n') ? run : `${run}\n`);
    steps.push({ label, run, coe: coe === true, when: !after ? 'success' : /^failure\(\)$/.test(after) ? 'failure' : 'always' });
  }
  // A job that runs on past a red step keeps doing so: one command, each step in it as GitHub ran it.
  if (steps.some((st) => st.coe || st.when !== 'success')) cmds.splice(0, cmds.length, runAll(steps));
  if (!cmds.length) flags.push('no `run:` step: nothing for the task to run');
  // Task renders a cmd or env value holding `{{` as a Go template, and a missing key as "": `go list -f
  // '{{.Dir}}'` would list nothing. Each `{{` is written as the template that prints it.
  const literal = (s) => s.replaceAll('{{', '{{"{{"}}');
  for (const k of Object.keys(env)) env[k] = literal(env[k]);
  return { env, cmds: cmds.map(literal), flags, desc: `${file}'s ${name} job, as birdtable/ci tools/callers moved it` };
}

// ---- reading one repository -------------------------------------------------------------------------

function presetCall(job) {
  const m = String(job.uses ?? '').match(/^birdtable\/(ci|\.github)\/\.github\/workflows\/([\w-]+)\.yml@(\S+)$/);
  return m ? { repo: m[1], preset: m[2], ref: m[3], with: job.with ?? {} } : null;
}

function kindOf(name, wf) {
  const on = wf.on ?? wf.true ?? {};
  const triggers = typeof on === 'string' ? [on] : Array.isArray(on) ? on : Object.keys(on);
  const calls = Object.values(wf.jobs ?? {}).map(presetCall).filter(Boolean).map((c) => c.preset);
  if (calls.includes('public-text') || name === 'public-text.yml') return 'public-text';
  if (triggers.includes('workflow_call')) return null;
  if (calls.includes('go-release-proof') || /^release-tier\.ya?ml$/.test(name)) return 'go-release-proof';
  if (/^release\.ya?ml$/.test(name)) return 'go-release';
  // A file run by hand alone whose every job is a hunt is a go-flake-hunt caller.
  const jobs = Object.values(wf.jobs ?? {});
  if (triggers.length && triggers.every((t) => t === 'workflow_dispatch') && jobs.length && jobs.every((j) => !j.uses && isHunt(Object.keys(wf.jobs).find((k) => wf.jobs[k] === j), j))) return 'go-flake-hunt';
  if (triggers.includes('pull_request')) return calls.includes('content') ? 'content' : 'go-lib';
  if (triggers.includes('schedule')) return 'go-nightly';
  return null;
}

function triggersOf(wf) {
  const on = wf.on ?? wf.true ?? {};
  return typeof on === 'string' ? { [on]: null } : Array.isArray(on) ? Object.fromEntries(on.map((t) => [t, null])) : on;
}

// A pull request runs a moved go-lib entry on no fewer changes than it ran the old job: go-lib runs an
// entry without paths only when a change reaches code, so every entry names paths. They are the file's
// own pull_request paths where go-lib's globs read them the same (a plain glob: * in a folder, ** across
// folders), and every file otherwise: go-lib's globs take no exclusion, and a job's if: is no glob.
const PLAIN_GLOB = /^(?!\/)[\w./*-]+$/;
function pathsOf(wf, job, flags) {
  const pr = triggersOf(wf).pull_request;
  const own = pr && typeof pr === 'object' ? pr : {};
  const globs = [own.paths ?? []].flat().map(String);
  const every = 'its entry runs on every pull request (`paths: ["**"]`)';
  if (job.if !== undefined && !AFTER_RED.test(String(job.if))) flags.push(`the job ran only \`if: ${job.if}\`, and ${every}: narrow \`paths\` only to the same changes, and name it`);
  if ('paths-ignore' in own) { flags.push(`pull_request's paths-ignore has no form in go-lib's globs, so ${every}`); return ['**']; }
  if (globs.length && globs.every((g) => PLAIN_GLOB.test(g))) return globs;
  if (globs.length) flags.push(`pull_request's paths (${globs.map((g) => '`' + g + '`').join(', ')}) hold globs go-lib reads otherwise, so ${every}`);
  return ['**'];
}

// A preset as this checkout's main has it: its inputs and jobs.
const presetDocs = {};
// go-lib's extra-checks: a job has at most this many minutes (go-lib/settings.sh, docs/go-lib.md).
const EXTRA_MINUTES = 10;
// The labels GitHub hosts, the list go-lib's settings check reads (go-lib/settings.sh).
const HOSTED = new Set(readFileSync(join(ciRoot, 'go-lib', 'hosted-runners.txt'), 'utf8').split(/\r?\n/).filter((l) => l && !l.startsWith('#')));
const PROOF_EXTRA_MINUTES = 60;

function presetDoc(name) {
  presetDocs[name] ??= yamlToJSON(join(ciRoot, '.github', 'workflows', `${name}.yml`)) ?? {};
  return presetDocs[name];
}

// A job that cuts a release or publishes: a release is never dropped, and never moved into a task.
const PUBLISH_RUN = /\bgoreleaser\b|\bgh\s+release\s+(create|upload|edit)\b|\b(npm|cargo)\s+publish\b|\bdocker\s+push\b/;
const PUBLISH_ACTION = /^(goreleaser\/goreleaser-action|softprops\/action-gh-release|ncipollo\/release-action)@/;
function publishes(name, job) {
  return /^(release|publish)$/.test(name) ||
    (job.steps ?? []).some((st) => PUBLISH_ACTION.test(st.uses ?? '') || PUBLISH_RUN.test(String(st.run ?? '')));
}

const list = (xs) => xs.map((x) => `\`${x}\``).join(', ');

// The triggers each kind of caller carries from its file, as they were written.
const CARRIED = {
  'go-lib': ['push', 'pull_request', 'merge_group', 'schedule', 'workflow_dispatch'],
  content: ['push', 'pull_request', 'merge_group', 'schedule', 'workflow_dispatch'],
  'go-nightly': ['schedule', 'workflow_dispatch'],
  'go-release-proof': ['push', 'workflow_dispatch'],
  'go-release': ['push', 'workflow_dispatch'],
  'public-text': ['push', 'pull_request', 'workflow_dispatch'],
  'go-flake-hunt': ['workflow_dispatch'],
};

// A caller's on: block, from its file's own triggers: { text, blocks, lines }. A trigger the caller cannot
// carry is a block, so the file stays as it is. A private repository's test caller runs on pull_request
// alone, and any other caller of one by workflow_dispatch alone, with the file's inputs.
// The preset's pull_request types, and any other type the file ran on: a caller but the test caller,
// whose on: is skein's (actions/verdict/test-caller.yml), never drops a trigger.
function prTypes(t, base) {
  const own = [t.pull_request?.types ?? []].flat().map(String);
  return `  pull_request:\n    types: [${[...base, ...own.filter((x) => !base.includes(x))].join(', ')}]\n`;
}

function triggersFor(file, kind, wf, priv) {
  const t = triggersOf(wf);
  const out = { text: 'on:\n', blocks: [], lines: [] };
  const dispatch = t.workflow_dispatch ?? null;
  if (priv && (kind === 'go-lib' || kind === 'content')) {
    // Its file ran on pull_request (kindOf), and it keeps that alone: own-ci refuses a run by hand beside a
    // verdict on a pull request.
    out.text += '  pull_request:\n';
    const filters = Object.keys(t.pull_request ?? {});
    if (filters.length) out.lines.push(`\`${file}\`: pull_request's ${list(filters)} ${filters.length === 1 ? 'is' : 'are'} not carried: the caller runs on every pull request, and ${kind}'s select picks what a change reaches.`);
    const gone = Object.keys(t).filter((k) => k !== 'pull_request');
    if (gone.length) out.lines.push(`\`${file}\`: ${list(gone)} ${gone.length === 1 ? 'is' : 'are'} not carried: a private repository's test caller runs on pull_request alone (birdtable/ci docs/own-ci.md).`);
    return out;
  }
  if (priv) {
    const gone = Object.keys(t).filter((k) => k !== 'workflow_dispatch');
    out.text += emit(2, 'workflow_dispatch', dispatch);
    if (gone.length) out.lines.push(`\`${file}\`: a private repository's workflow runs only when a person starts it, so ${list(gone)} ${gone.length === 1 ? 'is' : 'are'} not carried; workflow_dispatch is${dispatch?.inputs ? ', with its inputs' : ''}.`);
    return out;
  }
  const other = Object.keys(t).filter((k) => !CARRIED[kind].includes(k));
  if (other.length) out.blocks.push(`it also runs on ${list(other)}, which a ${kind} caller does not carry`);
  if (kind === 'go-lib' || kind === 'content') {
    // The test caller's on:, skein's, whatever the file had (actions/verdict/test-caller.yml): its ci
    // job's if: decides what runs, so a trigger the file had beyond these would run nothing.
    out.text = TEST_ON;
    out.lines.push(`\`${file}\`: a label alone starts no run. ci:full goes on before the last push, or the pull request goes to draft and ready again; a drain is opened as a draft, gets its labels, and is then marked ready.`);
    const filters = Object.keys(t.pull_request ?? {}).filter((k) => k !== 'types');
    if (filters.length) out.lines.push(`\`${file}\`: pull_request's ${list(filters)} ${filters.length === 1 ? 'filter is' : 'filters are'} not carried: the caller runs on every pull request, and ${kind}'s select picks what a change reaches.`);
    const gone = Object.keys(t).filter((k) => !['pull_request', 'merge_group', 'push'].includes(k));
    if (gone.length) out.lines.push(`\`${file}\`: ${list(gone)} ${gone.length === 1 ? 'is' : 'are'} not carried: a test caller runs on skein's triggers alone, and its ci job runs only on the merge queue, a drain's ready pull request or one labelled ci:full (birdtable/ci docs/own-ci.md).`);
    if (t.push && JSON.stringify(t.push) !== JSON.stringify({ branches: ['main'] })) out.lines.push(`\`${file}\`: its push trigger becomes a push to main, which runs nothing: a tag's release check is go-release's.`);
    return out;
  } else if (kind === 'go-nightly') {
    out.text += emit(2, 'schedule', t.schedule);
  } else if (kind === 'go-release-proof' || kind === 'go-release') {
    if (t.push && (t.push.branches || t.push['branches-ignore'])) out.blocks.push(`it also runs on pushes to branches, which a ${kind} caller does not carry`);
    if ('push' in t) out.text += emit(2, 'push', t.push);
  } else if (kind === 'public-text') {
    if ('push' in t) out.text += emit(2, 'push', t.push);
    out.text += prTypes(t, ['opened', 'edited', 'synchronize', 'reopened', 'ready_for_review']);
  }
  // Every caller but release's and public-text's can be started by hand; those two keep what they had.
  if ('workflow_dispatch' in t || !['go-release', 'public-text'].includes(kind)) out.text += emit(2, 'workflow_dispatch', dispatch);
  return out;
}

// ---- writing callers --------------------------------------------------------------------------------

const HEAD = (file, preset) =>
  `# .github/workflows/${file}: the ${preset} preset, written by birdtable/ci tools/callers from this file's\n` +
  `# earlier jobs. What each job does and every setting: birdtable/ci docs/${preset}.md\n`;

// The with: block. An entry the file's own call held with the same value (`written`, from writtenWith) is
// written back as it was, its comments with it; one whose value the move changed keeps its comments.
function withBlock(settings, written = {}) {
  const keys = Object.keys(settings);
  if (!keys.length) return '';
  const same = (a, b) => JSON.stringify(a) === JSON.stringify(b) || (typeof a !== 'object' && typeof b !== 'object' && String(a) === String(b));
  return '    with:\n' + keys.map((k) => {
    const was = written[k];
    if (was && same(was.value, settings[k])) return was.text;
    return (was?.comments.length ? `${was.comments.join('\n')}\n` : '') + entry(6, k, settings[k]);
  }).join('');
}

function extraChecksValue(entries) {
  const parts = entries.map((e) => JSON.stringify(e.systems.length === 1 && e.systems[0] === 'ubuntu-latest' && !e.timeout && !e.paths ? e.task : {
    task: e.task,
    ...(e.systems.length === 1 && e.systems[0] === 'ubuntu-latest' ? {} : { systems: e.systems }),
    ...(e.timeout ? { timeout: e.timeout } : {}),
    ...(e.paths ? { paths: e.paths } : {}),
  }));
  return parts.length ? `[${parts.join(', ')}]` : '';
}

// The test caller's shape, skein's: its on: as the file writes it, and the if: of its ci and verdict jobs.
const TEST_CALLER_FILE = join(ciRoot, 'actions', 'verdict', 'test-caller.yml');
// Read when a caller is written, once yq is found.
let testCaller = null;
const TEST_CALLER = (key) => (testCaller ??= yamlToJSON(TEST_CALLER_FILE))[key];
const TEST_ON = (() => {
  const text = readFileSync(TEST_CALLER_FILE, 'utf8');
  return text.slice(text.search(/^on:$/m), text.search(/^on-tags:$/m));
})();

// Whether a workflow's verdict step has `key: true`, so a caller written again keeps what the file had.
// The commit a workflow's step of the named birdtable/ci action is already at, which is kept: a pin is never moved.
const actionPin = (wf, action, dflt) => Object.values(wf?.jobs ?? {}).flatMap((j) => j.steps ?? []).map((s) => /^birdtable\/ci\/actions\/([\w-]+)@([0-9a-f]{40})$/.exec(s.uses ?? "")).find((m) => m?.[1] === action)?.[2] ?? dflt;
const verdictHas = (wf, key) => Object.values(wf?.jobs ?? {}).some((j) => (j.steps ?? []).some((s) => /actions\/verdict@/.test(s.uses ?? "") && String(s.with?.[key]) === "true"));

function verdictJob(pins, needs, proof, ownCi, cond = 'always()') {
  return `  verdict:\n    if: ${cond}\n    needs: [${needs.join(', ')}]\n    runs-on: ubuntu-latest\n    timeout-minutes: 5\n    steps:\n` +
    `      - uses: birdtable/ci/actions/verdict${atRef(pins.verdict)}\n        with:\n          needs: \${{ toJSON(needs) }}\n` +
    (proof ? '          proof: true\n' : '') +
    (ownCi ? '          own-ci: true\n' : '');
}

// Each workflow's text as its file holds it, so what a move keeps is written back as it was written:
// the same quoting, the same comments. A caller changes only what the move changes.
const SOURCE = new WeakMap();

// The standard concurrency block, from actions/verdict/concurrency.yml, the file own-ci
// judges every caller's `concurrency:` by. A caller is written with it whatever the file had, so one
// block, the same in every repository, says what a run cancels. A file's own block, where it differs, is
// named in the notes as replaced.
const STANDARD_FILE = join(ciRoot, 'actions', 'verdict', 'concurrency.yml');
const STANDARD_TEXT = readFileSync(STANDARD_FILE, 'utf8');
// The block names its groups for the file: @FILE@ is the file's name without .yml or .yaml.
const stemOf = (file) => file.replace(/\.ya?ml$/, '');
const concurrency = (file) =>
  "# birdtable/ci's standard concurrency block, skein's: a newer run of a drain's ready pull request, or of\n" +
  '# a pull request labelled ci:full, cancels the older one; no other run is ever cancelled, and each\n' +
  "# group starts with this file's name. What it reads: birdtable/ci docs/own-ci.md\n" +
  STANDARD_TEXT.slice(STANDARD_TEXT.search(/^concurrency:/m)).split('@FILE@').join(stemOf(file));

const standardFor = (file) => { const c = yamlToJSON(STANDARD_FILE).concurrency; return { ...c, group: c.group.split('@FILE@').join(stemOf(file)) }; };

// The note for a file whose own concurrency block the standard one replaces, or null.
function concurrencyNote(file, wf) {
  const own = wf?.concurrency;
  const std = yamlToJSON(STANDARD_FILE).concurrency;
  const want = { ...std, group: std.group.split('@FILE@').join(stemOf(file)) };
  if (own === undefined || JSON.stringify(own) === JSON.stringify(want)) return null;
  const was = own !== null && typeof own === 'object'
    ? `group \`${own.group}\`, cancel-in-progress \`${own['cancel-in-progress'] ?? false}\``
    : `group \`${own}\``;
  return `concurrency: \`${file}\`'s own block (${was}) is replaced by birdtable/ci's standard one (docs/own-ci.md), which cancels an older run only for a drain's ready pull request or one labelled ci:full, in groups named for the file`;
}

// The with: entries of the file's own call of `preset`, as written: key -> { value, comments, text },
// where comments are the comment lines just above the key and text is those with the key's own lines.
// Only a call written as a job's `uses:` at indent 4 with its entries at 6, as every caller is; any
// other shape gives none, and the entries are written afresh.
function writtenWith(wf, preset) {
  const job = Object.values(wf?.jobs ?? {}).find((j) => presetCall(j)?.repo === 'ci' && presetCall(j).preset === preset);
  if (!job?.with) return {};
  const lines = (SOURCE.get(wf) ?? '').split('\n');
  const indent = (l) => l.match(/^ */)[0].length;
  const u = lines.findIndex((l) => new RegExp(`^    uses:\\s*birdtable/ci/\\.github/workflows/${preset}\\.ya?ml@`).test(l));
  if (u < 0) return {};
  let w = u + 1;
  while (w < lines.length && !/^    with:\s*$/.test(lines[w])) {
    if (lines[w].trim() && indent(lines[w]) < 4) return {};
    w++;
  }
  const out = {};
  let pending = [];
  let cur = null;
  for (let i = w + 1; i < lines.length; i++) {
    const l = lines[i];
    if (l.trim() && indent(l) < 6) break;
    const key = l.match(/^ {6}([\w-]+):/);
    if (key) {
      cur = { value: job.with[key[1]], comments: pending, lines: [l] };
      out[key[1]] = cur;
      pending = [];
    } else if (/^ {6}#/.test(l)) pending.push(l);
    else if (cur && (l === '' || indent(l) > 6)) cur.lines.push(l);
  }
  for (const e of Object.values(out)) {
    while (e.lines.length > 1 && e.lines[e.lines.length - 1] === '') e.lines.pop();
    e.text = `${[...e.comments, ...e.lines].join('\n')}\n`;
  }
  return out;
}

// A ref as a uses: line ends in it, with `# main` where it is a commit; and a preset's and an action's line.
const atRef = (ref) => `@${ref}${/^[0-9a-f]{40}$/.test(ref) ? ' # main' : ''}`;
const usesOf = (preset, ref) => `birdtable/ci/.github/workflows/${preset}.yml${atRef(ref)}`;

// In a private repository skein's if:s would skip both jobs, and a skipped required check passes: there the
// call has none, and the verdict job has always() alone.
function goLibCaller(file, preset, wf, call, settings, pins, proof, on, priv) {
  const name = wf.name ?? file.replace(/\.ya?ml$/, '');
  return HEAD(file, preset) + `name: ${scalar(name)}\n` + on + concurrency(file) +
    'permissions:\n  contents: read\n' + (wf.permissions?.actions === 'read' ? '  actions: read\n' : '') +
    'jobs:\n  ci:\n' + (priv ? '' : '    if: ' + TEST_CALLER('ci-if') + '\n') +
    `    uses: ${usesOf(preset, call.ref)}\n` + withBlock(settings, writtenWith(wf, preset)) +
    verdictJob({ ...pins, verdict: actionPin(wf, 'verdict', pins.verdict) }, ['ci'], proof, verdictHas(wf, "own-ci"), priv ? '${{ always() }}' : TEST_CALLER('verdict-if'));
}

function nightlyCaller(file, wf, on, call, settings, pins) {
  const name = wf?.name ?? file.replace(/\.ya?ml$/, '');
  return HEAD(file, 'go-nightly') + `name: ${scalar(name)}\n` + on + concurrency(file) +
    'permissions:\n  contents: read\n  actions: read\n' +
    `jobs:\n  nightly:\n    uses: ${usesOf('go-nightly', call.ref)}\n` + withBlock(settings, writtenWith(wf, 'go-nightly')) +
    `  nightly-verdict:\n    if: always()\n    needs: nightly\n    runs-on: ubuntu-latest\n    steps:\n` +
    `      - uses: birdtable/ci/actions/verdict${atRef(actionPin(wf, 'verdict', pins.verdict))}\n        with:\n          needs: \${{ toJSON(needs) }}\n          proof: true\n` + (verdictHas(wf, "own-ci") ? "          own-ci: true\n" : "") +
    `  report:\n    if: always()\n    needs: nightly\n    runs-on: ubuntu-latest\n    permissions:\n      issues: write\n      actions: write\n    steps:\n` +
    `      - uses: birdtable/ci/actions/nightly-report${atRef(actionPin(wf, 'nightly-report', pins.report))}\n        with:\n` +
    '          result: ${{ needs.nightly.result }}\n          moved: ${{ needs.nightly.outputs.moved }}\n          unused-skips: ${{ needs.nightly.outputs.unused-skips }}\n          vuln: ${{ needs.nightly.outputs.vuln }}\n';
}

function proofCaller(file, wf, on, call, settings) {
  const name = wf.name ?? file.replace(/\.ya?ml$/, '');
  return HEAD(file, 'go-release-proof') + `name: ${scalar(name)}\n` + on + concurrency(file) +
    'permissions:\n  contents: read\n  actions: read\n' +
    `jobs:\n  proof:\n    uses: ${usesOf('go-release-proof', call.ref)}\n` + withBlock(settings, writtenWith(wf, 'go-release-proof'));
}

// go-flake-hunt's runners and its job's cap (docs/go-flake-hunt.md, Inputs): any other runner, macos-26-intel
// among them, is refused, and a hunt job has at most 10 minutes, so a longer hunt is shards.
const HUNT_RUNNERS = ['ubuntu-latest', 'windows-latest', 'macos-latest', 'macos-15-intel', 'ubuntu-24.04-arm', 'windows-11-arm'];
const HUNT_MINUTES = 10;

// One dispatch hunt job read as go-flake-hunt's inputs: { settings, lines } or { block } with the reason.
function huntSettings(name, job, wf) {
  const runs = (job.steps ?? []).map((s) => s.run).filter((r) => typeof r === 'string' && /\bgo test\b/.test(r));
  if (runs.length !== 1) return { block: `job \`${name}\` has ${runs.length || 'no'} \`go test\` step${runs.length === 1 ? '' : 's'}, and a go-flake-hunt call reads exactly one` };
  const run = runs[0];
  const lines = [];
  const pat = /-run[= ]("[^"]*"|'[^']*'|\S+)/.exec(run)?.[1]?.replace(/^(["'])(.*)\1$/, '$2');
  if (!pat) return { block: `job \`${name}\` runs every test, and go-flake-hunt hunts the tests \`test\` or \`find-task\` names` };
  const dispatched = Object.keys(triggersOf(wf).workflow_dispatch?.inputs ?? {}).includes('test');
  const settings = {};
  if (/^\$\{?TEST\}?$|^\$\{\{\s*(github\.event\.)?inputs\.test\s*\}\}$/.test(pat)) {
    if (!dispatched) return { block: `job \`${name}\` hunts \`${pat}\`, and the file has no \`test\` dispatch input to pass on` };
    settings.test = '${{ inputs.test }}';
  } else if (/\$[{(A-Za-z_]/.test(pat)) {
    return { block: `job \`${name}\` hunts \`${pat}\`, which names a variable the call cannot pass on: \`test\` takes the pattern itself` };
  } else settings.test = pat;
  let count = Number(/-count[= ](\d+)/.exec(run)?.[1] ?? 1);
  const flags = [];
  const wanted = systemsOf(job, flags);
  const systems = wanted.filter((s) => HUNT_RUNNERS.includes(s));
  const refused = wanted.filter((s) => !HUNT_RUNNERS.includes(s));
  if (refused.length) lines.push(`${name}: ${list(refused)} ${refused.length === 1 ? "isn't a go-flake-hunt runner" : "aren't go-flake-hunt runners"} (${list(HUNT_RUNNERS)}), so ${refused.length === 1 ? 'it is' : 'they are'} left out of \`systems\`: say if a hunt there is still wanted.`);
  if (!systems.length) return { block: `job \`${name}\` hunts only on ${list(wanted)}, none a go-flake-hunt runner` };
  if (flags.length) lines.push(`${name}: ${flags.join('; ')}.`);
  const minutes = Number(job['timeout-minutes'] ?? HUNT_MINUTES);
  let shards = 1;
  if (minutes > HUNT_MINUTES) {
    shards = Math.min(10, Math.ceil(minutes / HUNT_MINUTES));
    count = Math.ceil(count / shards);
    lines.push(`${name}: timeout-minutes ${minutes}, and a go-flake-hunt job has at most ${HUNT_MINUTES}: \`shards: ${shards}\` runs the tests \`count: ${count}\` times in each of ${shards} jobs per runner, ${shards * count} runs in all, so a shard runs ${HUNT_MINUTES} minutes at most.`);
  }
  if (count !== 100) settings.count = String(count);
  if (shards > 1) settings.shards = shards;
  if (systems.length !== 1 || systems[0] !== 'ubuntu-latest') settings.systems = JSON.stringify(systems).replace(/","/g, '", "');
  if (/\s-race\b/.test(run)) settings.race = true;
  const tags = /-tags[= ]("[^"]*"|'[^']*'|\S+)/.exec(run)?.[1]?.replace(/^(["'])(.*)\1$/, '$2');
  if (tags) settings.tags = tags.replace(/\s+/g, ',');
  return { settings, lines };
}

function huntCaller(file, wf, on, call, settings) {
  const name = wf.name ?? file.replace(/\.ya?ml$/, '');
  return HEAD(file, 'go-flake-hunt') + `name: ${scalar(name)}\n` + on + concurrency(file) +
    'permissions:\n  contents: read\n' +
    `jobs:\n  hunt:\n    uses: ${usesOf('go-flake-hunt', call.ref)}\n` + withBlock(settings, writtenWith(wf, 'go-flake-hunt'));
}

function releaseCaller(file, wf, on, call, settings) {
  const name = wf.name ?? file.replace(/\.ya?ml$/, '');
  return HEAD(file, 'go-release') + `name: ${scalar(name)}\n` + on + concurrency(file) +
    'permissions:\n  contents: read\n  actions: read\n' +
    `jobs:\n  release:\n    uses: ${usesOf('go-release', call.ref)}\n` + withBlock(settings, writtenWith(wf, 'go-release'));
}

// Every push is read, a draft's too, so the job has no if and the required public-text / public-text is
// always a run with a real result (birdtable/ci docs/public-text.md).
// Every public repository's caller holds the private names list and requires it: a run
// with no list is red. The secret is passed by name, never read here.
const publicTextCaller = (file, on, ref, settings, written) =>
  `# .github/workflows/${file}: birdtable/ci's public-text check, when the pull request is opened,\n` +
  '# edited, reopened or marked ready, and on every push to it, a draft\'s too.\n' +
  '# What it reads and why: birdtable/ci docs/public-text.md\n' +
  `name: public-text\n${on}${concurrency(file)}` +
  `permissions:\n  contents: read\njobs:\n  public-text:\n    uses: ${usesOf('public-text', ref)}\n` +
  withBlock({ ...settings, 'names-required': true }, written) +
  '    secrets:\n      names: ${{ secrets.PUBLIC_TEXT_NAMES }}\n';

// ---- the Taskfile -----------------------------------------------------------------------------------

function taskYAML(name, t) {
  let s = `  ${name}:\n` + entry(4, 'desc', t.desc);
  const envKeys = Object.keys(t.env);
  if (envKeys.length) s += '    env:\n' + envKeys.map((k) => entry(6, k, t.env[k])).join('');
  s += '    cmds:\n';
  for (const c of t.cmds) {
    const body = c.replace(/\n$/, '');
    s += `      - |\n${body.split('\n').map((l) => (l ? `        ${l}` : '')).join('\n')}\n`;
  }
  return s;
}

// The Taskfile with the moved tasks at its end, as { path, text, label }, or null with none to move.
// It refuses, before anything is written, a Taskfile it cannot add to at its end, or a name it holds.
function planTasks(dir, tasks) {
  if (!tasks.length) return null;
  const file = ['Taskfile.yml', 'Taskfile.yaml'].map((f) => join(dir, f)).find(existsSync);
  const block = tasks.map((t) => taskYAML(t.task, t)).join('\n');
  const intro = '\n  # The jobs birdtable/ci tools/callers moved out of the workflows, each run by go-lib\'s extra-checks.\n';
  if (!file) {
    return { path: join(dir, 'Taskfile.yml'), text: `version: '3'\n\ntasks:${intro}${block}`, label: 'Taskfile.yml (new)' };
  }
  const tf = yamlToJSON(file) ?? {};
  const keys = Object.keys(tf);
  const text = readFileSync(file, 'utf8');
  if (keys[keys.length - 1] !== 'tasks') throw new Error(`generate: ${file}: tasks is not its last key, so the moved tasks cannot be added at its end`);
  const taken = new Set(Object.keys(tf.tasks ?? {}));
  for (const t of tasks) if (taken.has(t.task)) throw new Error(`generate: ${file} already has a task ${t.task}`);
  return { path: file, text: `${text.replace(/\n*$/, '\n')}${intro}${block}`, label: file.endsWith('.yaml') ? 'Taskfile.yaml' : 'Taskfile.yml' };
}

// ---- one repository ---------------------------------------------------------------------------------

const NIGHTLY_FROM_PR = ['domains-file', 'race-file', 'live-paths', 'modules', 'os-pr', 'race', 'no-test-packages', 'task', 'fetch-depth', 'prepare', 'cleanup', 'deadline-scale', 'live-tags'];
const PROOF_FROM_PR = ['modules'];
const OS_EXTRA_DEFAULT = ['macos-latest', 'macos-15-intel', 'ubuntu-24.04-arm', 'windows-11-arm'];

// ---- build targets ----------------------------------------------------------------------------------

// The GOOS/GOARCH pairs a repository's own vet and build loops cover, from its Taskfile's tasks and the
// pull-request file's run steps: go-lib's build-matrix is that check, and builds nothing without the
// list. A loop over GOOS alone (the host's GOARCH) names no pair and is left to the notes.
const PAIR = /^[a-z0-9]+\/[a-z0-9]+$/;
const VET_BUILD = /\bgo(\s+-C\s+\S+)?\s+(vet|build)\b/;

function pairsOfFor(spec, vars) {
  if (Array.isArray(spec)) return spec.map(String).filter((s) => PAIR.test(s));
  if (spec?.matrix?.OS && spec?.matrix?.ARCH) return spec.matrix.OS.flatMap((os) => spec.matrix.ARCH.map((a) => `${os}/${a}`));
  if (spec?.var) {
    const v = vars[spec.var];
    const list = Array.isArray(v) ? v.map(String) : typeof v === 'string' ? v.trim().split(/\s+/) : [];
    return list.filter((s) => PAIR.test(s));
  }
  return [];
}

function buildTargetsOf(taskfile, prWf) {
  const found = new Map(); // pair -> where it was read
  const add = (pairs, where) => pairs.forEach((p) => found.has(p) || found.set(p, where));
  for (const [name, task] of Object.entries(taskfile?.tasks ?? {})) {
    const vars = { ...(taskfile.vars ?? {}), ...(task?.vars ?? {}) };
    for (const c of task?.cmds ?? []) {
      const cmd = typeof c === 'string' ? c : String(c?.cmd ?? '');
      if (!VET_BUILD.test(cmd) || !/GOOS=/.test(cmd)) continue;
      if (c?.for) add(pairsOfFor(c.for, vars), `Taskfile.yml's ${name}`);
      const lit = cmd.match(/GOOS=([a-z0-9]+)\s+GOARCH=([a-z0-9]+)/);
      if (lit) add([`${lit[1]}/${lit[2]}`], `Taskfile.yml's ${name}`);
    }
  }
  for (const [name, job] of Object.entries(prWf?.jobs ?? {})) {
    for (const s of job.steps ?? []) {
      const run = String(s.run ?? '');
      if (!VET_BUILD.test(run) || !/GOOS=/.test(run)) continue;
      for (const m of run.matchAll(/\bfor\s+\w+\s+in\s+([^;\n]+)/g)) add(m[1].trim().split(/\s+/).filter((w) => PAIR.test(w)), `the ${name} job`);
    }
  }
  return found;
}

// A workflow kept as it is, whatever kept it, whose every job already calls a birdtable/ci preset (or is the verdict step)
// is a caller written by hand: it takes the standard concurrency block and nothing else changes, so
// own-ci reads its block as the one every caller has. Its text is returned, or null where it is no such
// caller or already has the block.
function standardBlockOnly(file, wf) {
  const jobs = Object.values(wf?.jobs ?? {});
  const thin = jobs.length > 0 && jobs.every((j) => presetCall(j)?.repo === 'ci' || (j.steps ?? []).some((st) => /^birdtable\/ci\/actions\/(verdict|nightly-report)@/.test(st.uses ?? '')));
  if (!thin || JSON.stringify(wf.concurrency) === JSON.stringify(standardFor(file))) return null;
  const lines = (SOURCE.get(wf) ?? '').split('\n');
  const at = lines.findIndex((l) => /^concurrency:/.test(l));
  if (at >= 0) {
    let end = at + 1;
    while (end < lines.length && (/^\s+\S/.test(lines[end]) || lines[end] === '')) end++;
    while (end > at + 1 && lines[end - 1] === '') end--;
    let from = at;
    while (from > 0 && /^#/.test(lines[from - 1])) from--;
    lines.splice(from, end - from);
    var put = from;
  } else {
    put = lines.findIndex((l) => /^(permissions|jobs):/.test(l));
    if (put < 0) return null;
  }
  lines.splice(put, 0, ...concurrency(file).trimEnd().split('\n'));
  return lines.join('\n');
}

export function generate(dir, { leave = [], pending = [], private: priv = false, pin: presetPin } = {}) {
  if (presetPin !== undefined && !/^[0-9a-f]{40}$/.test(presetPin)) throw new Error('generate: --pin wants a 40-hex commit of birdtable/ci main; leave it out to call at main');
  for (const p of pending) if (!/^[\w-]+:[\w-]+$/.test(p)) throw new Error(`generate: --pending ${p}: want <preset>:<input>`);
  const hasInput = (preset, input) => pending.includes(`${preset}:${input}`) || input in (presetDoc(preset).on?.workflow_call?.inputs ?? {});
  const wfDir = join(dir, '.github', 'workflows');
  const files = readdirSync(wfDir).filter((f) => /\.ya?ml$/.test(f)).sort();
  const pins = { verdict: 'main', report: 'main' };
  const notes = { files: [], extra: [], dropped: [], hand: [], left: [], owed: new Set(), lines: [] };
  const tasks = [];
  const written = {};
  const wfs = Object.fromEntries(files.map((f) => [f, yamlToJSON(join(wfDir, f))]));
  for (const f of files) if (wfs[f] && typeof wfs[f] === 'object') SOURCE.set(wfs[f], readFileSync(join(wfDir, f), 'utf8'));
  const goMod = existsSync(join(dir, 'go.mod'));
  const noShell = noShellTaskfile(dir);

  // One file per role. The pull-request role goes to test.yml, then ci.yml, then the first such file,
  // a file left by --leave included: that file keeps the role, and any other pull-request file is left.
  // The nightly role goes to nightly.yml, then daily.yml, then the first scheduled file; a hunt is no
  // nightly.
  const kinds = Object.fromEntries(files.map((f) => [f, kindOf(f, wfs[f])]));
  const why = {};
  const pick = (names, all) => names.map((n) => all.find((f) => f === n)).find(Boolean) ?? all[0];
  const prRole = pick(['test.yml', 'ci.yml'], files.filter((f) => ['go-lib', 'content'].includes(kinds[f])));
  for (const f of files) {
    if (leave.includes(f)) { kinds[f] = null; why[f] = 'left by --leave'; continue; }
    if (/hunt|flake/.test(f) && kinds[f] === 'go-nightly') { kinds[f] = null; why[f] = 'a flake hunt on a schedule: owed go-flake-hunt'; notes.owed.add('go-flake-hunt'); continue; }
    if (['go-lib', 'content'].includes(kinds[f]) && f !== prRole) { kinds[f] = null; why[f] = `a second pull_request file; ${prRole} is the pull-request caller`; }
  }
  const nightlyRole = pick(['nightly.yml', 'daily.yml'], files.filter((f) => kinds[f] === 'go-nightly'));
  for (const f of files) if (kinds[f] === 'go-nightly' && f !== nightlyRole) { kinds[f] = null; why[f] = `a second scheduled file; ${nightlyRole} is the go-nightly caller`; }
  const prFile = prRole && kinds[prRole] ? prRole : null;
  const prCall = prFile ? Object.values(wfs[prFile].jobs ?? {}).map(presetCall).find((c) => c && ['go-lib', 'content'].includes(c.preset)) : null;
  const nightlyFiles = nightlyRole ? [nightlyRole] : [];
  const publicText = files.some((f) => kinds[f] === 'public-text');
  // A pin is never moved: a file's own call keeps its ref; a file with none takes the commit the repository's
  // other calls are pinned at, or main. A private repository's call at a branch moves to --pin, or main, as a drop.
  const HEX = /^[0-9a-f]{40}$/;
  const repoPin = files.flatMap((f) => Object.values(wfs[f].jobs ?? {}).map(presetCall)).find((c) => c?.repo === 'ci' && HEX.test(c.ref))?.ref;
  const ownCall = (file, preset) => Object.values(wfs[file].jobs ?? {}).map(presetCall).find((c) => c?.repo === 'ci' && c.preset === preset);
  const refFor = (file, own, acc) => {
    let ref = own ?? repoPin ?? 'main';
    if (priv && !HEX.test(ref)) ref = presetPin ?? 'main';
    if (own && own !== ref) acc.dropped.push({ file, job: 'uses', why: `its pin @${own} moves to @${ref.slice(0, 8)}: ${presetPin ? '--pin asked for it' : 'a preset is called at main or a commit of main'}` });
    return ref;
  };
  const taskNames = new Set();

  // What one file comes to, kept apart until the file is known to drop nothing. A block is a reason the
  // file stays as it is; leftOwed is the input it waits for.
  const fresh = () => ({ dropped: [], hand: [], extra: [], tasks: [], lines: [], owed: new Set(), blocks: [], leftOwed: new Set(), unrun: [], vuln: null });
  const block = (acc, reason, owed) => { acc.blocks.push(reason); if (owed) acc.leftOwed.add(owed); };
  const finish = (file, acc, text, row) => {
    if (acc.blocks.length) {
      const own = standardBlockOnly(file, wfs[file]);
      if (own) { written[file] = own; notes.lines.push(concurrencyNote(file, wfs[file]) ?? `concurrency: \`${file}\` takes birdtable/ci's standard block (docs/own-ci.md); nothing else of it changes`); }
      notes.left.push({ file, why: `kept as it is, since a caller would drop work: ${acc.blocks.join('; ')}` });
      acc.leftOwed.forEach((o) => notes.owed.add(o));
      return;
    }
    acc.tasks.forEach((t) => taskNames.add(t.task));
    tasks.push(...acc.tasks);
    notes.dropped.push(...acc.dropped);
    notes.hand.push(...acc.hand);
    notes.extra.push(...acc.extra);
    notes.lines.push(...acc.lines);
    acc.owed.forEach((o) => notes.owed.add(o));
    written[file] = text;
    notes.files.push(row);
  };
  const nameTask = (acc, base) => {
    const taken = (n) => taskNames.has(n) || acc.tasks.some((t) => t.task === n);
    let n = base;
    for (let i = 2; taken(n); i++) n = `${base}-${i}`;
    return n;
  };

  // vuln-goos from the govulncheck jobs sortJobs dropped; a module they scanned that modules leaves out
  // is a hand port, since the preset scans only modules.
  const applyVuln = (file, settings, acc) => {
    const v = acc.vuln;
    if (!v) return;
    const goos = [...v.goos].sort();
    if (goos.length > 1 && !('vuln-goos' in settings)) settings['vuln-goos'] = JSON.stringify(goos).replace(/","/g, '", "');
    const mods = JSON.parse(settings.modules ?? '["."]').map((d) => String(d).replace(/^\.\//, ''));
    const missing = [...v.dirs].filter((d) => !mods.includes(d));
    if (missing.length) acc.hand.push({ file, job: v.jobs.join(', '), flags: [`govulncheck also ran in ${list(missing)}, which \`modules\` does not list: add each to \`modules\`, or say why not`] });
  };

  // Jobs with steps, in a file of the given kind: each dropped as the preset's own work, moved to a task
  // an extra-checks input runs, or a block that keeps the file as it is.
  const sortJobs = (file, kind, prefix, acc, settings) => {
    const wf = wfs[file];
    const entries = [];
    for (const [name, job] of Object.entries(wf.jobs ?? {})) {
      const call = presetCall(job);
      if (call) {
        if (call.preset === kind) continue;
        if (call.preset === 'public-text' && publicText) acc.dropped.push({ file, job: name, why: 'public-text.yml is a caller of its own' });
        else block(acc, `job \`${name}\` calls ${call.preset}.yml, which a ${kind} caller does not`);
        continue;
      }
      if (job.uses) { block(acc, `job \`${name}\` calls \`${job.uses}\`, a workflow of this repository's own`); continue; }
      if (isHunt(name, job)) { block(acc, `job \`${name}\` is a flake hunt`, 'go-flake-hunt'); continue; }
      if (publishes(name, job)) { block(acc, `job \`${name}\` cuts a release or publishes`, "go-release's publish"); continue; }
      // A job of birdtable/ci's verdict or nightly-report action, whatever its name, is the caller's own.
      const action = (job.steps ?? []).map((st) => /^birdtable\/ci\/actions\/(verdict|nightly-report)@/.exec(st.uses ?? '')).find(Boolean);
      if (action) { acc.dropped.push({ file, job: name, why: `written again: the ${action[1]} action` }); continue; }
      // A join reads other jobs' results in its steps; the verdict joins them, and a task would read nothing.
      if ((job.steps ?? []).some((st) => /\bneeds\.[\w-]+\.result\b/.test(JSON.stringify([st.env ?? {}, st.run ?? ''])))) {
        acc.dropped.push({ file, job: name, why: "a join of other jobs' results: the verdict joins the preset's jobs" }); continue;
      }
      // A release-tier job with no step of its own is the tag's proof, which go-release-proof runs itself.
      if (kind === 'go-release-proof' && /^(tier|release|release-tier|tag-checks)$/.test(name) && !(job.steps ?? []).some((s) => s.run !== undefined)) {
        acc.dropped.push({ file, job: name, why: "go-release-proof: the tag's proof from its pull request, nightly and os legs" }); continue;
      }
      const same = SAME[kind]?.[name];
      if (same) { acc.dropped.push({ file, job: name, why: same }); continue; }
      const flags = [];
      const systems = systemsOf(job, flags);
      if (/govulncheck|^vuln$/.test(name) && ['go-lib', 'go-nightly'].includes(kind)) {
        const goos = vulnGoosOf(job);
        if (goos && goos.length > 1 && !hasInput(kind, 'vuln-goos')) { block(acc, `job \`${name}\` scans ${list(goos)}`, `vuln-goos on ${kind}`); continue; }
        if (goos) {
          const v = (acc.vuln ??= { goos: new Set(), dirs: new Set(), jobs: [] });
          goos.forEach((g) => v.goos.add(g));
          vulnDirsOf(job).forEach((d) => v.dirs.add(d));
          v.jobs.push(name);
          acc.dropped.push({ file, job: name, why: goos.length > 1 ? `${kind}'s deps, once for each system of \`vuln-goos\` (${goos.join(', ')})` : `${kind}'s deps` });
          continue;
        }
      }
      if (kind === 'go-nightly' && nightlyVulnIsDeps(name, systems)) { acc.dropped.push({ file, job: name, why: "go-nightly's deps" }); continue; }
      // A repository owns no CI: a generic job waits for the input owed for it, and is never a task.
      const generic = genericOf(name, job);
      if (generic) {
        const json = (a) => JSON.stringify(a).replace(/","/g, '", "');
        const handOther = (work) => {
          const other = otherLines(job, work);
          if (other.length) acc.hand.push({ file, job: name, flags: [`it also ran ${list(other)}, which the input does not: port each, or say why it goes`] });
        };
        if (generic.input === 'tool-cache') {
          acc.dropped.push({ file, job: name, why: 'a tool warm-up, which checks nothing: tools are cached by the tools.lock route, not by an input of the caller' });
          continue;
        }
        if (generic.input === 'cross-build' && kind === 'go-lib' && hasInput(kind, 'build-targets')) {
          const pairs = pairsOfJob(job);
          if (pairs.length) {
            const targets = JSON.parse(settings['build-targets'] ?? '[]');
            const added = [...new Set(pairs)].filter((p) => !targets.includes(p));
            if (added.length) {
              settings['build-targets'] = json([...targets, ...added].sort());
              const none = acc.lines.findIndex((l) => l.startsWith('build-targets: no GOOS/GOARCH list found'));
              if (none >= 0) acc.lines.splice(none, 1);
              acc.lines.push(`build-targets: ${list(added)} added, from job \`${name}\` in ${file}.`);
            }
            acc.dropped.push({ file, job: name, why: "go-lib's build-matrix, over the build-targets read from it" });
            handOther(VET_BUILD);
            continue;
          }
          block(acc, `job \`${name}\` is a cross-build that names no GOARCH, and build-targets takes GOOS/GOARCH pairs`, `cross-build on ${kind}: job \`${name}\` names no GOARCH`);
          continue;
        }
        if (generic.input === 'lint-goos' && kind === 'go-lib' && hasInput(kind, 'lint-goos')) {
          const goos = goosOfJob(job);
          if ('lint-task' in settings) { block(acc, `job \`${name}\` is golangci-lint for each GOOS, and \`lint-task\` replaces the step lint-goos sets`, `lint-goos on ${kind} with lint-task: job \`${name}\``); continue; }
          if (!goos.length) { block(acc, `job \`${name}\` is golangci-lint for each GOOS, and no GOOS go knows is read from it`, `lint-goos on ${kind}: job \`${name}\`'s GOOS not read`); continue; }
          // The runner's own system is linted with lint-goos empty, so it stays in the list.
          const was = settings['lint-goos'] ? JSON.parse(settings['lint-goos']) : [];
          const all = [...new Set(['linux', ...was, ...goos])].sort();
          if (all.length !== was.length) {
            settings['lint-goos'] = json(all);
            acc.lines.push(`lint-goos: ${list(goos)}, from job \`${name}\` in ${file}; linux stays, as the runner's own system.`);
          }
          acc.dropped.push({ file, job: name, why: "go-lib's static job, golangci-lint once for each system of `lint-goos`" });
          handOther(/golangci-lint|\bgo\s+(vet|mod\s+download)\b|\bgofmt\b/);
          continue;
        }
        const input = generic.input ? `${generic.input} on ${kind}` : `a ${kind} input for job \`${name}\``;
        if (generic.input && pending.includes(`${kind}:${generic.input}`)) {
          acc.dropped.push({ file, job: name, why: `${generic.what}: ${kind}'s ${generic.input}, owed` });
          acc.hand.push({ file, job: name, flags: [`set \`${generic.input}\` from this job`] });
          acc.owed.add(input);
          continue;
        }
        block(acc, `job \`${name}\` is ${generic.what}, generic CI a repository does not own: it waits for ${input}`, input);
        continue;
      }
      if (!hasInput(kind, 'extra-checks')) { acc.unrun.push(name); continue; }
      // An extra-checks job has at most 10 minutes. A longer cap is not a run time: the job is left whole
      // until its run is measured, then moved at 10 or split by hand, never cut short.
      const minutes = job['timeout-minutes'];
      // go-release-proof's take up to 60 (docs/go-release-proof.md); go-lib's and go-nightly's, 10.
      const cap = kind === 'go-release-proof' ? PROOF_EXTRA_MINUTES : EXTRA_MINUTES;
      if (Number(minutes) > cap) { block(acc, `job \`${name}\` has timeout-minutes ${minutes}, over the ${cap} an extra-checks job has, and a cap is not a run time: measure it, then move it at ${cap}, or split it`); continue; }
      if (/gragas/.test(name) && kind === 'go-lib') {
        acc.hand.push({ file, job: name, flags: ["go-lib's gragas step now adds the plugins named in `.gragas/plugins`, and `lint-goos` lints each system: set `gragas` and `lint-goos` from this job, then drop its task"] });
      }
      const t = taskOf(file, name, job, wf.env, wf.defaults);
      if (noShell) flags.push(`this repository's tests hold Taskfile.yml to no shell (go-testkit's taskfile lint, in \`${noShell}\`), and the task is the job's shell: port it to Go`);
      const task = nameTask(acc, `${prefix}-${name.replace(/^ci[-_]/i, '')}`.replace(/[^a-z0-9-]/gi, '-').toLowerCase());
      const timeout = Number.isInteger(Number(minutes)) && Number(minutes) >= 1 ? Number(minutes) : 0;
      if (!timeout) flags.push(minutes === undefined ? `it set no timeout-minutes, and an extra-checks job has ${EXTRA_MINUTES}` : `its timeout-minutes ${scalar(minutes)} is no whole number of minutes, and an extra-checks job has ${EXTRA_MINUTES}`);
      const owed = pending.includes(`${kind}:extra-checks`) ? `extra-checks on ${kind}` : '';
      if (owed) acc.owed.add(owed);
      acc.tasks.push({ task, ...t });
      const paths = kind === 'go-lib' ? pathsOf(wf, job, flags) : undefined;
      entries.push({ task, systems, timeout: timeout === EXTRA_MINUTES ? 0 : timeout, paths });
      acc.extra.push({ task, file, job: name, systems, owed });
      if (flags.length || t.flags.length) acc.hand.push({ file, job: name, task, flags: [...flags, ...t.flags] });
    }
    if (acc.unrun.length) block(acc, `${acc.unrun.length === 1 ? 'job' : 'jobs'} ${list(acc.unrun)} would move to tasks that nothing runs, as ${kind} has no extra-checks input yet`, `extra-checks on ${kind}`);
    return entries;
  };

  for (const file of files) {
    const wf = wfs[file];
    const kind = kinds[file];
    if (!kind) {
      const own = standardBlockOnly(file, wf);
      if (own) { written[file] = own; notes.lines.push(concurrencyNote(file, wf) ?? `concurrency: \`${file}\` takes birdtable/ci's standard block (docs/own-ci.md); nothing else of it changes`); }
      notes.left.push({ file, why: (why[file] ?? "no preset fits it (a dispatch tool or a reusable workflow of the repository's own)") + (own ? "; it takes the standard concurrency block" : "") });
      continue;
    }
    const acc = fresh();
    const replaced = concurrencyNote(file, wf);
    if (replaced) acc.lines.push(replaced);
    const on = triggersFor(file, kind, wf, priv);
    on.blocks.forEach((b) => block(acc, b));
    acc.lines.push(...on.lines);
    if (kind === 'public-text') {
      const own = ownCall(file, 'public-text');
      const ptRef = refFor(file, own?.ref, acc);
      for (const [name, job] of Object.entries(wf.jobs ?? {})) {
        if (presetCall(job)?.preset === 'public-text') continue;
        if (name === 'public-text') acc.dropped.push({ file, job: name, why: "birdtable/ci's public-text check, which this caller runs" });
        else block(acc, `job \`${name}\` is not the public-text check`);
      }
      finish(file, acc, publicTextCaller(file, on.text, ptRef, { ...own?.with }, writtenWith(wf, 'public-text')), { file, was: describe(wf), now: `public-text.yml@${ptRef.length === 40 ? ptRef.slice(0, 8) : ptRef}` });
      continue;
    }
    if ((kind === 'go-lib' && !goMod && !prCall)) {
      notes.left.push({ file, why: 'no go.mod and no preset call: no preset for this language yet' });
      notes.owed.add('a preset for this language');
      continue;
    }
    if (kind === 'go-lib' || kind === 'content') {
      const call = prCall ?? { preset: kind, ref: 'main', with: {} };
      const settings = { ...call.with };
      if (call.preset === 'go-lib' && !/written by birdtable\/ci tools\/callers/.test(SOURCE.get(wf) ?? "") && !('build-targets' in settings)) {
        const tf = existsSync(join(dir, 'Taskfile.yml')) ? yamlToJSON(join(dir, 'Taskfile.yml')) : null;
        const found = buildTargetsOf(tf, wf);
        if (found.size) {
          settings['build-targets'] = JSON.stringify([...found.keys()].sort()).replace(/","/g, '", "');
          const where = [...new Set(found.values())].join(' and ');
          acc.lines.push(`build-targets: ${found.size} GOOS/GOARCH ${found.size === 1 ? 'pair' : 'pairs'}, read from the vet and build loops of ${where}, now go-lib's build-matrix; once this lands, those loops may go.`);
        } else acc.lines.push('build-targets: no GOOS/GOARCH list found in the Taskfile or the pull-request jobs, so go-lib builds for no other system: name one if the code has per-system files.');
      }
      // A run labelled ci:full is a proof source (release-tier's proof-sources names label), so a release
      // after a change to workflows alone, which the push run skips, is still proved by its pull request's run.
      if (call.preset === 'go-lib') settings['proof-from-label'] = true;
      const entries = sortJobs(file, call.preset, 'check', acc, settings);
      applyVuln(file, settings, acc);
      // An entry's systems are its own job's alone, and checks-os stays as the caller set it: a system there
      // is a static job for every domain. A label GitHub does not host is added all the same, that label
      // alone: go-lib refuses an entry that names one unless checks-os or runner does.
      const unhosted = [...new Set(entries.flatMap((e) => e.systems))].filter((s) => !HOSTED.has(s) && s !== settings.runner);
      if (unhosted.length && hasInput(call.preset, 'checks-os')) {
        const os = JSON.parse(settings['checks-os'] ?? '["ubuntu-latest"]');
        const added = unhosted.filter((s) => !os.includes(s));
        if (added.length) {
          settings['checks-os'] = JSON.stringify([...os, ...added]).replace(/","/g, '", "');
          acc.lines.push(`checks-os: ${list(added)} added, which GitHub does not host: go-lib takes such a label in extra-checks only where checks-os or runner names it. Each system there is also a static job for every domain.`);
        }
      }
      if (entries.length) settings['extra-checks'] = extraChecksValue(entries);
      const proof = Object.values(wf.jobs ?? {}).some((j) => (j.steps ?? []).some((s) => /actions\/verdict@/.test(s.uses ?? '') && String(s.with?.proof) === 'true'));
      const ref = refFor(file, prCall?.repo === 'ci' ? prCall.ref : undefined, acc);
      if (/^[0-9a-f]{40}$/.test(call.ref) && !priv && entries.length) acc.lines.push(`${file} keeps its pin at \`${call.ref.slice(0, 8)}\`, which predates extra-checks: pin it at the commit extra-checks lands at.`);
      finish(file, acc, goLibCaller(file, call.preset, wf, { ref }, settings, pins, proof, on.text, priv),
        { file, was: describe(wf), now: `${call.preset}.yml@${ref.length === 40 ? ref.slice(0, 8) : ref}` });
      continue;
    }
    if (kind === 'go-nightly') {
      const own = Object.values(wf.jobs ?? {}).map(presetCall).find((c) => c?.preset === 'go-nightly');
      const settings = own ? { ...own.with } : Object.fromEntries(NIGHTLY_FROM_PR.filter((k) => prCall && k in prCall.with).map((k) => [k, prCall.with[k]]));
      if (!own) {
        const legs = new Set();
        for (const [n, j] of Object.entries(wf.jobs ?? {})) if (['test', 'arch', 'systems', 'os'].includes(n)) systemsOf(j, []).forEach((s) => legs.add(s));
        const pr = new Set(JSON.parse(settings['os-pr'] ?? '["ubuntu-latest", "windows-latest"]'));
        const extra = [...legs].filter((s) => !pr.has(s));
        if (extra.length && [...extra].sort().join() !== [...OS_EXTRA_DEFAULT].sort().join()) settings['os-extra'] = JSON.stringify(extra).replace(/","/g, '", "');
      }
      const entries = sortJobs(file, 'go-nightly', 'nightly', acc, settings);
      applyVuln(file, settings, acc);
      if (entries.length) settings['extra-checks'] = extraChecksValue(entries);
      finish(file, acc, nightlyCaller(file, wf, on.text, { ref: refFor(file, own?.repo === 'ci' ? own.ref : undefined, acc) }, settings, pins),
        { file, was: describe(wf), now: 'go-nightly.yml' });
      continue;
    }
    if (kind === 'go-release-proof') {
      const own = Object.values(wf.jobs ?? {}).map(presetCall).find((c) => c?.preset === 'go-release-proof');
      const settings = own ? { ...own.with } : Object.fromEntries(PROOF_FROM_PR.filter((k) => prCall && k in prCall.with).map((k) => [k, prCall.with[k]]));
      if (!own) {
        const legs = new Set();
        for (const j of Object.values(wf.jobs ?? {})) if (!presetCall(j)) systemsOf(j, []).forEach((s) => legs.add(s));
        if (legs.size > 1) settings.os = JSON.stringify([...legs]).replace(/","/g, '", "');
        const paths = [prFile, ...nightlyFiles].filter(Boolean).map((f) => `.github/workflows/${f}`);
        if (paths.length) settings['workflow-paths'] = JSON.stringify(paths).replace(/","/g, '", "');
        if (nightlyFiles.length && nightlyFiles[0] !== 'nightly.yml') settings['os-proof-paths'] = JSON.stringify([`.github/workflows/${nightlyFiles[0]}`]);
      }
      // label is a proof source of every repository: test.yml's proof-from-label is what makes such a run one.
      {
        const src = String(settings['proof-sources'] ?? 'batch,push,nightly,merge_group').split(',').map((x) => x.trim()).filter(Boolean);
        if (!src.includes('label')) src.push('label');
        settings['proof-sources'] = src.join(',');
      }
      // A job with steps of its own is a task go-release-proof's extra-checks run at the tag's commit,
      // each on its systems, up to 60 minutes; one with none is the proof itself.
      const entries = sortJobs(file, 'go-release-proof', 'release', acc, settings);
      if (entries.length) {
        // A system an entry names is a runner of `os`, whose default is the nightly's six: only a list the
        // file sets is added to.
        if (settings.os) {
          const os = new Set(JSON.parse(settings.os));
          entries.forEach((e) => e.systems.forEach((s) => os.add(s)));
          settings.os = JSON.stringify([...os]).replace(/","/g, '", "');
        }
        settings['extra-checks'] = extraChecksValue(entries);
      }
      finish(file, acc, proofCaller(file, wf, on.text, { ref: refFor(file, own?.repo === 'ci' ? own.ref : undefined, acc) }, settings),
        { file, was: describe(wf), now: 'go-release-proof.yml' });
      continue;
    }
    if (kind === 'go-flake-hunt') {
      const hunts = Object.entries(wf.jobs ?? {});
      const settings = {};
      if (hunts.length > 1) block(acc, `${hunts.length} hunt jobs (${list(hunts.map(([n]) => n))}), and a go-flake-hunt caller is one call`);
      for (const [name, job] of hunts.slice(0, 1)) {
        const got = huntSettings(name, job, wf);
        if (got.block) { block(acc, got.block, 'go-flake-hunt input'); continue; }
        Object.assign(settings, got.settings);
        acc.lines.push(...got.lines);
        acc.dropped.push({ file, job: name, why: "go-flake-hunt's hunt job, over the inputs read from it" });
      }
      const own = ownCall(file, 'go-flake-hunt');
      finish(file, acc, huntCaller(file, wf, on.text, { ref: refFor(file, own?.ref, acc) }, settings),
        { file, was: describe(wf), now: 'go-flake-hunt.yml' });
      continue;
    }
    if (kind === 'go-release') {
      const settings = { tag: '${{ github.ref_name }}' };
      const paths = [prFile, ...nightlyFiles].filter(Boolean).map((f) => `.github/workflows/${f}`);
      if (paths.length) settings['workflow-paths'] = JSON.stringify(paths).replace(/","/g, '", "');
      const presetJobs = presetDoc('go-release').jobs ?? {};
      if (!('publish' in presetJobs)) block(acc, 'go-release has no publish job yet, so no tag would be cut through this caller', "go-release's publish");
      for (const [name] of Object.entries(wf.jobs ?? {})) {
        if (!(name in presetJobs)) { block(acc, `job \`${name}\` matches no go-release job`); continue; }
        acc.dropped.push({ file, job: name, why: `go-release's ${name} job` });
        acc.hand.push({ file, job: name, flags: [`fill go-release's inputs for its ${name} job (build-command, check-command, install, os) from this job`] });
      }
      const ref = refFor(file, ownCall(file, 'go-release')?.ref, acc);
      finish(file, acc, releaseCaller(file, wf, on.text, { ref }, settings),
        { file, was: describe(wf), now: `go-release.yml@${ref.length === 40 ? ref.slice(0, 8) : ref}` });
    }
  }

  // Code that reads a workflow this rewrites, a test of the old layout most often, is a hand port.
  for (const r of layoutReaders(dir, Object.keys(written))) {
    notes.hand.push({ file: r.file, job: 'reads the workflows', flags: [`it names ${r.names.map((n) => '`' + n + '`').join(', ')}, which this rewrites: check what it asserts against the new file`] });
  }
  const plan = planTasks(dir, tasks);
  for (const [file, text] of Object.entries(written)) writeFileSync(join(wfDir, file), text);
  if (plan) writeFileSync(plan.path, plan.text);
  return { notes, taskfile: plan?.label ?? null, written: Object.keys(written) };
}

// The code files of a checkout that name a rewritten workflow: a test or a gate that reads the old
// layout. Code alone (.go, .sh, .mjs, .js, .ts, .py), never .github/, a vendor tree or testdata.
const CODE = /\.(go|sh|bash|mjs|cjs|js|ts|py)$/;
const SKIP = new Set(['.git', '.github', 'node_modules', 'vendor', 'testdata']);
function layoutReaders(dir, rewritten) {
  if (!rewritten.length) return [];
  const found = [];
  const walk = (rel) => {
    for (const e of readdirSync(join(dir, rel), { withFileTypes: true }).sort((a, b) => a.name.localeCompare(b.name))) {
      const p = rel ? `${rel}/${e.name}` : e.name;
      if (e.isDirectory()) { if (!SKIP.has(e.name)) walk(p); continue; }
      if (!e.isFile() || !CODE.test(e.name) || statSync(join(dir, p)).size > 1 << 20) continue;
      const text = readFileSync(join(dir, p), 'utf8');
      if (!text.includes('workflows')) continue;
      const names = rewritten.filter((f) => new RegExp(`(^|[^\\w.-])${f.replace(/\./g, '\\.')}($|[^\\w.-])`, 'm').test(text));
      if (names.length) found.push({ file: p, names });
    }
  };
  walk('');
  return found;
}

// The first Go file of a checkout that imports go-testkit's taskfile lint, which holds Taskfile.yml to
// no shell utility, pipe, redirection or loop: a moved run: step breaks that test, so it is a hand port.
function noShellTaskfile(dir) {
  let found = null;
  const walk = (rel) => {
    for (const e of readdirSync(join(dir, rel), { withFileTypes: true }).sort((a, b) => a.name.localeCompare(b.name))) {
      if (found) return;
      const p = rel ? `${rel}/${e.name}` : e.name;
      if (e.isDirectory()) { if (!SKIP.has(e.name)) walk(p); continue; }
      if (!e.isFile() || !e.name.endsWith('.go') || statSync(join(dir, p)).size > 1 << 20) continue;
      if (/"github\.com\/birdtable\/go-testkit\/taskfile"/.test(readFileSync(join(dir, p), 'utf8'))) found = p;
    }
  };
  walk('');
  return found;
}

function describe(wf) {
  const jobs = Object.entries(wf.jobs ?? {});
  const steps = jobs.filter(([, j]) => j.steps).length;
  return `${jobs.length} job${jobs.length === 1 ? '' : 's'}, ${steps} with steps`;
}

// ---- the notes --------------------------------------------------------------------------------------

export function render({ notes, taskfile }) {
  const cell = (s) => String(s).replace(/\|/g, '\\|').replace(/\n/g, ' ');
  let md = '## Generated callers\n\n';
  md += 'Written by birdtable/ci `tools/callers/generate.mjs` from the workflows on main. A check of this pull request is a check of each `with:` value against the earlier file: every leg, system, domain, tag and target kept, or its drop named below.\n\n';
  md += '| File | Was | Now |\n|---|---|---|\n' + notes.files.map((f) => `| \`${f.file}\` | ${cell(f.was)} | ${cell(f.now)} |`).join('\n') + '\n\n';
  if (notes.extra.length) {
    md += `### Extra checks (${taskfile})\n\n| Task | From | Systems | Owed input |\n|---|---|---|---|\n`;
    md += notes.extra.map((e) => `| \`${e.task}\` | \`${e.file}\` ${e.job} | ${e.systems.join(', ')} | ${cell(e.owed || 'none: a product check')} |`).join('\n') + '\n\n';
  }
  if (notes.dropped.length) md += '### Dropped\n\n| Job | Why |\n|---|---|\n' + notes.dropped.map((d) => `| \`${d.file}\` ${d.job} | ${cell(d.why)} |`).join('\n') + '\n\n';
  if (notes.hand.length) md += '### To port by hand\n\n' + notes.hand.map((h) => `- \`${h.file}\` ${h.job}${h.task ? ` (task \`${h.task}\`)` : ''}: ${h.flags.map(cell).join('; ')}`).join('\n') + '\n\n';
  if (notes.left.length) md += '### Left as they are\n\n' + notes.left.map((l) => `- \`${l.file}\`: ${cell(l.why)}`).join('\n') + '\n\n';
  if (notes.lines.length) md += '### Notes\n\n' + notes.lines.map((l) => `- ${l}`).join('\n') + '\n\n';
  if (notes.owed.size) md += '### Owed inputs\n\n' + [...notes.owed].map((o) => `- ${o}`).join('\n') + '\n';
  return md;
}

// ---- command line -----------------------------------------------------------------------------------

// Run as a command, the path compared through its links (a temporary folder on macOS is one).
if (process.argv[1] && realpathSync(fileURLToPath(import.meta.url)) === realpathSync(process.argv[1])) {
  const args = process.argv.slice(2);
  const dir = args.find((a, i) => !a.startsWith('--') && !['--leave', '--notes', '--pending', '--pin'].includes(args[i - 1]));
  if (!dir) { console.error('usage: generate.mjs <checkout> [--leave <file>,...] [--notes <file>] [--pending <preset>:<input>,...] [--private [--pin <commit>]]'); process.exit(2); }
  const opt = (k) => { const i = args.indexOf(k); return i >= 0 ? args[i + 1] : undefined; };
  let result;
  try {
    if (!yqBin) yqBin = await pinnedYq();
    const csv = (k) => (opt(k) ?? '').split(',').filter(Boolean);
    result = generate(dir, { leave: csv('--leave'), pending: csv('--pending'), private: args.includes('--private'), pin: args.includes('--pin') ? opt('--pin') ?? '' : undefined });
  } catch (e) {
    console.error(e.message);
    process.exit(1);
  }
  const md = render(result);
  if (opt('--notes')) writeFileSync(opt('--notes'), md); else process.stdout.write(md);
}
