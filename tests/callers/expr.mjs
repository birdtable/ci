// tests/callers/expr.mjs: evaluates one GitHub Actions expression, `${{ ... }}`, against a github context,
// for tests/callers/standard.sh. It reads the subset the standard concurrency block is written in:
// literals ('...', true, false, null, numbers), context paths (github.a.b), ( ), !, ==, !=, &&, || and
// startsWith. Anything else is refused, so a block that leaves the subset is red, not guessed at.
//
//   node tests/callers/expr.mjs '<expression>' '<github context as JSON>'   prints the value as JSON
//
// As GitHub does: && and || give an operand, not a boolean; == and != compare strings ignoring case;
// startsWith reads null as ''; a missing property is null.
const [src, ctxJSON] = process.argv.slice(2);
const github = JSON.parse(ctxJSON);

const m = /^\$\{\{([\s\S]*)\}\}$/.exec(src.trim());
if (!m) throw new Error(`expr: not one \${{ }} expression: ${src}`);
const text = m[1];

const toks = [];
for (let i = 0; i < text.length;) {
  const c = text[i];
  if (/\s/.test(c)) { i++; continue; }
  const two = text.slice(i, i + 2);
  if (['==', '!=', '&&', '||'].includes(two)) { toks.push({ op: two }); i += 2; continue; }
  if ('()!,'.includes(c)) { toks.push({ op: c }); i++; continue; }
  if (c === "'") {
    let s = '';
    for (i++; ; i++) {
      if (i >= text.length) throw new Error('expr: an unclosed string');
      if (text[i] === "'") { if (text[i + 1] === "'") { s += "'"; i++; continue; } i++; break; }
      s += text[i];
    }
    toks.push({ lit: s });
    continue;
  }
  const w = /^[A-Za-z_][A-Za-z0-9_.-]*/.exec(text.slice(i));
  if (w) { toks.push({ word: w[0] }); i += w[0].length; continue; }
  const n = /^-?[0-9]+(\.[0-9]+)?/.exec(text.slice(i));
  if (n) { toks.push({ lit: Number(n[0]) }); i += n[0].length; continue; }
  throw new Error(`expr: a character it does not read: ${c}`);
}

let p = 0;
const peek = (op) => toks[p]?.op === op;
const take = (op) => { if (!peek(op)) throw new Error(`expr: want ${op} at token ${p}`); p++; };
const truthy = (v) => !(v === false || v === null || v === undefined || v === '' || v === 0 || Number.isNaN(v));
const str = (v) => (v === null || v === undefined ? '' : String(v));
const eq = (a, b) => (typeof a === 'string' && typeof b === 'string' ? a.toLowerCase() === b.toLowerCase() : (a ?? null) === (b ?? null));

function or() { let v = and(); while (peek('||')) { p++; const r = and(); v = truthy(v) ? v : r; } return v; }
function and() { let v = cmp(); while (peek('&&')) { p++; const r = cmp(); v = truthy(v) ? r : v; } return v; }
function cmp() {
  let v = not();
  while (peek('==') || peek('!=')) { const op = toks[p++].op; const r = not(); v = op === '==' ? eq(v, r) : !eq(v, r); }
  return v;
}
function not() { if (peek('!')) { p++; return !truthy(not()); } return atom(); }
function atom() {
  const t = toks[p++];
  if (!t) throw new Error('expr: ends too soon');
  if (t.op === '(') { const v = or(); take(')'); return v; }
  if ('lit' in t) return t.lit;
  if (t.word === 'true') return true;
  if (t.word === 'false') return false;
  if (t.word === 'null') return null;
  if (t.word === 'startsWith') {
    take('('); const a = or(); take(','); const b = or(); take(')');
    return str(a).toLowerCase().startsWith(str(b).toLowerCase());
  }
  if (t.word?.startsWith('github.')) {
    let v = github;
    for (const k of t.word.split('.').slice(1)) v = v !== null && typeof v === 'object' && k in v ? v[k] : null;
    return v;
  }
  throw new Error(`expr: a word it does not read: ${t.word ?? t.op}`);
}

const v = or();
if (p !== toks.length) throw new Error(`expr: more after the expression, at token ${p}`);
process.stdout.write(`${JSON.stringify(v)}\n`);
