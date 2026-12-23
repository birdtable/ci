// tests/mac-units/reads.mjs: holds tools/mac-units/units.txt to canary.yml and standard-test.yml.
//
//   node tests/mac-units/reads.mjs <copy under test> <repository's root>
//
// It prints a line for each fault and ends 1 when there is one:
// - a job that can take a macOS runner is a job of the table, and the other way round;
// - each asks for mac-units' answer, runs on macOS on a yes and not on a no;
// - every path of this repository that its macOS side names is in its line: what the job's own steps
//   name, and the scripts those name; for a call, the called workflow and what its jobs with a runner
//   from a matrix, and its changes job, which picks them, take from birdtable-ci/;
// - every glob of the table is a file or a folder that exists.
// It reads names, not what a script opens at run time: that is the table's author's to add.
import { execFileSync } from 'node:child_process';
import { existsSync, readFileSync, statSync } from 'node:fs';
import { join } from 'node:path';

const [ci, root] = process.argv.slice(2);
const faults = [];
const yaml = (f) => JSON.parse(execFileSync(process.env.YQ || 'yq', ['-o=json', '.', join(ci, '.github/workflows', f)], { maxBuffer: 1 << 26 }));

const rows = new Map(); // "<workflow> <job>" -> globs
const globs = new Set();
for (const line of readFileSync(join(ci, 'tools/mac-units/units.txt'), 'utf8').split('\n')) {
  if (!line.trim() || line.startsWith('#')) continue;
  const words = line.trim().split(/\s+/);
  const key = words[0] === 'none' ? 'none' : words.splice(0, 2).join(' ');
  if (key === 'none') words.shift();
  rows.set(key, [...(rows.get(key) ?? []), ...words]);
  words.forEach((g) => globs.add(g));
}
for (const g of globs) if (!existsSync(join(root, g.replace(/\/\*\*$/, '')))) faults.push(`units.txt: ${g} is not in this repository`);

const covered = (key, path) => (rows.get(key) ?? []).some((g) => (g.endsWith('/**') ? `${path}/`.startsWith(g.slice(0, -2)) : g === path));

// Every string of a value, comments aside: yq's JSON holds none, and a script's own are dropped.
const strings = (v) => (typeof v === 'string' ? [v] : v && typeof v === 'object' ? Object.values(v).flatMap(strings) : []);
const code = (s) => s.split('\n').filter((l) => !/^\s*#/.test(l)).join('\n');
const named = (texts, before) => {
  const found = new Set();
  const re = new RegExp(`${before}((?:actions|content|docs|go-lib|make-lib|public-text|ref-against-base|tests|tools|\\.github)/[\\w./-]+)(@?)`, 'g');
  for (const t of texts) {
    for (const [, path, at] of code(t).matchAll(re)) {
      const p = path.replace(/[./]+$/, '');
      if (!at && existsSync(join(root, p))) found.add(p);
    }
  }
  return found;
};

// The job as it is on an answer: each expression that asks mac-units becomes the side it gives.
const ask = /\$\{\{ (?:fromJSON\()?fromJSON\(needs\.mac-units\.outputs\.units\)\.([\w-]+) != 'no' && '([^']*)' \|\| '([^']*)'\)? \}\}/g;
const resolve = (job, yes) => JSON.parse(JSON.stringify(job), (k, v) => (typeof v === 'string' ? v.replace(ask, (_, unit, y, n) => (yes ? y : n)) : v));
const called = (job) => /^\.\/\.github\/workflows\/([\w-]+\.yml)$/.exec(job.uses ?? '')?.[1];
const takesMac = (job) => {
  const w = { ...job.with };
  delete w['macos-max-parallel'];
  const text = JSON.stringify([job['runs-on'], job.strategy, w]);
  if (/macos-|xcode-/.test(text)) return true;
  if (called(job) === 'go-lib.yml') return w.macos !== 'never';
  if (called(job) === 'go-nightly.yml') return w['os-extra'] === undefined || (w.cgo === true && /darwin/.test(w['vuln-goos'] ?? ''));
  return false;
};

for (const file of ['canary.yml', 'standard-test.yml']) {
  const { jobs } = yaml(file);
  for (const key of rows.keys()) {
    if (key.startsWith(`${file} `) && !jobs[key.slice(file.length + 1)]) faults.push(`units.txt: ${key} is not a job of ${file}`);
  }
  for (const [id, job] of Object.entries(jobs)) {
    const key = `${file} ${id}`;
    const mac = takesMac(resolve(job, true));
    if (mac !== rows.has(key)) faults.push(mac ? `${file}: ${id} can take a macOS runner and has no line in units.txt` : `units.txt: ${key} takes no macOS runner`);
    if (!mac || !rows.has(key)) continue;

    if (![job.needs].flat().includes('mac-units')) faults.push(`${file}: ${id} does not need mac-units`);
    const asked = new Set(strings(job).flatMap((s) => [...s.matchAll(/outputs\.units\)\.([\w-]+)/g)].map((m) => m[1])));
    if ([...asked].join() !== id) faults.push(`${file}: ${id} asks for the answer of '${[...asked].join(', ')}', not its own`);
    if (takesMac(resolve(job, false)) && job.if !== `\${{ fromJSON(needs.mac-units.outputs.units).${id} != 'no' }}`) {
      faults.push(`${file}: ${id} takes a macOS runner on a no`);
    }
    for (const yes of [true, false]) {
      const targets = resolve(job, yes).with?.targets;
      try { if (targets) JSON.parse(targets); } catch { faults.push(`${file}: ${id}'s targets are not JSON on a ${yes ? 'yes' : 'no'}`); }
    }

    let paths;
    const flow = called(job);
    if (flow) {
      // targets' paths and osv-lockfiles are read by make-lib's Linux jobs.
      const { targets, 'osv-lockfiles': lockfiles, ...rest } = job.with ?? {};
      paths = named(strings(rest), '(?<![\\w./-])(?:\\./)?');
      paths.add(`.github/workflows/${flow}`);
      const legs = Object.entries(yaml(flow).jobs).filter(([j, v]) => j === 'changes' || /matrix\./.test(String(v['runs-on'])));
      for (const p of named(strings(legs.map(([, v]) => v)), 'birdtable-ci/')) paths.add(p);
    } else {
      paths = named(strings(job), '(?<![\\w./-])(?:\\./)?');
      for (const p of [...paths]) {
        if (!p.endsWith('.sh') || !statSync(join(root, p)).isFile()) continue;
        for (const q of named([readFileSync(join(root, p), 'utf8')], '(?<![\\w./-])(?:\\./)?')) paths.add(q);
      }
    }
    for (const p of paths) if (!covered(key, p)) faults.push(`${file}: ${id} names ${p}, which is not in its line of units.txt`);
  }
}

for (const f of faults) console.log(f);
process.exit(faults.length ? 1 : 0);
