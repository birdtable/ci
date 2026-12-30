// The tests of check.mjs: node --test public-text/
//
// Every text that a class hits is built by joining its parts at run time, so this file holds none of
// them as written. The tests that run gitleaks itself take its path from GITLEAKS, and fail rather
// than pass quietly when CI is set and GITLEAKS is not.
import { execFileSync, spawnSync } from "node:child_process";
import { createHash } from "node:crypto";
import { chmodSync, existsSync, mkdirSync, mkdtempSync, readFileSync, readdirSync, rmSync, symlinkSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join, relative } from "node:path";
import { test } from "node:test";
import { fileURLToPath } from "node:url";
import { deflateSync } from "node:zlib";
import assert from "node:assert/strict";
import { binaryPaths, canaryRule, fetchRevisions, gitleaksCanary, gitleaksHead, gitleaksOverlap, gitleaksPiece, gosumPath, load, loadExceptions, namesLine, namesRefused, parsePlain, pieces, plainNames, readRevisions, run, scan, scanDiff, testdataPath, unquote } from "./check.mjs";
import "./git-env.mjs";

const here = dirname(fileURLToPath(import.meta.url));
const patterns = join(here, "patterns.json");
const classes = load(readFileSync(patterns, "utf8"));
const j = (...parts) => parts.join("");
const classesOf = (text) => scan(classes, text).map((h) => h.cls.name);

// The forms of a home path that start before the Users folder, each up to the account name.
const ahead = [
  j("/c/Us", "ers/"),
  j("/mnt/c/Us", "ers/"),
  j("/cygdrive/c/Us", "ers/"),
  j("\\/c\\/Us", "ers\\/"),
  j("\\\\server\\Us", "ers\\"),
  j("\\\\\\\\server\\\\Us", "ers\\\\"),
  j("..\\..\\Us", "ers\\"),
  j("..\\\\..\\\\Us", "ers\\\\"),
];
const letBy = ["...", "....", ".", "..", "<name>", "<user>", "user", "you", "someone", "me", "test", "x", "$USER", "$n", "${HOME}"];
const temp = "/AppData/Local/Temp";

// The texts each class hits, and the near misses it lets through.
const cases = {
  home: {
    hit: [
      ...ahead.flatMap((at) => [at + "fixture", at + "fixture).", at + "fixture/src"]),
      j("file:///c/Us", "ers/fixture"),
      j("..\\Us", "ers\\fixture"),
      j("/c/Us", "ers/runneradmin"),
      j("/c/Us", "ers/runner/x"),
      j("/c/Us", "ers/runneradmin/AppData/Local/fixture/x"),
      j("/c/Us", "ers/RUNNER~1/go/x"),
      j("/ho", "me/fixture"),
      j("/Use", "rs/fixture"),
      j("C:", "\\Us", "ers\\fixture"),
      j("c:/", "users/fixture"),
      j("\\Us", "ers\\fixture"),
      j("\\Us", "ers\\fixture\\x"),
      j("\\\\Us", "ers\\\\fixture"),
      j("\\/Use", "rs\\/fixture\\/x"),
      j("\\/ho", "me\\/fixture"),
      j("/ho", "me/first.last"),
      j("/ho", "me/me.last,"),
      j("/ho", "me/fixture)."),
      j("C:", "\\Us", "ers\\runneradmin"),
      j("C:", "\\Us", "ers\\RUNNER~1\\go"),
      j("/Use", "rs/fixture/x"),
      j("cd /ho", "me/fixture/src"),
      j("C:", "\\Users\\fixture\\x"),
      j("C:", "\\\\Users\\\\fixture\\\\x"),
      j("c:/", "users/fixture/x"),
      j("file:///Use", "rs/fixture/x"),
      j('"/ho', 'me/fixture/"'),
      // a one-letter name is an account's like any other, unless the allow list names it
      j("/ho", "me/a/x"),
      j("/Use", "rs/q/x"),
      j("/ho", "me/u/x"),
      j("C:", "\\Users\\a\\x"),
      // a listed name is let by whole, never as the start or the end of a longer one
      j("/ho", "me/xy/x"),
      j("/ho", "me/me2/x"),
      j("/ho", "me/mytest/x"),
      j("/ho", "me/runner2/x"),
      j("/Use", "rs/runner-x/x"),
      j("C:", "\\Users\\runneradmin.old\\x"),
      j("C:", "\\Users\\RUNNER~2\\x"),
      j("C:", "\\Users\\RUNNER~10\\x"),
      j("/ho", "me/runner/x"),
      j("/Use", "rs/runner/x"),
      j("C:", "\\Users\\runner\\x"),
      j("/ho", "me/runner/work/fixture/fixture/x"),
      j("C:", "\\Users\\runneradmin\\go\\pkg\\mod\\github.com\\fixture\\sample@v1.2.3\\x.go"),
      j("C:", "\\Users\\RUNNER~1\\go\\pkg\\mod\\github.com\\fixture\\sample@v1.2.3\\x.go"),
      j("C:", "\\Users\\runneradmin\\AppData\\Local\\fixture\\x"),
      j("C:", "\\Users\\runneradmin\\AppData\\Roaming\\x"),
      j("C:", "\\Users\\runneradmin\\AppData\\Local\\Temp2\\x"),
      j("C:", "\\Users\\RUNNER~1\\AppData\\Local\\Temp-x\\x"),
      j("C:", "\\\\Users\\\\runneradmin\\\\x"),
      j("C:", "\\Users\\runneradmin\\AppData\\Local\\Temp\\x C:", "\\Users\\runneradmin\\go\\pkg\\mod\\github.com\\fixture\\sample@v1.2.3\\x.go"),
    ],
    miss: [
      ...ahead.flatMap((at) => letBy.flatMap((name) => ["", ",", ".", ")"].map((after) => at + name + after))),
      ...["runneradmin", "RUNNER~1"].flatMap((name) => [j("/c/Us", "ers/", name, temp), j("/c/Us", "ers/", name, temp, "/x")]),
      // a web address and a route, an escaped URL, a file named Users, a folder of another one
      j("https://fixture.example/c/us", "ers/fixture"),
      j("GET /c/us", "ers/fixture"),
      j("https://fixture.example/c/Us", "ers/fixture"),
      j("https:\\/\\/fixture.example\\/c\\/Us", "ers\\/fixture"),
      j("..\\Us", "ers.md"),
      j("dir\\\\server\\Us", "ers\\fixture"),
      j("C:\\\\data\\\\Us", "ers\\\\fixture"),
      // long runs that end in no path
      "\\".repeat(100000),
      "..\\".repeat(30000),
      "\\\\" + "a".repeat(100000),
      j("/ho", "me/..."),
      j("/ho", "me/...,"),
      j("/ho", "me/...."),
      j("/ho", "me/...)"),
      j("/ho", "me/."),
      j("/ho", "me/.,"),
      j("/ho", "me/.."),
      j("/ho", "me/.)"),
      j("/ho", "me/.."),
      j("/ho", "me/..,"),
      j("/ho", "me/..."),
      j("/ho", "me/..)"),
      j("/ho", "me/<name>"),
      j("/ho", "me/<name>,"),
      j("/ho", "me/<name>."),
      j("/ho", "me/<name>)"),
      j("/ho", "me/<user>"),
      j("/ho", "me/<user>,"),
      j("/ho", "me/<user>."),
      j("/ho", "me/<user>)"),
      j("/ho", "me/user"),
      j("/ho", "me/user,"),
      j("/ho", "me/user."),
      j("/ho", "me/user)"),
      j("/ho", "me/you"),
      j("/ho", "me/you,"),
      j("/ho", "me/you."),
      j("/ho", "me/you)"),
      j("/ho", "me/someone"),
      j("/ho", "me/someone,"),
      j("/ho", "me/someone."),
      j("/ho", "me/someone)"),
      j("/ho", "me/me"),
      j("/ho", "me/me,"),
      j("/ho", "me/me."),
      j("/ho", "me/me)"),
      j("/ho", "me/test"),
      j("/ho", "me/test,"),
      j("/ho", "me/test."),
      j("/ho", "me/test)"),
      j("/ho", "me/x"),
      j("/ho", "me/x,"),
      j("/ho", "me/x."),
      j("/ho", "me/x)"),
      j("/ho", "me/$USER"),
      j("/ho", "me/$USER,"),
      j("/ho", "me/$USER."),
      j("/ho", "me/$USER)"),
      j("/ho", "me/$n"),
      j("/ho", "me/$n,"),
      j("/ho", "me/$n."),
      j("/ho", "me/$n)"),
      j("/ho", "me/${HOME}"),
      j("/ho", "me/${HOME},"),
      j("/ho", "me/${HOME}."),
      j("/ho", "me/${HOME})"),
      j("/ho", "me/,"),
      j("/use", "rs/list"),
      j("GET /use", "rs/list?page=2"),
      j("https://github.com/use", "rs/fixture"),
      j("https:\\/\\/fixture.example\\/ho", "me\\/fixture"),
      j("dir\\Us", "ers\\fixture"),
      j("dir\\\\Us", "ers\\\\fixture"),
      j("/ho", "me/x/src"),
      j("/ho", "me/me/src"),
      j("/ho", "me/test/src"),
      j("/ho", "me/someone/x"),
      j("/Use", "rs/<user>/x"),
      j("C:", "\\Users\\<user>\\x"),
      j("C:", "\\Users\\X\\src"),
      j("C:", "\\Users\\..\\x"),
      j("C:", "\\Users\\runneradmin\\AppData\\Local\\Temp\\x"),
      j("C:", "\\\\Users\\\\RUNNER~1\\\\AppData\\\\Local\\\\Temp\\\\x"),
      j("C:", "\\Users\\runneradmin\\AppData\\Local\\Temp"),
      j("C:", "\\Users\\RUNNER~1\\AppData\\Local\\Temp"),
      j("https://github.com/use", "rs/fixture/x"),
      j("/tmp/ho", "me/fixture/x"),
    ],
  },
  email: {
    hit: [j("someone", "@", "birdtable.fixture"), j("a.b+c", "@", "mail.fixture.org"), j("x", "@", "v2mail.org"), j("x", "@", "v1.2.3mail.org")],
    miss: [
      j("12345+someone", "@", "users.noreply.github.com"),
      j("noreply", "@", "github.com"),
      j("noreply", "@", "anthropic.com"),
      j("someone", "@", "example.com"),
      j("someone", "@", "mail.example.org"),
      j("someone", "@", "example.net"),
      j("someone", "@", "host.example"),
      j("someone", "@", "host.invalid"),
      j("someone", "@", "host.test"),
      j("someone", "@", "localhost"),
      j("golang.org/toolchain", "@", "v0.0.1-go1.27.4.darwin"),
      j("Signed-off-by: dependabot[bot] <support", "@", "github.com>"),
      j("Signed-off-by: dependabot[bot] <support", "@", "github.com>\r"),
    ],
  },
  decision: {
    hit: [j("P", "D-1"), j("as G", "D-43 says"), j("X", "D-9"), j("D", "L-886"), j("AB", "C", "D-12")],
    miss: [j("BS", "D-3"), j("BS", "D-2-Clause"), j("P", "D-"), j("p", "d-1"), j("ABC", "D", "D-1"), j("GM-CM", "D-1"), j("OC-CM", "D-001: x")],
  },
  session: {
    hit: [j("https://claude.ai/code/", "session_", "01R3"), j("session_", "014a3uhWBYey8jPfkQ93")],
    miss: [j("session_", "id"), j("new_", "session_state"), j("session_", "short")],
  },
  agent: {
    hit: [
      j("platform", "-hub"),
      j("review", "-fable"),
      j("fable", "-process"),
      j("files", "-review-2"),
      j("process", "-1"),
      j("files", "-lead"),
      j("console", "-lander"),
      j("process", "-review"),
      j("to console", "-7."),
      j("tmp/process", "-1"),
      j("x.files", "-lead"),
      // A lent session's label, by its form: L-<word>-<n>, W-<n>, and the three unnumbered ones.
      j("L-se", "c-1"),
      j("(L-con", "sole-12)"),
      j("tmp/L-se", "c-1."),
      j("W", "-1"),
      j("by W", "-23,"),
      j("L-he", "avy"),
      j("L-pro", "ver"),
      j("L-sp", "are"),
    ],
    miss: [
      j("utf", "-8"),
      j("go-files", "-3"),
      j("tmp/testkit", "-1"),
      j("second", "-review"),
      j("socket", "-4"),
      j("n", "-1"),
      j("processes", "-1"),
      j("URL-se", "c-1"),
      j("x-L-se", "c-1"),
      j("L-se", "c-1x"),
      j("L", "-2"),
      j("L-sha", "ped"),
      j("L-he", "avyweight"),
      j("an L-spa", "red row"),
      j("HW", "-2"),
      j("x-W", "-2"),
      j("W", "-2b"),
      j("W", "-"),
    ],
  },
  private: {
    hit: [
      j("Review at abc (go-proc", "-private#480, CHANGES)"),
      j("see https://github.com/birdtable/hatch", "-private/issues/139"),
      j("go-files", "-private/pull/7"),
      j("github.com/birdtable/go-files", "-private"),
      j("GO-PROC", "-PRIVATE#1"),
    ],
    miss: [
      "fixes #480",
      "a private field",
      "go-proc#49",
      "privately#3",
      j("-private", "#3"),
      j("go-proc", "-private"),
      j("go-proc", "-private/blob/main"),
      j("github.com/birdtable/private", "-notes"),
    ],
  },
  plan: {
    hit: [j("g", "4.2"), j("see g", "12.30,"), j("plan/g", "4.2-x"), j("(g", "1.1)")],
    miss: ["go1.22", j("g", "4"), j("G", "4.2"), j("xg", "4.2"), j("g", "4.2x"), j("g", "4."), "g<n>.<n>"],
  },
  milestone: {
    hit: [j("G", "1"), j("(G", "12)"), j("as G", "99 says"), j("G", "800"), j("G", "099"), j("G", "1000"), j("G", "100", "0")],
    miss: [j("G", "100"), j("G", "101"), j("G", "304"), j("G", "699"), j("G", "701"), j("G", "710"), j("G", "799"), "G<n>", j("5G", "2"), j("xG", "12"), j("G", "12a"), j("g", "12")],
  },
  "bare-decision": {
    hit: [j("D", "1"), j("as D", "23 says"), j("(D", "7)"), j("D", "10."), j("D", "800"), j("U-D", "800"), j("+D", "800"), j("U D", "800"), j("u+D", "800"), j("CPU+D", "7")],
    miss: [j("D", "-1"), j("3D", "1"), j("D", "1x"), j("d", "1"), j("P", "D-1"), "D<n>", j("xD", "7"), j("xD", "800"), j("U+D", "800"), j("(U+D", "800)")],
  },
};

for (const [name, { hit, miss }] of Object.entries(cases)) {
  test(`${name}: each hit is found, and in that class only`, () => {
    for (const t of hit) assert.deepEqual(classesOf(t), [name], `hit ${JSON.stringify(t)}`);
  });
  test(`${name}: each near miss is let through`, () => {
    for (const t of miss) assert.deepEqual(classesOf(t).filter((c) => c === name), [], `miss ${JSON.stringify(t)}`);
  });
}

// Dependabot's sign-off is let through as that one whole line, and nowhere else: the address alone,
// under another name, in another case, or with anything before or after it on the line, is a hit.
test("email: Dependabot's sign-off passes as its whole line alone", () => {
  const address = j("support", "@", "github.com");
  const line = `Signed-off-by: dependabot[bot] <${address}>`;
  assert.deepEqual(classesOf(line), []);
  assert.deepEqual(classesOf(["subject", "", "body", "", line].join("\n")), []);
  for (const t of [
    address,
    `<${address}>`,
    `Signed-off-by: someone <${address}>`,
    `Signed-off-by: dependabot <${address}>`,
    `Co-authored-by: dependabot[bot] <${address}>`,
    `signed-off-by: dependabot[bot] <${address}>`,
    `Signed-off-by: Dependabot[bot] <${address}>`,
    ` ${line}`,
    `${line} `,
    `${line} ${address}`,
    `x ${line}`,
    `Signed-off-by: dependabot[bot] <${j("support", "@", "github.com.fixture")}>`,
  ]) {
    assert.deepEqual([...new Set(classesOf(t))], ["email"], JSON.stringify(t));
  }
  // Anything more on the line makes the address a hit again, beside the other class's own.
  assert.deepEqual(classesOf(`${line} ${j("P", "D-1")}`), ["email", "decision"]);
});

test("decision: a public linter's two rule prefixes let their own ids by, and nothing else by", () => {
  for (const t of [j("GM-CM", "D-1"), j("OC-CM", "D-1"), j("rules/GM-CM", "D-012.md"), j("(OC-CM", "D-7)")]) {
    assert.deepEqual(classesOf(t), [], t);
  }
  for (const t of [
    j("CM", "D-1"),
    j("a/CM", "D-1"),
    j("fix-CM", "D-1"),
    j("FIX-CM", "D-1"),
    j("GM/CM", "D-1"),
    j("GM CM", "D-1"),
    j("gm-CM", "D-1"),
    j("XGM-CM", "D-1"),
    j("GM-P", "D-1"),
    j("OC-P", "D-1"),
    j("GM-D", "L-1"),
    j("GM-XM", "D-1"),
  ]) {
    assert.deepEqual(classesOf(t), ["decision"], t);
  }
  // One that passes hides no other on its line.
  assert.deepEqual(classesOf(j("GM-CM", "D-1 CM", "D-2")), ["decision"]);
});

// gosec's rule groups are written as a milestone is, a G and one digit, so they are hits, gosec named beside them or not.
test("milestone: G and one digit is a hit, a gosec group too", () => {
  for (const n of ["1", "2", "3", "4", "5", "6", "7"]) {
    assert.deepEqual(classesOf(j("G", n)), ["milestone"]);
    assert.deepEqual(classesOf(j("gosec G", n, " and G", "710")), ["milestone"]);
  }
});

test("load: allowLine wraps each expression, so no alternative matches part of a line", () => {
  const [c] = load(JSON.stringify({ version: 1, classes: [{ name: "x", what: "x", pattern: "x", allowLine: ["^ax$|bx$"] }] }));
  assert.equal(scan([c], "ax").length, 0);
  assert.equal(scan([c], "bx").length, 0);
  assert.equal(scan([c], "cbx").length, 1);
  assert.equal(scan([c], "axx").length, 2);
});

test("scan: one hit per match, at its line, with a CR at a line's end ignored", () => {
  const text = ["clean", j("P", "D-1 and P", "D-2\r"), j("process", "-1")].join("\n");
  assert.deepEqual(
    scan(classes, text).map((h) => [h.line, h.cls.name]),
    [
      [2, "decision"],
      [2, "decision"],
      [3, "agent"],
    ],
  );
  assert.deepEqual(scan(classes, undefined), []);
});

test("home: a way up of many steps is a hit, in single and doubled backslashes", () => {
  for (const by of ["\\", "\\\\"])
    for (const steps of [33, 100])
      assert.deepEqual(classesOf(j(`..${by}`.repeat(steps), "Us", "ers", by, "fixture")), ["home"], `${steps} steps, ${by.length} to a step`);
});

test("home: a line that is one long way up is read to its end", () => {
  for (const [slashes, bytes] of [[1, 20e6], [8, 10e6]]) {
    const step = j("..", "\\".repeat(slashes));
    const line = step.repeat(Math.ceil(bytes / step.length));
    assert.deepEqual(classesOf(line), [], `${slashes} to a step`);
    assert.deepEqual(classesOf(j(line, " /ho", "me/fixture")), ["home"], `${slashes} to a step, a path at the end`);
  }
});

test("load: refuses a file it cannot read whole", () => {
  const good = { version: 1, classes: [{ name: "x", what: "x", pattern: "x" }] };
  const bad = [
    { ...good, version: 2 },
    { version: 1, classes: [] },
    { version: 1, classes: [{ name: "X", what: "x", pattern: "x" }] },
    { version: 1, classes: [{ name: "x", what: "x", pattern: "x" }, { name: "x", what: "x", pattern: "y" }] },
    { version: 1, classes: [{ name: "x", what: "x", pattern: "x", flags: "g" }] },
    { version: 1, classes: [{ name: "x", what: "x", pattern: "x", flags: "y" }] },
    { version: 1, classes: [{ name: "x", what: "x", pattern: "(" }] },
    { version: 1, classes: [{ name: "x", what: "x", pattern: "x", allow: "x" }] },
    { version: 1, classes: [{ name: "x", what: "x", pattern: "x", allowGroup: -1 }] },
    { version: 1, classes: [{ name: "x", what: "x", pattern: "x", allowLine: "^x$" }] },
    { version: 1, classes: [{ name: "x", what: "x", pattern: "x", allowLine: ["x$"] }] },
    { version: 1, classes: [{ name: "x", what: "x", pattern: "x", allowLine: ["^x"] }] },
    { version: 1, classes: [{ name: "x", what: "x", pattern: "x", allowLine: ["^x\\$"] }] },
    { version: 1, classes: [{ name: "x", what: "x", pattern: "x", allowLine: ["^($"] }] },
    { version: 1, classes: [{ name: "x", what: "x", pattern: "x", allowLine: [1] }] },
    { version: 1, classes: [{ name: "x", pattern: "x" }] },
  ];
  assert.equal(load(JSON.stringify(good)).length, 1);
  for (const b of bad) assert.throws(() => load(JSON.stringify(b)), undefined, JSON.stringify(b));
});

test("unquote: reads git's quoted paths", () => {
  assert.equal(unquote("b/plain.txt"), "b/plain.txt");
  assert.equal(unquote('"b/a \\"b\\".txt"'), 'b/a "b".txt');
  assert.equal(unquote('"b/caf\\303\\251\\t.txt"'), "b/caf\u00e9\t.txt");
});

test("scanDiff: added lines at their new lines, paths, renames, and no header read inside a hunk", () => {
  const diff = [
    "diff --git a/a.txt b/a.txt",
    "index 1..2 100644",
    "--- a/a.txt",
    "+++ b/a.txt",
    "@@ -3 +3,2 @@",
    j("-old P", "D-1"),
    "+clean",
    j("++++ ", "process", "-1"),
    "@@ -10,0 +12 @@",
    j("+P", "D-2"),
    "\\ No newline at end of file",
    "diff --git a/old.txt b/new.txt",
    "similarity index 90%",
    "rename from old.txt",
    j("rename to ", "fable", "-x.txt"),
    j("--- a/", "old.txt"),
    j("+++ b/", "fable", "-x.txt"),
    "@@ -1 +1 @@",
    "-a",
    j("+P", "D-3"),
    "diff --git a/gone.txt b/gone.txt",
    "deleted file mode 100644",
    "--- a/gone.txt",
    "+++ /dev/null",
    "@@ -1 +0,0 @@",
    j("-P", "D-4"),
    "",
  ].join("\n");
  const { files, hits, added } = scanDiff(classes, diff);
  assert.deepEqual(files, ["a.txt", j("fable", "-x.txt")]);
  assert.deepEqual(
    hits.map((h) => [h.file, h.line, h.cls.name]),
    [
      [0, 4, "agent"],
      [0, 12, "decision"],
      [1, 0, "agent"],
      [1, 1, "decision"],
    ],
  );
  assert.deepEqual(
    added.map((a) => [a.file, a.line]),
    [
      [0, 0],
      [0, 3],
      [0, 4],
      [0, 12],
      [1, 0],
      [1, 1],
    ],
  );
  assert.throws(() => scanDiff(classes, "+++ b/a\n@@ -1 +1,2 @@\n+one\ndiff --git a/b b/b\n"));
});

// repo makes a clone with a base commit and a head commit on top of it, and returns their shas.
// repo makes a repository with a base commit and one more, which adds files (text or a Buffer) with
// message, made by t <t@example.com> unless who names another author or committer.
function repo(files, message, who = {}) {
  const dir = mkdtempSync(join(tmpdir(), "public-text-test-"));
  const git = (...a) =>
    execFileSync("git", ["-C", dir, "-c", "user.name=t", "-c", "user.email=t@example.com", "-c", "commit.gpgsign=false", ...a], {
      encoding: "utf8",
      env: { ...process.env, ...(a[0] === "commit" && a.includes("--allow-empty") ? who : {}) },
    });
  git("init", "-q");
  writeFileSync(join(dir, "README"), "base\n");
  git("add", "README");
  git("commit", "-q", "-m", "base");
  const base = git("rev-parse", "HEAD").trim();
  for (const [p, text] of Object.entries(files)) {
    mkdirSync(dirname(join(dir, p)), { recursive: true });
    writeFileSync(join(dir, p), text);
    git("add", p);
  }
  git("commit", "-q", "--allow-empty", "-m", message);
  return { dir, base, head: git("rev-parse", "HEAD").trim() };
}

function check(r, env, extra = [], revisions = undefined) {
  const lines = [];
  const code = run(["--patterns", patterns, "--repo", r.dir, ...extra], { BASE_SHA: r.base, HEAD_SHA: r.head, ...env }, (l) => lines.push(l), revisions);
  return { code, out: lines.join("\n") };
}

test("run: a clean pull request is 0", () => {
  const r = repo({ "a.txt": "nothing here\n" }, "add a.txt");
  const { code, out } = check(r, { PR_TITLE: "Add a.txt", PR_BODY: "Adds it.", GITHUB_EVENT_NAME: "pull_request" });
  assert.equal(code, 0, out);
  assert.match(out, /public-text: no hits over 1 files, the branch name, the title, the body and 1 commits' messages, identities and patches, and 0 earlier revisions of the title and body, without gitleaks/);
});

test("run: hits in a file, the title, the body and a message are 1, each named by place and class, never by text", () => {
  const home = j("/ho", "me/fixture/");
  const mail = j("someone", "@", "birdtable.fixture");
  const dec = j("X", "D-9");
  const sess = j("session_", "014a3uhWBYey8jPfkQ93");
  const agent = j("console", "-99");
  const r = repo({ "dir/a.txt": `one\n${home}\n`, [j("dir/", agent, ".txt")]: "x\n" }, `fix\n\nas ${dec} says`);
  const { code, out } = check(r, { PR_TITLE: `mail ${mail}`, PR_BODY: `line one\r\n${sess}` });
  assert.equal(code, 1, out);
  const want = [
    /::error file=dir\/a\.txt,line=2,title=public-text home::dir\/a\.txt, line 2: a home folder path/,
    /::error title=public-text agent::the path of file \d of the diff: an agent name/,
    /::error title=public-text email::the pull request's title: an email address/,
    /::error title=public-text session::the pull request's body, line 2: a session link or id/,
    new RegExp(`::error title=public-text decision::commit ${r.head}, message line 3: a decision id`),
    /public-text: 5 hits \(home 1, agent 1, email 1, session 1, decision 1\) over 2 files/,
  ];
  for (const w of want) assert.match(out, w);
  for (const t of [home, mail, dec, sess, agent]) assert.ok(!out.includes(t), `the log holds ${t}`);
});

test("run: a private tracker in a diff line, the body and a message is 1, and the word private is 0", () => {
  const issue = j("go-proc", "-private#480");
  const url = j("https://github.com/birdtable/go-proc", "-private/issues/480");
  const r = repo({ "a.txt": `one\nsee ${url}\n` }, `fix\n\nas ${issue} says`);
  const { code, out } = check(r, { PR_TITLE: "Fix it", PR_BODY: `line one\n${issue}` });
  assert.equal(code, 1, out);
  for (const w of [
    /::error file=a\.txt,line=2,title=public-text private::a\.txt, line 2: a private tracker's issue or a private repository's url/,
    /::error title=public-text private::the pull request's body, line 2: a private tracker's issue/,
    new RegExp(`::error title=public-text private::commit ${r.head}, message line 3: a private tracker's issue`),
    /public-text: 3 hits \(private 3\) over 1 files/,
  ]) {
    assert.match(out, w);
  }
  for (const t of [issue, url]) assert.ok(!out.includes(t), `the log holds ${t}`);
  const prose = "a private field, privately#3, and go-proc#49";
  const clean = check(repo({ "a.txt": `${prose}\n` }, `fix\n\n${prose}`), { PR_TITLE: "Private fields", PR_BODY: prose });
  assert.equal(clean.code, 0, clean.out);
});

test("run: a file git calls binary is checked, its content and its path", () => {
  const home = j("/ho", "me/fixture/");
  const dec = j("X", "D-9");
  const agent = j("console", "-99");
  const r = repo(
    {
      "blob.bin": Buffer.concat([Buffer.from([0, 1, 2]), Buffer.from(`\n${home}\n${dec}\n`)]),
      [j("bin/", agent, ".bin")]: Buffer.from([0, 1, 2, 10]),
    },
    "m",
  );
  const { code, out } = check(r, {});
  assert.equal(code, 1, out);
  for (const w of [
    /::error file=blob\.bin,line=2,title=public-text home::blob\.bin, line 2: a home folder path/,
    /::error file=blob\.bin,line=3,title=public-text decision::blob\.bin, line 3: a decision id/,
    /::error title=public-text agent::the path of file \d of the diff: an agent name/,
    /public-text: 3 hits \(agent 1, home 1, decision 1\) over 2 files/,
  ]) {
    assert.match(out, w);
  }
  for (const t of [home, dec, agent]) assert.ok(!out.includes(t), `the log holds ${t}`);
});

test("run: a record separator in a message hides nothing after it", () => {
  const dec = j("X", "D-8");
  const r = repo({ "a.txt": "x\n" }, `fix\n\nclean line\x1e${dec} after a record separator\nlast`);
  const { code, out } = check(r, {});
  assert.equal(code, 1, out);
  assert.match(out, new RegExp(`::error title=public-text decision::commit ${r.head}, message line 3: a decision id`));
  assert.ok(!out.includes(dec));
});

test("run: each commit's author and committer are checked, and named by place, never by text", () => {
  const mail = j("someone", "@", "birdtable.fixture");
  const agent = j("console", "-99");
  const r = repo({ "a.txt": "x\n" }, "m", {
    GIT_AUTHOR_NAME: "A",
    GIT_AUTHOR_EMAIL: mail,
    GIT_COMMITTER_NAME: agent,
    GIT_COMMITTER_EMAIL: "1+a@users.noreply.github.com",
  });
  const { code, out } = check(r, {});
  assert.equal(code, 1, out);
  assert.match(out, new RegExp(`::error title=public-text email::commit ${r.head}, author: an email address`));
  assert.match(out, new RegExp(`::error title=public-text agent::commit ${r.head}, committer: an agent name`));
  assert.match(out, /public-text: 2 hits \(email 1, agent 1\) over 1 files, the branch name, the title, the body and 1 commits' messages, identities and patches/);
  for (const t of [mail, agent]) assert.ok(!out.includes(t), `the log holds ${t}`);
  // A no-reply author and committer are clean.
  assert.equal(check(repo({ "a.txt": "x\n" }, "m", { GIT_AUTHOR_EMAIL: "noreply@github.com" }), {}).code, 0);
});

test("run: a commit message signed off by Dependabot is 0, and the address on another line is 1", () => {
  const address = j("support", "@", "github.com");
  const signed = `Bump x from 1 to 2\n\nBumps x.\n\nSigned-off-by: dependabot[bot] <${address}>\n`;
  const ok = check(repo({ "a.txt": "x\n" }, signed), {});
  assert.equal(ok.code, 0, ok.out);
  const r = repo({ "a.txt": "x\n" }, `${signed}Mail ${address} for help.\n`);
  const { code, out } = check(r, {});
  assert.equal(code, 1, out);
  assert.match(out, new RegExp(`::error title=public-text email::commit ${r.head}, message line 6: an email address`));
  assert.match(out, /public-text: 1 hits \(email 1\)/);
  assert.ok(!out.includes(address), "the log holds the address");
});

test("run: a body signed with a lent session's label is 1, in each form, and a near miss is 0", () => {
  const r = repo({ "a.txt": "x\n" }, "m");
  for (const label of [j("L-se", "c-1"), j("W", "-2"), j("L-he", "avy"), j("L-pro", "ver"), j("L-sp", "are")]) {
    const { code, out } = check(r, { PR_TITLE: "t", PR_BODY: `Fixes it.\n\n${label}` });
    assert.equal(code, 1, out);
    assert.match(out, /::error title=public-text agent::the pull request's body, line 3: an agent name/);
    assert.ok(!out.includes(label), `the log holds ${label}`);
  }
  const near = [j("URL-se", "c-1"), j("L-sha", "ped"), j("W", "-2b")].join(" ");
  assert.equal(check(r, { PR_TITLE: "t", PR_BODY: `Fixes it.\n\n${near}` }).code, 0);
});

test("run: each ci team agent name is 1, and a near miss is 0", () => {
  const r = repo({ "a.txt": "x\n" }, "m");
  for (const name of [j("ci-", "lead"), j("ci-", "review"), j("ci-", "lander"), j("ci-", "2"), j("ci-", "17")]) {
    const { code, out } = check(r, { PR_TITLE: "t", PR_BODY: `Fixes it.\n\nas ${name} asked` });
    assert.equal(code, 1, `${name}: ${out}`);
    assert.match(out, /::error title=public-text agent::the pull request's body, line 3: an agent name/);
    assert.ok(!out.includes(name), `the log holds ${name}`);
  }
  const near = [j("ci-", "private"), j("ci-", "leader"), j("pci-", "2"), j("ci-", "2b"), j("ci", "2"), "birdtable/ci"].join(" ");
  assert.equal(check(r, { PR_TITLE: "t", PR_BODY: `Fixes it.\n\n${near}` }).code, 0);
});

test("run: in Actions the pull request comes from the event's file, never from the environment", () => {
  const r = repo({ "a.txt": "x\n" }, "m");
  const dir = mkdtempSync(join(tmpdir(), "public-text-test-"));
  const event = (pull_request) => {
    const f = join(dir, `e${Math.random()}.json`);
    writeFileSync(f, JSON.stringify({ pull_request }));
    return { GITHUB_ACTIONS: "true", GITHUB_EVENT_NAME: "pull_request", GITHUB_EVENT_PATH: f };
  };
  const none = { title: [], body: [] };
  const ck = (env) => check(r, env, [], none);
  const agent = j("console", "-99");
  const pr = { base: { sha: r.base }, head: { sha: r.head }, title: "t", body: null };
  // The event's title is read, and the environment's clean one is not.
  const hit = ck({ ...event({ ...pr, title: `as ${agent}` }), PR_TITLE: "clean", PR_BODY: "clean" });
  assert.equal(hit.code, 1, hit.out);
  assert.match(hit.out, /::error title=public-text agent::the pull request's title: an agent name/);
  assert.ok(!hit.out.includes(agent));
  // A null body is an empty one.
  assert.equal(ck(event(pr)).code, 0);
  // In Actions, a run not given the pull request's earlier revisions reads nothing.
  const unread = check(r, event(pr));
  assert.equal(unread.code, 2, unread.out);
  assert.match(unread.out, /the pull request's earlier revisions were not read/);
  // The event's shas are read, and the environment's are not.
  assert.equal(ck(event({ ...pr, head: { sha: "HEAD" } })).code, 2);
  assert.equal(ck(event({ ...pr, base: undefined })).code, 2);
  assert.equal(ck(event({ ...pr, title: 7 })).code, 2);
  assert.equal(ck(event(null)).code, 2);
  assert.equal(ck({ GITHUB_ACTIONS: "true", GITHUB_EVENT_NAME: "pull_request" }).code, 2);
  assert.equal(ck({ ...event(pr), GITHUB_EVENT_PATH: join(dir, "none.json") }).code, 2);
});

test("run: anything but a pull_request event, a bad sha, a bad patterns file or bad arguments are 2", () => {
  const r = repo({ "a.txt": "x\n" }, "m");
  assert.equal(check(r, { GITHUB_EVENT_NAME: "pull_request_target" }).code, 2);
  assert.equal(check(r, { GITHUB_EVENT_NAME: "push" }).code, 2);
  assert.equal(check({ ...r, head: "HEAD" }, {}).code, 2);
  assert.equal(check({ ...r, base: r.base.slice(0, 12) }, {}).code, 2);
  assert.equal(check({ ...r, base: "0".repeat(40) }, {}).code, 2);
  const bad = join(mkdtempSync(join(tmpdir(), "public-text-test-")), "p.json");
  writeFileSync(bad, "{");
  assert.equal(run(["--patterns", bad, "--repo", r.dir], { BASE_SHA: r.base, HEAD_SHA: r.head }, () => {}), 2);
  assert.equal(run(["--patterns", patterns], { BASE_SHA: r.base, HEAD_SHA: r.head }, () => {}), 2);
  assert.equal(run(["--patterns", patterns, "--repo", r.dir, "--other", "x"], { BASE_SHA: r.base, HEAD_SHA: r.head }, () => {}), 2);
});

// fake writes a stand-in for gitleaks that checks how it was called, and reports each line of its
// input that holds FAKE-SECRET, as rule fake-rule under secrets-rules.toml and fake-testdata-rule under
// gitleaks-testdata.toml, or exits 3 when its input holds FAIL. Like the real one, it finds the canary on
// the line that is the canary, and it passes over an input that holds SKIPPED, unread, as gitleaks
// passes over one it takes for a binary file.
function fake() {
  const dir = mkdtempSync(join(tmpdir(), "public-text-fake-"));
  const bin = join(dir, "gitleaks");
  writeFileSync(
    bin,
    `#!/usr/bin/env node
const fs = require("node:fs");
const a = process.argv.slice(2);
const at = (f) => a[a.indexOf(f) + 1];
const want = ["--config", "--gitleaks-ignore-path", "--ignore-gitleaks-allow", "--redact", "--exit-code", "--report-path"];
for (const w of want) if (!a.includes(w)) { console.error("missing " + w); process.exit(4); }
if (a.includes("--max-target-megabytes")) { console.error("a size limit"); process.exit(4); }
if (!(a[0] === "dir" && a[1] === ".")) { console.error("not the folder"); process.exit(4); }
const configs = { ${JSON.stringify(join(here, "secrets-rules.toml"))}: "fake-rule", ${JSON.stringify(join(here, "gitleaks-testdata.toml"))}: "fake-testdata-rule", ${JSON.stringify(join(here, "gitleaks-gosum.toml"))}: "fake-gosum-rule" };
const rule = configs[at("--config")];
if (!rule) { console.error("config"); process.exit(4); }
const top = fs.realpathSync(at("--gitleaks-ignore-path"));
if (fs.realpathSync(process.cwd()) !== top + "/inputs" || fs.readdirSync(top).join() !== "inputs") { console.error("cwd"); process.exit(4); }
const names = fs.readdirSync(".");
if (names.length === 0 || names.some((n) => !/^\\d+$/.test(n))) { console.error("inputs"); process.exit(4); }
if (Object.keys(process.env).some((k) => k.startsWith("GITLEAKS"))) { console.error("env"); process.exit(4); }
const found = [];
for (const n of names) {
  const raw = fs.readFileSync(n);
  if (raw.length > ${gitleaksPiece}) { console.error("size"); process.exit(4); }
  const input = raw.toString("utf8");
  if (input.includes("FAIL")) { console.error("it failed"); process.exit(3); }
  if (input.includes("SKIPPED")) continue;
  if (!input.startsWith(${JSON.stringify(gitleaksHead + "\n")})) { console.error("head"); process.exit(4); }
  input.split("\\n").forEach((l, i) => {
    if (l === ${JSON.stringify(gitleaksCanary)}) found.push({ RuleID: ${JSON.stringify(canaryRule)}, File: n, StartLine: i + 1, Secret: "REDACTED" });
    if (l.includes("FAKE-SECRET")) found.push({ RuleID: rule, File: n, StartLine: i + 1, EndLine: i + 1, StartColumn: 2, EndColumn: l.length + 1, Secret: "REDACTED" });
  });
}
fs.appendFileSync(__dirname + "/starts", JSON.stringify([rule, names.length]) + "\\n");
fs.writeFileSync(at("--report-path"), JSON.stringify(found));
`,
  );
  chmodSync(bin, 0o755);
  return bin;
}

test("run: gitleaks's findings in the diff, the title, the body and a message are named by place, and its failure is 2", () => {
  const bin = fake();
  const r = repo({ "a.txt": "one\ntwo FAKE-SECRET\n", "b.txt": "clean\n" }, "m\n\nFAKE-SECRET");
  const { code, out } = check(r, { PR_TITLE: "FAKE-SECRET", PR_BODY: "x\nFAKE-SECRET", GITLEAKS_CONFIG: "/nowhere" }, ["--gitleaks", bin]);
  assert.equal(code, 1, out);
  for (const w of [
    /::error file=a\.txt,line=2,title=public-text secret::a\.txt, line 2: a secret \(gitleaks rule fake-rule\)/,
    /::error title=public-text secret::the pull request's title: a secret/,
    /::error title=public-text secret::the pull request's body, line 2: a secret/,
    new RegExp(`::error title=public-text secret::commit ${r.head}, message line 3: a secret`),
    /public-text: 4 hits \(secret 4\) over 2 files, the branch name, the title, the body and 1 commits' messages, identities and patches, and 0 earlier revisions of the title and body, with gitleaks/,
  ]) {
    assert.match(out, w);
  }
  // A relative path to gitleaks is read from the folder the check was started in.
  // A file whose path gitleaks hits is named by its number, in every line about it.
  const p = repo({ "FAKE-SECRET/a.txt": "FAKE-SECRET\n" }, "m");
  const named = check(p, {}, ["--gitleaks", bin]);
  assert.equal(named.code, 1, named.out);
  assert.match(named.out, /::error title=public-text secret::the path of file 1 of the diff: a secret/);
  assert.match(named.out, /::error title=public-text secret::file 1 of the diff, line 1: a secret/);
  assert.ok(!named.out.includes("FAKE-SECRET/a.txt"));
  const rel = check(r, { PR_TITLE: "FAKE-SECRET" }, ["--gitleaks", relative(process.cwd(), bin)]);
  assert.equal(rel.code, 1, rel.out);
  assert.equal(check(r, { PR_TITLE: "FAIL" }, ["--gitleaks", bin]).code, 2);
  assert.equal(check(r, {}, ["--gitleaks", join(dirname(bin), "missing")]).code, 2);
});

test("testdataPath is a golangci-lint plugin's testdata JSON at the repository's root, and nothing else", () => {
  for (const p of [
    "plugins/golangci-lint/v2.6.0/testdata/cases/basic/response.json",
    "plugins/golangci-lint/2.6.0/testdata/a.json",
  ]) {
    assert.ok(testdataPath.test(p), p);
  }
  for (const p of [
    "plugins/golangci-lint/v2.6.0/cases/basic/response.json",
    "plugins/golangci-lint/v2.6.0/testdata/cases/basic/response.txt",
    "plugins/golangci-lint/v2.6.0/testdata/cases/basic/response.json.txt",
    "vendor/plugins/golangci-lint/v2.6.0/testdata/a.json",
    "plugins/golangci-lint/testdata/a.json",
    "plugins/golangci-lint/v2.6.0/x/testdata/a.json",
    "plugins/other/v2.6.0/testdata/a.json",
  ]) {
    assert.ok(!testdataPath.test(p), p);
  }
});

test("run: a testdata JSON's added lines go to gitleaks with gitleaks-testdata.toml, and its path and every other line with secrets-rules.toml", () => {
  const bin = fake();
  const td = "plugins/golangci-lint/v2.6.0/testdata/cases/a/response.json";
  const r = repo(
    {
      [td]: "clean\nFAKE-SECRET\n",
      "plugins/golangci-lint/v2.6.0/cases/a/response.json": "FAKE-SECRET\n",
      "plugins/golangci-lint/v2.6.0/testdata/cases/a/response.txt": "FAKE-SECRET\n",
      "vendor/plugins/golangci-lint/v2.6.0/testdata/a.json": "FAKE-SECRET\n",
      "plugins/golangci-lint/v2/testdata/FAKE-SECRET.json": "clean\nFAKE-SECRET\n",
    },
    "m",
  );
  const { code, out } = check(r, {}, ["--gitleaks", bin]);
  assert.equal(code, 1, out);
  for (const w of [
    new RegExp(`${td.replace(/\./g, "\\.")}, line 2: a secret \\(gitleaks rule fake-testdata-rule\\)`),
    /plugins\/golangci-lint\/v2\.6\.0\/cases\/a\/response\.json, line 1: a secret \(gitleaks rule fake-rule\)/,
    /plugins\/golangci-lint\/v2\.6\.0\/testdata\/cases\/a\/response\.txt, line 1: a secret \(gitleaks rule fake-rule\)/,
    /vendor\/plugins\/golangci-lint\/v2\.6\.0\/testdata\/a\.json, line 1: a secret \(gitleaks rule fake-rule\)/,
    /the path of file \d of the diff: a secret \(gitleaks rule fake-rule\)/,
    /file \d of the diff, line 2: a secret \(gitleaks rule fake-testdata-rule\)/,
    /public-text: 6 hits \(secret 6\)/,
  ]) {
    assert.match(out, w);
  }
});

test("gosumPath is go.sum or go.work.sum in any folder, or a .sum file in tools/, and nothing else", () => {
  for (const p of ["go.sum", "go.work.sum", "a/go.sum", "a/b/go.work.sum", "tools/hatch.sum", "tools/changie.sum"]) {
    assert.ok(gosumPath.test(p), p);
  }
  for (const p of [
    "docs/x.sum",
    "x.sum",
    "ago.sum",
    "a/xgo.sum",
    "go.sum.txt",
    "go.sum/a.go",
    "go.mod",
    "go.work",
    "go_sum",
    "goXsum",
    "go.workXsum",
    "tools/a/b.sum",
    "a/tools/hatch.sum",
    "tools/hatch.sum.txt",
    "tools/.sum/a",
  ]) {
    assert.ok(!gosumPath.test(p), p);
  }
});

test("run: a checksum file's added lines go to gitleaks with gitleaks-gosum.toml, and its path and every other line with secrets-rules.toml", () => {
  const bin = fake();
  const r = repo(
    {
      "go.sum": "clean\nFAKE-SECRET\n",
      "tools/hatch.sum": "FAKE-SECRET\n",
      "docs/x.sum": "FAKE-SECRET\n",
      "a.go": "FAKE-SECRET\n",
      "FAKE-SECRET/go.sum": "clean\nFAKE-SECRET\n",
    },
    "m\n\nFAKE-SECRET",
  );
  const { code, out } = check(r, { PR_TITLE: "FAKE-SECRET" }, ["--gitleaks", bin]);
  assert.equal(code, 1, out);
  for (const w of [
    /::error file=go\.sum,line=2,title=public-text secret::go\.sum, line 2: a secret \(gitleaks rule fake-gosum-rule\)/,
    /tools\/hatch\.sum, line 1: a secret \(gitleaks rule fake-gosum-rule\)/,
    /docs\/x\.sum, line 1: a secret \(gitleaks rule fake-rule\)/,
    /a\.go, line 1: a secret \(gitleaks rule fake-rule\)/,
    /the path of file \d of the diff: a secret \(gitleaks rule fake-rule\)/,
    /file \d of the diff, line 2: a secret \(gitleaks rule fake-gosum-rule\)/,
    /the pull request's title: a secret \(gitleaks rule fake-rule\)/,
    new RegExp(`commit ${r.head}, message line 3: a secret \\(gitleaks rule fake-rule\\)`),
    /public-text: 8 hits \(secret 8\)/,
  ]) {
    assert.match(out, w);
  }
});

test("run: the real gitleaks finds a secret that the pull request tries to hide from it", (t) => {
  const bin = process.env.GITLEAKS;
  if (!bin) {
    assert.ok(!process.env.CI, "CI is set and GITLEAKS is not, so this test cannot run");
    t.diagnostic("GITLEAKS is not set, so the real gitleaks was not run");
    return;
  }
  // A fixed key, derived so it is never a literal here. A random one was missed now and then:
  // generic-api-key passes over a value holding one of its stopwords ("spec", "hook", "team"…),
  // and about one random key in eighty holds one. This one holds none, so the real gitleaks finds it.
  const key = createHash("sha512")
    .update("public-text fixture 3")
    .digest("base64")
    .replace(/[^A-Za-z0-9]/g, "")
    .slice(0, 40);
  const line = j("aws_", "secret = ", JSON.stringify(key));
  const first = repo({ "a.txt": `${line}\n` }, "m");
  const found = check(first, {}, ["--gitleaks", bin]);
  assert.equal(found.code, 1, found.out);
  assert.match(found.out, /a\.txt, line 1: a secret \(gitleaks rule /);
  assert.ok(!found.out.includes(key), "the log holds the secret");
  // The same line with an inline allow, beside an ignore file and a config that allows every path.
  const r = repo(
    {
      "a.txt": `${line} # ${j("gitleaks", ":allow")}\n`,
      ".gitleaksignore": "a.txt:generic-api-key:1\n",
      ".gitleaks.toml": "[allowlist]\npaths = ['''.*''']\n",
    },
    "m",
  );
  const hidden = check(r, {}, ["--gitleaks", bin]);
  assert.equal(hidden.code, 1, hidden.out);
  assert.match(hidden.out, /a\.txt, line 1: a secret \(gitleaks rule /);
});

test("run: the real gitleaks allows a linter list in a golangci-lint plugin's testdata, and nothing else", (t) => {
  const bin = process.env.GITLEAKS;
  if (!bin) {
    assert.ok(!process.env.CI, "CI is set and GITLEAKS is not, so this test cannot run");
    t.diagnostic("GITLEAKS is not set, so the real gitleaks was not run");
    return;
  }
  const k = j("ke", "y");
  const at = (o) => JSON.stringify(o);
  // A linter list as a plugin's recorded response holds it, on one line and printed with spaces.
  const list = [
    at([{ [k]: "exhaustruct_v5", on: false }, { [k]: "err113", on: true }, { [k]: "govet", on: true }]),
    "{",
    `  "${k}": "exhaustruct_v5",`,
    '  "on": false',
    "}",
    "",
  ].join("\n");
  // 40 lower-case hex, of entropy 3.8: above the 3.5 that generic-api-key wants, as a real key's is.
  const hex = createHash("sha1").update("public-text fixture 2b").digest("hex");
  const mixed = createHash("sha256").update("public-text fixture 3").digest("base64").replace(/[^A-Za-z0-9]/g, "").slice(0, 32);
  const tok = j("tok", "en");
  const td = "plugins/golangci-lint/v2.6.0/testdata/cases";
  const files = {
    // 1. passes: the list at that path.
    [`${td}/basic/response.json`]: list,
    // 2. fails: a 40-character lower-case hex value under key at that path.
    [`${td}/hex/response.json`]: `${at({ [k]: hex })}\n`,
    // 3. fails: a mixed-case, high-entropy value under key at that path.
    [`${td}/mixed/response.json`]: `${at({ [k]: mixed })}\n`,
    // 4. fails: the same list at other paths.
    "plugins/golangci-lint/v2.6.0/cases/basic/response.json": list,
    [`${td}/basic/response.txt`]: list,
    [`vendor/${td}/basic/response.json`]: list,
    // 5. fails: a value under another field name at that path, alone and beside an allowed key, and
    // a longer field name that ends in key.
    [`${td}/other/response.json`]: [
      at({ [tok]: mixed }),
      at({ [k]: "exhaustruct_v5", [tok]: mixed }),
      at({ [j("x_", k)]: "exhaustruct_v5" }),
      "",
    ].join("\n"),
    // 6. the seam of the testdata run: a file at that path whose added lines hold the allowed list
    // and also a value under another field name is still flagged at that line, and only there.
    [`${td}/seam/response.json`]: `${list}{\n  "${tok}": "${mixed}"\n}\n`,
  };
  const { code, out } = check(repo(files, "m"), {}, ["--gitleaks", bin]);
  assert.equal(code, 1, out);
  const want = [
    [`${td}/hex/response.json`, 1],
    [`${td}/mixed/response.json`, 1],
    ["plugins/golangci-lint/v2.6.0/cases/basic/response.json", 1],
    ["plugins/golangci-lint/v2.6.0/cases/basic/response.json", 3],
    [`${td}/basic/response.txt`, 1],
    [`${td}/basic/response.txt`, 3],
    [`vendor/${td}/basic/response.json`, 1],
    [`vendor/${td}/basic/response.json`, 3],
    [`${td}/other/response.json`, 1],
    [`${td}/other/response.json`, 2],
    [`${td}/other/response.json`, 3],
    [`${td}/seam/response.json`, 7],
  ];
  for (const [f, line] of want) {
    assert.ok(out.includes(`::error file=${f},line=${line},title=public-text secret::${f}, line ${line}: a secret (gitleaks rule generic-api-key)`), `${f}:${line}\n${out}`);
  }
  assert.ok(!out.includes(`file=${td}/basic/response.json,`), out);
  assert.match(out, new RegExp(`public-text: ${want.length} hits \\(secret ${want.length}\\)`));
  assert.ok(!out.includes(hex) && !out.includes(mixed), "the log holds the secret");
});

// history is a repository with one commit on main, and the means to add more: git, run in it, and
// put, which writes a file and stages every change.
function history() {
  const dir = mkdtempSync(join(tmpdir(), "public-text-test-"));
  const git = (...a) =>
    execFileSync("git", ["-C", dir, "-c", "user.name=t", "-c", "user.email=t@example.com", "-c", "commit.gpgsign=false", "-c", "init.defaultBranch=main", ...a], {
      encoding: "utf8",
    }).trim();
  const put = (p, text) => {
    mkdirSync(dirname(join(dir, p)), { recursive: true });
    writeFileSync(join(dir, p), text);
    git("add", "-A");
  };
  git("init", "-q");
  put("README", "base\n");
  git("commit", "-q", "-m", "base");
  return { dir, git, put };
}

test("run: a planted name a later commit removes is 1, read in the commit that added it, and a clean history is 0", () => {
  const home = j("/ho", "me/fixture/");
  const agent = j("console", "-99");
  const { dir, git, put } = history();
  const base = git("rev-parse", "HEAD");
  put("a.txt", `keep\n${home}\n`);
  git("commit", "-q", "-m", "one");
  const one = git("rev-parse", "HEAD");
  put("a.txt", "keep\n");
  put(j("dir/", agent, ".txt"), `${home}\n`);
  git("commit", "-q", "-m", "two");
  const two = git("rev-parse", "HEAD");
  git("rm", "-q", j("dir/", agent, ".txt"));
  put("dir/b.txt", "x\n");
  git("commit", "-q", "-m", "three");
  const { code, out } = check({ dir, base, head: git("rev-parse", "HEAD") }, {});
  assert.equal(code, 1, out);
  for (const w of [
    new RegExp(`::error title=public-text home::commit ${one}, a\\.txt, line 2: a home folder path`),
    new RegExp(`::error title=public-text agent::commit ${two}, the path of file 2 of its patch: an agent name`),
    new RegExp(`::error title=public-text home::commit ${two}, file 2 of its patch, line 1: a home folder path`),
    /public-text: 3 hits \(home 2, agent 1\) over 2 files, the branch name, the title, the body and 3 commits' messages, identities and patches/,
  ]) {
    assert.match(out, w);
  }
  for (const t of [home, agent]) assert.ok(!out.includes(t), `the log holds ${t}`);
  // The same history with nothing planted is 0.
  const c = history();
  const cbase = c.git("rev-parse", "HEAD");
  c.put("a.txt", "keep\nsoon gone\n");
  c.git("commit", "-q", "-m", "one");
  c.put("a.txt", "keep\n");
  c.git("commit", "-q", "-m", "two");
  const clean = check({ dir: c.dir, base: cbase, head: c.git("rev-parse", "HEAD") }, {});
  assert.equal(clean.code, 0, clean.out);
});

test("run: a merge's own lines are read, and the base's commits a merge brings in are not read again", () => {
  const dec = j("X", "D-9");
  const agent = j("console", "-99");
  const { dir, git, put } = history();
  git("checkout", "-q", "-b", "work");
  put("a.txt", "a\n");
  git("commit", "-q", "-m", "a");
  git("checkout", "-q", "main");
  // The base's own commit, public already on the base: not this pull request's text.
  put("b.txt", `${dec}\n`);
  git("commit", "-q", "-m", `main\n\nas ${dec}`);
  const base = git("rev-parse", "HEAD");
  git("checkout", "-q", "work");
  git("merge", "-q", "--no-ff", "--no-commit", "main");
  put("c.txt", `${agent}\n`);
  git("commit", "-q", "-m", "merge main");
  const merge = git("rev-parse", "HEAD");
  git("rm", "-q", "c.txt");
  git("commit", "-q", "-m", "drop c.txt");
  const { code, out } = check({ dir, base, head: git("rev-parse", "HEAD") }, {});
  assert.equal(code, 1, out);
  assert.match(out, new RegExp(`::error title=public-text agent::commit ${merge}, c\\.txt, line 1: an agent name`));
  assert.match(out, /public-text: 1 hits \(agent 1\) over 1 files, the branch name, the title, the body and 3 commits' messages, identities and patches/);
  assert.ok(!out.includes(agent), "the log holds the name");
});

test("run: an earlier title or body revision that held a planted name is 1, named by its time, and the body's own lines once", () => {
  const r = repo({ "a.txt": "x\n" }, "m");
  const sess = j("session_", "014a3uhWBYey8jPfkQ93");
  const agent = j("console", "-99");
  const dec = j("X", "D-9");
  const body = `Fixes it.\n\nnow ${dec}`;
  const revisions = {
    title: [
      { at: "2026-12-07T08:00:00Z", text: `t ${agent}` },
      { at: "2026-12-07T08:01:00Z", text: "t" },
    ],
    body: [
      { at: "2026-12-07T08:00:00Z", text: `Fixes it.\r\n${sess}` },
      { at: "2026-12-07T08:05:00.123Z", text: body },
    ],
  };
  const { code, out } = check(r, { PR_TITLE: "t", PR_BODY: body }, [], revisions);
  assert.equal(code, 1, out);
  for (const w of [
    /::error title=public-text decision::the pull request's body, line 3: a decision id/,
    /::error title=public-text agent::the pull request's title before 2026-12-07T08:00:00Z: an agent name/,
    /::error title=public-text session::the pull request's body as it was at 2026-12-07T08:00:00Z, line 2: a session link or id/,
    /public-text: 3 hits \(decision 1, agent 1, session 1\) over 1 files, the branch name, the title, the body and 1 commits' messages, identities and patches, and 4 earlier revisions of the title and body, without gitleaks/,
  ]) {
    assert.match(out, w);
  }
  for (const t of [sess, agent, dec]) assert.ok(!out.includes(t), `the log holds ${t}`);
  // A history with nothing planted is 0.
  const clean = { title: [{ at: "2026-12-07T08:00:00Z", text: "an older title" }], body: [{ at: "2026-12-07T08:00:00Z", text: "an older body" }] };
  const ok = check(r, { PR_TITLE: "t", PR_BODY: "now" }, [], clean);
  assert.equal(ok.code, 0, ok.out);
  // Revisions run cannot read are 2.
  for (const bad of [{ title: [] }, { title: [], body: [{ at: "yesterday", text: "x" }] }, { title: [{ at: "2026-12-07T08:00:00Z" }], body: [] }, null]) {
    assert.equal(check(r, {}, [], bad).code, 2, JSON.stringify(bad));
  }
});

test("run: gitleaks reads each commit's patch and each earlier revision, and names each by place", () => {
  const bin = fake();
  const { dir, git, put } = history();
  const base = git("rev-parse", "HEAD");
  put("a.txt", "one FAKE-SECRET\n");
  git("commit", "-q", "-m", "one");
  const one = git("rev-parse", "HEAD");
  put("a.txt", "clean\n");
  git("commit", "-q", "-m", "two");
  const revisions = {
    title: [{ at: "2026-12-07T08:00:00Z", text: "FAKE-SECRET" }],
    body: [{ at: "2026-12-07T08:00:00Z", text: "x\nFAKE-SECRET\nkept FAKE-SECRET" }],
  };
  const { code, out } = check({ dir, base, head: git("rev-parse", "HEAD") }, { PR_TITLE: "t", PR_BODY: "kept FAKE-SECRET" }, ["--gitleaks", bin], revisions);
  assert.equal(code, 1, out);
  for (const w of [
    new RegExp(`::error title=public-text secret::commit ${one}, a\\.txt, line 1: a secret \\(gitleaks rule fake-rule\\)`),
    /::error title=public-text secret::the pull request's title before 2026-12-07T08:00:00Z: a secret/,
    /::error title=public-text secret::the pull request's body as it was at 2026-12-07T08:00:00Z, line 2: a secret/,
    /::error title=public-text secret::the pull request's body, line 1: a secret/,
    /public-text: 4 hits \(secret 4\)/,
  ]) {
    assert.match(out, w);
  }
});

// eventFile writes an event file whose pull request is node, and returns its path.
function eventFile(node) {
  const f = join(mkdtempSync(join(tmpdir(), "public-text-test-")), "event.json");
  writeFileSync(f, JSON.stringify({ pull_request: node }));
  return f;
}

test("fetchRevisions reads every page of the body's edits and the title's renames, and refuses what it cannot read", async () => {
  const env = { GITHUB_EVENT_PATH: eventFile({ node_id: "PR_kwDOA1b2c3" }), GITHUB_TOKEN: "fixture", GITHUB_GRAPHQL_URL: "https://graphql.invalid/graphql" };
  const pages = {
    "userContentEdits:": { hasNextPage: true, endCursor: "c1", nodes: [{ editedAt: "2026-12-07T08:05:00Z", deletedAt: null, diff: "second" }] },
    "userContentEdits:c1": {
      hasNextPage: false,
      endCursor: null,
      nodes: [
        { editedAt: "2026-12-07T08:01:00Z", deletedAt: "2026-12-07T08:02:00Z", diff: null },
        { editedAt: "2026-12-07T08:00:00Z", deletedAt: null, diff: "first" },
      ],
    },
    "timelineItems:": { hasNextPage: false, endCursor: null, nodes: [{ createdAt: "2026-12-07T08:03:00Z", previousTitle: "old title" }] },
  };
  const calls = [];
  const get = (answer) => async (url, init) => {
    const q = JSON.parse(init.body);
    calls.push({ url, auth: init.headers.authorization, id: q.variables.id });
    const field = q.query.includes("userContentEdits") ? "userContentEdits" : "timelineItems";
    return answer(field, q.variables.after ?? "");
  };
  const page = (field, after) => {
    const p = pages[`${field}:${after}`];
    return { ok: true, status: 200, json: async () => ({ data: { node: { [field]: { pageInfo: { hasNextPage: p.hasNextPage, endCursor: p.endCursor }, nodes: p.nodes } } } }) };
  };
  // fetchRevisions takes the token: each call is given a copy of its env, which holds no GITHUB_TOKEN
  // after it, read or refused.
  const taken = (e) => assert.ok(!Object.hasOwn(e, "GITHUB_TOKEN"), "the env still holds GITHUB_TOKEN");
  const mine = { ...env };
  const got = await fetchRevisions(mine, get(page));
  taken(mine);
  assert.deepEqual(got, {
    title: [{ at: "2026-12-07T08:03:00Z", text: "old title" }],
    body: [
      { at: "2026-12-07T08:05:00Z", text: "second" },
      { at: "2026-12-07T08:00:00Z", text: "first" },
    ],
  });
  assert.equal(calls.length, 3);
  for (const c of calls) assert.deepEqual(c, { url: env.GITHUB_GRAPHQL_URL, auth: "bearer fixture", id: "PR_kwDOA1b2c3" });
  // Every failure throws its own refusal, and none says the token. Each row names the refusal it
  // expects, so a row is never passed by a later refusal of another field.
  const answer = (v, status = 200) => get(() => ({ ok: status === 200, status, json: async () => v }));
  // The body's edits as one page, and the title's renames as an empty last page.
  const answerPage = (pageInfo, nodes) =>
    get((field) =>
      field === "userContentEdits"
        ? { ok: true, status: 200, json: async () => ({ data: { node: { userContentEdits: { pageInfo, nodes } } } }) }
        : { ok: true, status: 200, json: async () => ({ data: { node: { timelineItems: { pageInfo: { hasNextPage: false, endCursor: null }, nodes: [] } } } }) },
    );
  // The body's edits as page answers them, and the title's renames as nodes.
  const answerTimeline = (nodes) =>
    get((field, after) =>
      field === "timelineItems"
        ? { ok: true, status: 200, json: async () => ({ data: { node: { timelineItems: { pageInfo: { hasNextPage: false, endCursor: null }, nodes } } } }) }
        : page(field, after),
    );
  const edit = /answered a body edit that is not deleted and has no diff/;
  const rename = /answered a title rename with no earlier title or no time/;
  const refused = [
    [{ ...env, GITHUB_TOKEN: "" }, get(page), /GITHUB_TOKEN is not set/],
    [{ ...env, GITHUB_GRAPHQL_URL: "http://graphql.invalid/graphql" }, get(page), /GITHUB_GRAPHQL_URL is not an https url/],
    [{ ...env, GITHUB_EVENT_PATH: eventFile({ node_id: "a b" }) }, get(page), /the event names no pull request's node/],
    [{ ...env, GITHUB_EVENT_PATH: undefined }, get(page), /GITHUB_EVENT_PATH is not set/],
    [env, answer({}, 403), /answered 403 for the pull request's userContentEdits/],
    [env, answer({ errors: [{ type: "FORBIDDEN", message: "x" }] }), /answered an error for the pull request's userContentEdits: FORBIDDEN/],
    [env, answer({ data: { node: null } }), /answered no userContentEdits for the pull request/],
    [env, answerPage({ hasNextPage: true, endCursor: null }, []), /answered a page of userContentEdits with no cursor/],
    [env, answerPage({ hasNextPage: false }, [{ editedAt: "now", deletedAt: null, diff: "x" }]), /the pull request's earlier bodys are not a list of texts and times/],
    // A revision that is there but could not be read: a body edit not deleted whose diff is neither
    // text nor null, or with a null diff and no time, a null node, and a rename with no earlier
    // title, or none of its fields, or no time.
    // A null diff with a time is refused, naming the time and the way out; deleted, it is skipped
    // (the first page's deleted edit above).
    [env, answerPage({ hasNextPage: false, endCursor: null }, [{ editedAt: "2026-12-07T08:00:30Z", deletedAt: null, diff: null }]), /would not serve the body edit of 2026-12-07T08:00:30Z: delete that revision/],
    [env, answerPage({ hasNextPage: false, endCursor: null }, [{ deletedAt: null, diff: null }]), edit],
    [env, answerPage({ hasNextPage: false, endCursor: null }, [{ editedAt: "not a time <script>", deletedAt: null, diff: null }]), edit],
    [env, answerPage({ hasNextPage: false, endCursor: null }, [{ editedAt: "2026-12-07T08:00:00Z" }]), edit],
    [env, answerPage({ hasNextPage: false, endCursor: null }, [{ editedAt: "2026-12-07T08:00:00Z", diff: 7 }]), edit],
    [env, answerPage({ hasNextPage: false, endCursor: null }, [null]), edit],
    [env, answerTimeline([{ createdAt: "2026-12-07T08:03:00Z", previousTitle: null }]), rename],
    [env, answerTimeline([{}]), rename],
    [env, answerTimeline([{ previousTitle: "old title" }]), rename],
  ];
  for (const [e, g, want] of refused) {
    const mine = { ...e };
    await assert.rejects(fetchRevisions(mine, g), (err) => {
      assert.match(err.message, want);
      assert.ok(!err.message.includes("fixture"), "the refusal holds the token");
      return true;
    });
    taken(mine);
  }
  assert.deepEqual(readRevisions({ title: [], body: [] }), { title: [], body: [] });
});

test("fetchRevisions reads this pull request's history with the job's own token", async (t) => {
  if (process.env.GITHUB_EVENT_NAME !== "pull_request") {
    t.diagnostic("not a pull_request run, so there is no pull request to read");
    return;
  }
  assert.ok(process.env.GITHUB_TOKEN, "a pull_request run is given GITHUB_TOKEN, so this test can read its own pull request");
  const got = await fetchRevisions(process.env);
  const body = (JSON.parse(readFileSync(process.env.GITHUB_EVENT_PATH, "utf8")).pull_request.body ?? "").replace(/\r\n/g, "\n");
  // An edited body's history holds the body as it is now; one never edited has no history.
  if (got.body.length > 0) assert.ok(got.body.some((e) => e.text.replace(/\r\n/g, "\n") === body), "no revision is the body as it is now");
  t.diagnostic(`${got.body.length} body revisions and ${got.title.length} earlier titles`);
});

test("run: the real gitleaks allows a Go checksum line in a go.sum, go.work.sum or tools .sum file, and nothing else", (t) => {
  const bin = process.env.GITLEAKS;
  if (!bin) {
    assert.ok(!process.env.CI, "CI is set and GITLEAKS is not, so this test cannot run");
    t.diagnostic("GITLEAKS is not set, so the real gitleaks was not run");
    return;
  }
  // Real checksum lines, from go.sum files: a module whose path holds auth puts auth, a colon and the
  // checksum on one line, which generic-api-key reads as a secret. Each is built from its fields, so
  // this file holds none as one line.
  const sum = (mod, v, gomod, h) => `${mod} ${v}${gomod} h1:${h}`;
  const modules = [
    sum("golang.org/x/oauth2", "v0.37.0", "", "JUlcxA8oAtauLfiH8FX2/FkAWHAdi0QtGCGc+hofE98="),
    sum("golang.org/x/oauth2", "v0.38.0", "", "uW7XQbcu1eoiQS7uMJvLOjPMl04bTbmY1VeRPxvbspI="),
    sum("cloud.google.com/go/auth", "v0.24.0", "", "UYMbF8otPZnLAkNJ5/LYQYOq0ARcJS1P4JqTeMKbCYU="),
  ];
  const gomods = [
    sum("golang.org/x/oauth2", "v0.37.0", "/go.mod", "IxwZNxUULJmpBFf9K/9NTMSIfZZuvuTy1gGxhigP/58="),
    sum("cloud.google.com/go/auth", "v0.24.0", "/go.mod", "IFG/AMA1VWfuTrdbieEsB2GcpJyJV/phGAvogkOoPR4="),
  ];
  // The module lines first and last, so the first line of gitleaks's input and its last are each one.
  const sums = [modules[0], gomods[0], modules[1], gomods[1], modules[2], ""].join("\n");
  // A fixed key of 40 mixed-case letters and digits, of entropy 4.7, holding none of gitleaks's stop
  // words, so the rows below never pass by chance.
  const key = createHash("sha512").update("public-text fixture 5").digest("base64").replace(/[^A-Za-z0-9]/g, "").slice(0, 40);
  const keyLine = j("api", "_key = ", JSON.stringify(key));
  // A checksum-shaped line whose module path holds an AWS access key id, which aws-access-token finds:
  // a fixed id of entropy 3.9, above the 3 that rule wants.
  const upper = "ABCDEFGHIJKLMNOPQRSTUVWXYZ234567";
  const id = j("AK", "IA", [...createHash("sha256").update("public-text fixture 6").digest().subarray(0, 16)].map((b) => upper[b % 32]).join(""));
  const hash = createHash("sha256").update("public-text fixture 4").digest("base64");
  const aws = sum(`example.com/${id}`, "v1.0.0", "", hash);
  // Checksum-shaped lines whose module field, or version field, is a key and its value.
  const keyed = j("api", "_key=", key);
  const inModule = sum(keyed, "v0", "", hash);
  const inVersion = sum("example.com/m", `v0.1.0:${keyed}`, "", hash);
  const files = {
    // 1. passes: real checksum lines in go.sum, go.work.sum, a folder's go.sum and tools/hatch.sum.
    "go.sum": sums,
    "go.work.sum": sums,
    "mod/go.sum": sums,
    "tools/hatch.sum": sums,
    // 2. fails: a key in a .go file.
    "key.go": `${keyLine}\n`,
    // 3. fails: a key after a checksum, on a line of its own, and before a checksum, in go.sum; a
    // checksum-shaped line that another rule finds; and a key in a checksum-shaped line's module field
    // and in its version field.
    "bad/go.sum": [`${modules[0]} ${keyLine}`, keyLine, `${keyLine} ${modules[0]}`, aws, inModule, inVersion, ""].join("\n"),
    // 4. fails: the checksum lines in a .go file, so the allowance follows the path, not the text.
    "sums.go": sums,
    // 5. fails: the checksum lines in a .sum file outside gosumPath.
    "docs/x.sum": sums,
  };
  const { code, out } = check(repo(files, "m"), {}, ["--gitleaks", bin]);
  assert.equal(code, 1, out);
  // The module lines are lines 1, 3 and 5 of sums; the /go.mod lines hold no word generic-api-key
  // wants beside their colon, so they are found nowhere.
  const want = [
    ["key.go", 1],
    ["bad/go.sum", 1],
    ["bad/go.sum", 2],
    ["bad/go.sum", 3],
    ["bad/go.sum", 4],
    ["bad/go.sum", 5],
    ["bad/go.sum", 6],
    ["sums.go", 1],
    ["sums.go", 3],
    ["sums.go", 5],
    ["docs/x.sum", 1],
    ["docs/x.sum", 3],
    ["docs/x.sum", 5],
  ];
  const got = new Set([...out.matchAll(/^::error file=([^,]+),line=(\d+),title=public-text secret::/gm)].map((m) => `${m[1]}:${m[2]}`));
  assert.deepEqual([...got].sort(), want.map(([f, line]) => `${f}:${line}`).sort(), out);
  for (const [f, line] of [["sums.go", 1], ["sums.go", 3], ["sums.go", 5], ["docs/x.sum", 1], ["docs/x.sum", 3], ["docs/x.sum", 5]]) {
    assert.ok(out.includes(`${f}, line ${line}: a secret (gitleaks rule generic-api-key)`), `${f}:${line}\n${out}`);
  }
  assert.ok(out.includes("bad/go.sum, line 4: a secret (gitleaks rule aws-access-token)"), out);
  assert.ok(!out.includes(key) && !out.includes(id), "the log holds the secret");
});

test("the workflow and its test fetch the same gitleaks", () => {
  const pin = (f) =>
    readFileSync(join(here, "..", ".github", "workflows", f), "utf8")
      .split("\n")
      .filter((l) => /GITLEAKS_(VERSION|SHA256):/.test(l))
      .map((l) => l.trim());
  const used = pin("public-text.yml");
  assert.equal(used.length, 2);
  assert.deepEqual(pin("standard-test.yml"), used);
});

test("run: the real gitleaks passes a pinned commit, and nothing beside it, and reads each file on its own", (t) => {
  const bin = process.env.GITLEAKS;
  if (!bin) {
    assert.ok(!process.env.CI, "CI is set and GITLEAKS is not, so this test cannot run");
    t.diagnostic("GITLEAKS is not set, so the real gitleaks was not run");
    return;
  }
  // 40 hex digits, and a token of the shape sourcegraph-access-token reads, built so this file holds
  // neither as one string.
  const hex = (seed) => createHash("sha512").update(seed).digest("hex").slice(0, 40);
  const sha = hex("public-text pin");
  const token = j("sg", "p_", hex("public-text token"));
  const word = "// github.com/sourcegraph/go-diff";
  const run = (files) => check(repo(files, "m"), {}, ["--gitleaks", bin]);
  const pins = [
    word,
    `uses: o/r@${sha}`,
    `      - uses: o/r/.github/workflows/w.yml@${sha} # main`,
    `  uses: o/r/actions/x@${sha}`,
    "",
  ].join("\n");
  const clean = run({ "w.yml": pins });
  assert.equal(clean.code, 0, clean.out);
  // The keyword of one file does not arm the rule on another's bare commit.
  const apart = run({ "go.mod": `${word}\n`, "a_test.go": `x := "${sha}"\n` });
  assert.equal(apart.code, 0, apart.out);
  for (const [name, line] of [
    ["a token beside the pin", `- uses: o/r@${sha} # ${token}`],
    ["a bare commit", `ref: ${sha}`],
    ["a ref that is no commit", `uses: o/r@${token}`],
    ["a commit one digit too long", `uses: o/r@${sha}0 ${sha}`],
    ["a pin that does not start its line", `x := "uses: o/r@${sha}"`],
  ]) {
    const r = run({ "w.yml": `${word}\n${line}\n` });
    assert.equal(r.code, 1, `${name}: ${r.out}`);
    assert.match(r.out, /w\.yml, line 2: a secret/, name);
  }
});

// A job skipped inside the workflow reports the required check, public-text / public-text, as
// skipped, which a ruleset takes as passed: a head nothing read could merge. A caller skips a push at
// its own job instead, which leaves that check missing (docs/public-text.md).
test("workflow: no job of public-text.yml is skipped by the event", () => {
  const wf = readFileSync(join(here, "..", ".github", "workflows", "public-text.yml"), "utf8");
  const jobs = wf.slice(wf.search(/^jobs:$/m));
  assert.ok(jobs.startsWith("jobs:"), "public-text.yml has no jobs: block");
  const ifs = jobs.split("\n").filter((l) => /^    if:/.test(l));
  for (const l of ifs) {
    assert.doesNotMatch(l, /github\.event|github\.head_ref|labels|draft/, `a job's if reads the event: ${l.trim()}`);
  }
});

// The names list is a secret, so this repository hands it to main's copy of the check and to nothing
// else: a job that ran the pull request's own copy with it would run what the pull request wrote.
// names-required is not set, as Dependabot's runs have no secret and the check is a required one.
// secretUses lists what a workflow's text does with secrets, by an allow-list. GitHub reads the context's
// name in any case, by an index or whole, and evaluates an expression inside a comment of a run block, so
// each expression that holds the word is listed, wherever it stands. A secrets key is listed unless it opens
// a mapping of names, so no spelling of inherit passes, and so is a line that could spell either word by a
// YAML escape.
const secretUses = (text) => {
  const uses = [...text.matchAll(/\$\{\{(?:'[^']*'|[^'])*?\}\}/g)].map((m) => m[0])
    .filter((e) => /(?<![\w.-])secrets(?![\w-])/i.test(e));
  const lines = text.split("\n").filter((l) => l.trim() && !/^\s*#/.test(l)).map((l) => l.replace(/\s+#.*$/, "").trimEnd());
  lines.forEach((l, i) => {
    const key = /(^|[{,?-])\s*(?:[&!]\S*\s+)*["']?secrets["']?\s*(:|$)/i.test(l);
    const named = /^\s*secrets:$/.test(l) && /^\s+[\w-]+:(\s|$)/.test(lines[i + 1] ?? "");
    const bare = /(^|[:{,-])\s*(?:[&!]\S*\s+)*["']?inherit["']?\s*([,}]|$)/i.test(l);
    if ((key && !named) || bare || /\\(x[0-9a-f]{2}|u[0-9a-f]{4})/i.test(l)) uses.push(l.trim());
  });
  return uses;
};

test("workflow: each use of a secret is one of those known, in any spelling", () => {
  const dir = join(here, "..", ".github", "workflows");
  const app = ["${{ secrets.modules-app-id != '' }}", "${{ secrets.modules-app-key != '' }}", "${{ secrets.modules-app-id }}", "${{ secrets.modules-app-key }}"];
  const known = {
    // Not the context: an output of its plan, and an input's name.
    "content.yml": ["secrets: ${{ steps.plan.outputs.secrets }}", "SECRETS: ${{ inputs.secrets-range }}"],
    "go-lib.yml": app,
    "go-release-proof.yml": app,
    "go-release.yml": app,
    "public-text-pr.yml": ["${{ secrets.PUBLIC_TEXT_NAMES }}"],
    "public-text.yml": ["${{ secrets.names }}"],
  };
  const read = (f) => readFileSync(join(dir, f), "utf8");
  for (const f of readdirSync(dir)) assert.deepEqual(secretUses(read(f)), known[f] ?? [], f);
  // Each spelling, put at the end of a workflow that uses none, is listed.
  const cancel = read("public-text-cancel.yml");
  for (const plant of [
    "    env:\n      A: ${{ secrets.PUBLIC_TEXT_NAMES }}",
    "    env:\n      A: ${{ secrets.public_text_names }}",
    "    env:\n      A: ${{ SECRETS.public_text_names }}",
    "    env:\n      A: ${{ secrets['PUBLIC_TEXT_NAMES'] }}",
    "    env:\n      A: ${{ secrets[format('{0}_NAMES', 'PUBLIC_TEXT')] }}",
    "    env:\n      A: ${{ toJSON(secrets) }}",
    "    env:\n      A: ${{ toJSON( Secrets ) }}",
    "    env:\n      A: ${{ format('}}{0}', secrets.PUBLIC_TEXT_NAMES) }}",
    "    env:\n      A: >-\n        ${{\n        secrets.PUBLIC_TEXT_NAMES }}",
    "      - run: |\n          # ${{ secrets.PUBLIC_TEXT_NAMES }}",
    "      - run: 'true # ${{ secrets.PUBLIC_TEXT_NAMES }}'",
    "    secrets: inherit",
    "    secrets:   inherit # all of them",
    "    secrets: \"inherit\"",
    "    secrets: 'inherit'",
    "    secrets:\n      inherit",
    "    secrets: >-\n      inherit",
    "    secrets: &all inherit",
    "    secrets: *all",
    "    \"secrets\": inherit",
    "    ? secrets\n    : inherit",
    "    \"\\x73ecrets\": \"\\u0069nherit\"",
    "  other: {uses: ./x.yml, secrets: inherit}",
  ]) assert.notDeepEqual(secretUses(`${cancel}\n${plant}\n`), [], plant);
});

test("workflow: one file here reports each required check", () => {
  // GitHub knows a check by its name on a commit, whatever file it came from: a second file's job of a
  // required name could stand for the one meant, and public-text-cancel.yml runs a pull request's own copy.
  const dir = join(here, "..", ".github", "workflows");
  const reporters = (files) => {
    const by = { verdict: [], canary: [], "public-text / public-text": [] };
    for (const [f, text] of Object.entries(files)) {
      const lines = text.split("\n").filter((l) => !/^\s*(#|$)/.test(l)).map((l) => l.replace(/\s+#.*$/, ""));
      const block = (key) => {
        const from = lines.indexOf(key);
        assert.notEqual(from, -1, `${f}: no ${key} on a line of its own`);
        const end = lines.findIndex((l, i) => i > from && /^\S/.test(l));
        return lines.slice(from + 1, end === -1 ? undefined : end);
      };
      // As own-ci reads them (docs/own-ci.md): a file on workflow_call alone reports under its caller's
      // job, a name is read in lower case and without the spaces around it, an empty one is the job's id,
      // and an expression is refused. This reads lines and not YAML, so a job's key, name or uses in any
      // spelling but the plain one is refused too.
      const events = block("on:").filter((l) => /^ {2}\S/.test(l)).map((l) => l.trim().replace(/:.*$/, ""));
      if (events.length === 1 && events[0] === "workflow_call") continue;
      const jobs = [];
      let above = "";
      for (const l of block("jobs:")) {
        const deeper = /^ {5}/.test(l);
        assert.ok(!deeper || !/^ {2}\S/.test(above), `${f}: a job's keys are not four spaces in: ${l}`);
        assert.ok(!deeper || !/^ {4}(name|uses):/.test(above), `${f}: a job's name or uses goes on to a second line: ${l}`);
        if (/^ {4}\S/.test(l)) assert.match(l, /^ {4}[\w-]+:( |$)/, `${f}: a job's key this test cannot read: ${l}`);
        assert.ok(!/^ {4}(name|uses):\s*$/.test(l), `${f}: a job's name or uses has nothing after it: ${l}`);
        above = l;
        const id = /^ {2}([\w-]+):$/.exec(l);
        if (id) jobs.push({ id: id[1], name: "", uses: "" });
        else assert.match(l, /^ {4}/, `${f}: a job this test cannot read: ${l}`);
        const key = /^ {4}(name|uses): (.*)$/.exec(l);
        if (key) {
          const value = key[2].trim().replace(/^(["'])(.*)\1$/, "$2");
          assert.ok(!/^[|>&*!"']|\\/.test(value), `${f}: a job's ${key[1]} is not one plain line: ${l}`);
          jobs.at(-1)[key[1]] = value;
        }
      }
      for (const { id, name, uses } of jobs) {
        assert.ok(!name.includes("${{"), `${f}: a job's name is an expression`);
        const own = (name.trim() || id).toLowerCase();
        const checks = [own, ...(/\/public-text\.yml(@|$)/.test(uses) ? [`${own} / public-text`] : [])];
        for (const c of checks) if (c in by && !by[c].includes(f)) by[c].push(f);
      }
    }
    return by;
  };
  const files = Object.fromEntries(readdirSync(dir).map((f) => [f, readFileSync(join(dir, f), "utf8")]));
  const want = { verdict: ["standard-test.yml"], canary: ["canary.yml"], "public-text / public-text": ["public-text-pr.yml"] };
  assert.deepEqual(reporters(files), want);
  // The job under its old name is found.
  const old = files["public-text-cancel.yml"].replace("\n  public-text-cancel:\n", "\n  public-text:\n");
  assert.notEqual(old, files["public-text-cancel.yml"]);
  assert.deepEqual(reporters({ ...files, "public-text-cancel.yml": old })["public-text / public-text"], ["public-text-cancel.yml", "public-text-pr.yml"]);
  // So is a name in another case or with spaces around it, and an empty one is the job's id.
  const second = (id, name) => ({ ...files, "second.yml": `on:\n  workflow_dispatch:\njobs:\n  ${id}:\n    name: ${name}\n    runs-on: ubuntu-latest\n` });
  for (const [id, name] of [["other", "Verdict"], ["other", '" verdict "'], ["other", '"verdict" '], ["verdict", "''"], ["verdict", '" "']]) {
    assert.deepEqual(reporters(second(id, name)).verdict, ["standard-test.yml", "second.yml"], `${id}, name: ${name}`);
  }
  assert.deepEqual(reporters(second("verdict", "other")), want);
  assert.throws(() => reporters(second("other", "${{ inputs.name }}")), /second\.yml: a job's name is an expression/);
  // A spelling this test cannot read is refused, never passed over.
  const job = (...lines) => ({ ...files, "second.yml": `on:\n  workflow_dispatch:\njobs:\n  other:\n${lines.join("\n")}\n    runs-on: ubuntu-latest\n` });
  for (const [lines, says] of [
    [['    "name": verdict'], /a job's key this test cannot read/],
    [["    name : verdict"], /a job's key this test cannot read/],
    [["    name:"], /has nothing after it/],
    [["    name:", "      verdict"], /has nothing after it/],
    [["    name: public-text /", "      public-text"], /goes on to a second line/],
    [['    name: "\\x76erdict"'], /a job's name is not one plain line/],
    [["    name: !!str verdict"], /a job's name is not one plain line/],
    [["      name: verdict"], /a job's keys are not four spaces in/],
  ]) assert.throws(() => reporters(job(...lines)), says, lines.join("|"));
});

test("workflow: the names list goes to main's copy of the check alone", () => {
  const dir = join(here, "..", ".github", "workflows");
  const code = (f) => readFileSync(join(dir, f), "utf8").split("\n").filter((l) => !/^\s*#/.test(l)).map((l) => l.replace(/\s+#.*$/, ""));
  const holders = [];
  for (const f of readdirSync(dir)) {
    const lines = code(f);
    if (lines.some((l) => /public_text_names/i.test(l))) holders.push(f);
  }
  assert.deepEqual(holders, ["public-text-pr.yml"]);
  const lines = code("public-text-pr.yml");
  assert.deepEqual(lines.slice(lines.indexOf("jobs:")).filter(Boolean), [
    "jobs:",
    "  public-text:",
    "    uses: birdtable/ci/.github/workflows/public-text.yml@main",
    "    secrets:",
    "      names: ${{ secrets.PUBLIC_TEXT_NAMES }}",
  ]);
});

// The recorded exceptions: a file of one repository at one content is not read line by line; any other
// repository, path or byte is.
const exceptionFile = (list) => {
  const f = join(mkdtempSync(join(tmpdir(), "public-text-exc-")), "exceptions.json");
  writeFileSync(f, JSON.stringify({ version: 1, exceptions: list }));
  return f;
};
const sha256 = (b) => createHash("sha256").update(b).digest("hex");

test("exceptions: a file of one repository at one sha256 is not read; a changed byte, another repo or another path is", () => {
  const home = j("/ho", "me/fixture/");
  const bytes = Buffer.from(`\0\n${home}\nmore\n`);
  const path = "plugins/p/plugin.wasm";
  const entry = { repo: "o/r", path, sha256: sha256(bytes), reason: "a string table" };
  const env = { GITHUB_REPOSITORY: "o/r" };
  // Without the exception the file is a hit.
  const r = repo({ [path]: bytes }, "m");
  const bare = check(r, env);
  assert.equal(bare.code, 1, bare.out);
  assert.match(bare.out, /plugin\.wasm, line 2: a home folder path/);
  // With it, for that repository, the file reads clean, and the log says which exception applied.
  const ok = check(r, env, ["--exceptions", exceptionFile([entry])]);
  assert.equal(ok.code, 0, ok.out);
  assert.match(ok.out, /::notice title=public-text exception::plugins\/p\/plugin\.wasm is read as an exception recorded for o\/r at sha256 [0-9a-f]{64}: a string table/);
  // A changed byte voids it: the same file with one more byte is red, though the entry is unchanged.
  const changed = repo({ [path]: Buffer.concat([bytes, Buffer.from("x")]) }, "m");
  const c = check(changed, env, ["--exceptions", exceptionFile([entry])]);
  assert.equal(c.code, 1, c.out);
  assert.match(c.out, /plugin\.wasm, line 2: a home folder path/);
  // Another repository, or another path, is not excepted.
  const other = check(r, { GITHUB_REPOSITORY: "o/other" }, ["--exceptions", exceptionFile([entry])]);
  assert.equal(other.code, 1, other.out);
  const moved = repo({ "plugins/p/other.wasm": bytes }, "m");
  const m = check(moved, env, ["--exceptions", exceptionFile([entry])]);
  assert.equal(m.code, 1, m.out);
  // No repository named at all (a run outside Actions) excepts nothing.
  assert.equal(check(r, {}, ["--exceptions", exceptionFile([entry])]).code, 1);
  // The path is still read, and another file of the same pull request is read as always.
  const both = repo({ [path]: bytes, "a.txt": `${home}\n` }, "m");
  const b = check(both, env, ["--exceptions", exceptionFile([entry])]);
  assert.equal(b.code, 1, b.out);
  assert.match(b.out, /a\.txt, line 1: a home folder path/);
  assert.doesNotMatch(b.out, /plugin\.wasm, line/);
  assert.ok(!b.out.includes(home), "the log holds the text");
});

test("exceptions: a commit that adds another content of the file is read, though the head's is excepted", () => {
  const home = j("/ho", "me/fixture/");
  const path = "plugins/p/plugin.wasm";
  const first = Buffer.from(`\0\n${home}\none\n`);
  const last = Buffer.from(`\0\n${home}\ntwo\n`);
  const r = repo({ [path]: first }, "first");
  const git = (...a) => execFileSync("git", ["-C", r.dir, "-c", "user.name=t", "-c", "user.email=t@example.com", "-c", "commit.gpgsign=false", ...a], { encoding: "utf8" });
  writeFileSync(join(r.dir, path), last);
  git("commit", "-q", "-a", "-m", "second");
  const second = { ...r, head: git("rev-parse", "HEAD").trim() };
  const entry = { repo: "o/r", path, sha256: sha256(last), reason: "a string table" };
  const out = check(second, { GITHUB_REPOSITORY: "o/r" }, ["--exceptions", exceptionFile([entry])]);
  assert.equal(out.code, 1, out.out);
  assert.match(out.out, new RegExp(`commit ${r.head}, ${path.replace(/\./g, "\\.")}, line 2: a home folder path`));
});

test("loadExceptions: refuses a file it cannot read whole", () => {
  const good = { repo: "o/r", path: "a/b.wasm", sha256: "a".repeat(64), reason: "why" };
  assert.equal(loadExceptions(JSON.stringify({ version: 1, exceptions: [good] })).length, 1);
  assert.equal(loadExceptions(JSON.stringify({ version: 1, exceptions: [] })).length, 0);
  for (const bad of [
    { ...good, repo: "o" },
    { ...good, path: "" },
    { ...good, path: "../a" },
    { ...good, path: "/a" },
    { ...good, path: "*.wasm" === "" ? "" : "a//b" },
    { ...good, sha256: "A".repeat(64) },
    { ...good, sha256: "a".repeat(63) },
    { ...good, reason: " " },
    { ...good, extra: 1, reason: undefined },
  ]) {
    assert.throws(() => loadExceptions(JSON.stringify({ version: 1, exceptions: [bad] })), /exceptions:/, JSON.stringify(bad));
  }
  assert.throws(() => loadExceptions(JSON.stringify({ version: 1, exceptions: [good, good] })), /twice/);
  assert.throws(() => loadExceptions(JSON.stringify({ version: 2, exceptions: [] })), /version 1/);
});

test("exceptions.json: the file this repository records is one loadExceptions reads", () => {
  const list = loadExceptions(readFileSync(join(here, "exceptions.json"), "utf8"));
  assert.ok(Array.isArray(list), "the file loads to a list, which may be empty");
  for (const e of list) assert.ok(!/[*?]/.test(e.path), `${e.path} is a glob: an exception names one path`);
});

// The private names list, plain: one regular expression a line, # comments and blanks ignored, matched
// without case. Every name here is a fake one built at run time, and the list is made from it: never the real
// list. The names list's result is one line, namesLine, and the log holds no line of the list.
const fakeName = j("zzfake", "namezz");
// listFile writes a list into a folder of its own, outside every repository, mode 600.
const listFile = (text) => {
  const dir = mkdtempSync(join(tmpdir(), "public-text-names-"));
  writeFileSync(join(dir, "list"), text, { mode: 0o600 });
  return join(dir, "list");
};
const namesList = () => listFile(`# a fake list\n\n${j("ZZFAKE", "[a-z]*ZZ")}\nzzother[0-9]+zz\n`);
const withNames = (r, env = {}, list = namesList()) => check(r, env, ["--names-list", list]);
// big is a binary of the given size, lines of 255 filler bytes (NULs among them) and a newline, with the fake
// name written at each offset.
const big = (size, offsets) => {
  const b = Buffer.alloc(size, Buffer.from([...Array(254).fill(65), 0, 10]));
  for (const o of offsets) b.write(fakeName, o);
  return b;
};
const MiB = 1 << 20;
// oneLine is the names list's result in out: namesLine, once, and nothing else that names the class.
const oneLine = (out) => {
  const lines = out.split("\n").filter((l) => /public-text names|private names list|names \d/.test(l));
  assert.deepEqual(lines, [namesLine], out);
};
// quietList is a list that matches nothing here, and besides is out without the names list's line.
const quietList = () => listFile("zzquiet[0-9]+zz\n");
const besides = (out) => out.split("\n").filter((l) => l !== namesLine).join("\n");
// noName is the whole log's check: it holds neither the fake name nor a line of the fake list.
const noName = (out) => assert.ok(!out.includes(fakeName) && !/zzother|ZZFAKE/i.test(out), "the log holds a name or a line of the list");

test("names: a binary of 6.8 MiB with an entry past its first MiB, at a boundary or near its end, is 1; with none it is 0", () => {
  const size = 6.8 * MiB | 0;
  const list = namesList();
  for (const at of [MiB - 5, MiB + 9, 3 * MiB + 3, 65536 - 6, size - 40]) {
    const { code, out } = withNames(repo({ "plugin.wasm": big(size, [at]) }, "m"), {}, list);
    assert.equal(code, 1, `offset ${at}: ${out}`);
    oneLine(out);
    noName(out);
    assert.match(out, /, with the names list/);
  }
  const clean = withNames(repo({ "plugin.wasm": big(size, []) }, "m"), {}, list);
  assert.equal(clean.code, 0, clean.out);
});

test("names: a commit that adds a large binary, whose patch is one line, is refused for an entry past 1 MiB", () => {
  const dir = mkdtempSync(join(tmpdir(), "public-text-test-"));
  const g = (...a) => execFileSync("git", ["-C", dir, "-c", "user.name=t", "-c", "user.email=t@example.com", "-c", "commit.gpgsign=false", ...a], { encoding: "utf8" });
  g("init", "-q");
  writeFileSync(join(dir, "a.txt"), "x\n");
  g("add", "a.txt");
  g("commit", "-q", "-m", "base");
  const base = g("rev-parse", "HEAD").trim();
  writeFileSync(join(dir, "p.wasm"), big(3 * MiB, [2 * MiB + 100]));
  g("add", "p.wasm");
  g("commit", "-q", "-m", "adds a binary");
  // what git prints for it without --text is one line, so a reader of that patch would read no byte of it
  assert.match(g("diff", "--no-color", base, "HEAD"), /Binary files .* differ/);
  const { code, out } = withNames({ dir, base, head: g("rev-parse", "HEAD").trim() });
  assert.equal(code, 1, out);
  oneLine(out);
  noName(out);
});

test("names: a file the pull request changes is read whole, an entry in a part it leaves alone too", () => {
  const dir = mkdtempSync(join(tmpdir(), "public-text-test-"));
  const g = (...a) => execFileSync("git", ["-C", dir, "-c", "user.name=t", "-c", "user.email=t@example.com", "-c", "commit.gpgsign=false", ...a], { encoding: "utf8" });
  g("init", "-q");
  writeFileSync(join(dir, "a.bin"), big(2 * MiB, [1.5 * MiB | 0]));
  g("add", "a.bin");
  g("commit", "-q", "-m", "base");
  const base = g("rev-parse", "HEAD").trim();
  writeFileSync(join(dir, "a.bin"), Buffer.concat([Buffer.from("changed\n"), big(2 * MiB, [1.5 * MiB | 0])]));
  g("commit", "-q", "-a", "-m", "m");
  const { code, out } = withNames({ dir, base, head: g("rev-parse", "HEAD").trim() });
  assert.equal(code, 1, out);
  oneLine(out);
  noName(out);
});

test("names: the list's result is one line, for a text file, a binary, a path, a title, a body, a message and an author", () => {
  assert.equal(namesLine, "::error title=public-text names::the private names list refuses this pull request; run `hatch leak` on your own machine to see where");
  const plain = { PR_TITLE: "t", PR_BODY: "b" };
  const at = "2026-01-02T03:04:05Z";
  const author = { GIT_AUTHOR_NAME: fakeName };
  const rows = [
    ["a text file", repo({ "a.txt": `x\n${fakeName}\n` }, "m"), plain],
    ["a binary", repo({ "a.wasm": big(4096, [700]) }, "m"), plain],
    ["a line after high bytes", repo({ "h.wasm": Buffer.concat([Buffer.alloc(1000, 0xff), Buffer.from(`\n${fakeName}\n`)]) }, "m"), plain],
    ["a path", repo({ [`dir/${fakeName}.txt`]: "x\n" }, "m"), plain],
    ["a path and its file", repo({ [`${fakeName}.txt`]: `${fakeName}\n` }, "m"), plain],
    ["the branch name", repo({ "a.txt": "x\n" }, "m"), { ...plain, PR_BRANCH: `b/${fakeName}` }],
    ["the title", repo({ "a.txt": "x\n" }, "m"), { ...plain, PR_TITLE: `t ${fakeName}` }],
    ["the body", repo({ "a.txt": "x\n" }, "m"), { ...plain, PR_BODY: `fine\n${fakeName}` }],
    ["an earlier title", repo({ "a.txt": "x\n" }, "m"), plain, { title: [{ at, text: fakeName }], body: [] }],
    ["an earlier body", repo({ "a.txt": "x\n" }, "m"), plain, { title: [], body: [{ at, text: `fine\n${fakeName}` }] }],
    ["a message", repo({ "a.txt": "x\n" }, `subject\n\nhas ${fakeName} in it`), plain],
    ["an author", repo({}, "m", author), plain],
  ];
  for (const [what, r, env, revisions] of rows) {
    const summary = (list) => {
      const file = join(mkdtempSync(join(tmpdir(), "public-text-summary-")), "summary");
      return { ...check(r, { ...env, GITHUB_STEP_SUMMARY: file }, ["--names-list", list], revisions), summary: readFileSync(file, "utf8") };
    };
    const hit = summary(namesList());
    const quiet = summary(quietList());
    assert.equal(hit.code, 1, `${what}: ${hit.out}`);
    assert.equal(quiet.code, 0, `${what}: ${quiet.out}`);
    oneLine(hit.out);
    noName(hit.out);
    assert.equal(besides(hit.out), quiet.out, what);
    assert.equal(hit.summary, quiet.summary, what);
  }
});

test("names: the list's result is one line, for two hits and for twenty", () => {
  const of = (n) => {
    const files = {};
    for (let i = 0; i < 20; i++) files[`f${i}.txt`] = i < n ? `${fakeName}\n` : "x\n";
    files["g.txt"] = `${fakeName}\n`.repeat(n);
    return withNames(repo(files, "m"));
  };
  const two = of(2);
  assert.equal(two.code, 1, two.out);
  oneLine(two.out);
  assert.deepEqual(of(20), two);
});

test("names: a list that cannot be read and no flag value are 2, never a pass", () => {
  const r = repo({ "a.txt": "x\n" }, "m");
  const gone = withNames(r, {}, join(tmpdir(), "no-such-names-list"));
  assert.equal(gone.code, 2, gone.out);
  noName(gone.out);
  assert.equal(check(r, {}, ["--names-list"]).code, 2);
});

test("names: a list that is no plain list is 2 with one line, and the log holds no line of it", () => {
  const r = repo({ [`${fakeName}.txt`]: `${fakeName}\n` }, "m");
  const hashed = "0".repeat(63) + "1 a hashed entry\n";
  for (const [text, want] of [
    [hashed, /is a hashed list, not a plain one/],
    ["ok[a-z]+\n(broken\n", /names list line 2 is not a regular expression/],
    ["ok[a-z]+\n.*\n", /line 2 matches the empty text/],
    ["ok[a-z]+\n^$\n", /line 2 matches the empty text/],
    ["ok[a-z]+\nbroken(?!$)\n", /names list line 2 has an anchor this check cannot read/],
    ["# only a comment\n\n", /holds no entry/],
  ]) {
    const { code, out } = withNames(r, {}, listFile(text));
    assert.equal(code, 2, out);
    assert.match(out, want);
    assert.equal(out.split("\n").filter((l) => l.startsWith("::error")).length, 1, out);
    assert.ok(!/ok\[a-z\]|broken|a hashed entry/.test(out), "a line of the list is printed");
    noName(out);
  }
});

// testdata/names-rows.json is hatch's table, the same file byte for byte (internal/leak/testdata/names-rows.json):
// an entry, and the texts it is found in and those it is not, or that its line is refused. Every name in it is made
// up. notHere is the entries that are no expression in JavaScript, which this check refuses whatever the row says.
const notHere = ["(?#[)^quill"];

test("names: each row of the shared table is found, not found or refused as it says", () => {
  const rows = JSON.parse(readFileSync(join(here, "testdata", "names-rows.json"), "utf8"));
  assert.ok(rows.length > 0, "the table holds no row");
  const empty = mkdtempSync(join(tmpdir(), "public-text-empty-")); // a clone that tracks no file
  execFileSync("git", ["init", "-q", empty]);
  const none = execFileSync("git", ["-C", empty, "hash-object", "-t", "tree", "--stdin"], { encoding: "utf8", input: "" }).trim();
  for (const { entry, found = [], not = [], refused = false } of rows) {
    const list = listFile(`# made up\n${entry}\n`);
    if (refused || notHere.includes(entry)) {
      assert.throws(() => parsePlain(list, {}), (e) => /^names list line 2 /.test(e.message) && !e.message.includes(entry), `${entry}: not refused by its number alone`);
      continue;
    }
    assert.ok(found.length > 0, `${entry}: the row holds no text it is found in`);
    const res = parsePlain(list, {});
    for (const [texts, want] of [[found, true], [not, false]]) {
      for (const text of texts) assert.equal(plainNames(res, empty, none, [text]).hit, want, `${entry} in ${JSON.stringify(text)}`);
    }
  }
});

// textRead is whether entry is found in a text, by the names read of a clone that tracks no file.
const textRead = () => {
  const empty = mkdtempSync(join(tmpdir(), "public-text-empty-"));
  execFileSync("git", ["init", "-q", empty]);
  const none = execFileSync("git", ["-C", empty, "hash-object", "-t", "tree", "--stdin"], { encoding: "utf8", input: "" }).trim();
  return (entry, text) => plainNames(parsePlain(listFile(`${entry}\n`), {}), empty, none, [text]).hit;
};

// testdata/names-codes.json is hatch's table, the same file byte for byte (internal/leak/testdata/names-codes.json):
// an entry, a line of text, and whether the entry is found in it. Every name in it is made up. All rows that are
// read another way are named at once.
test("names: each row of the shared table of codes is found or not found as it says", () => {
  const rows = JSON.parse(readFileSync(join(here, "testdata", "names-codes.json"), "utf8"));
  assert.ok(rows.some((r) => r.found) && rows.some((r) => !r.found), "the table holds no row of a kind");
  const read = textRead();
  const wrong = rows.filter(({ entry, text, found }) => read(entry, text) !== found);
  assert.deepEqual(wrong.map(({ entry, text, found }) => `${entry} in ${text}: want ${found ? "found" : "not found"}`), []);
});

test("names: an octal code has three digits at most, and a number in a code has one or more", () => {
  const read = textRead();
  const wrong = [
    ["qzxvkw", "\\0161zxvkw", false],
    ["qzx&#;vkw", "%71zx&#;vkw", true],
    ["qzx&#x;vkw", "%71zx&#x;vkw", true],
    ["qzx\\\\u\\{\\}vkw", "%71zx\\u{}vkw", true],
  ].filter(([entry, text, found]) => read(entry, text) !== found);
  assert.deepEqual(wrong.map(([entry, text, found]) => `${entry} in ${text}: want ${found ? "found" : "not found"}`), []);
});

test("names: a repeated mark is one mark at any depth, what is decoded stays, and a run of backslashes that starts no code stays whole", () => {
  const read = textRead();
  const wrong = [
    ["quuxmarrow", "quu%2525252578marrow", true],
    ["quuxmarrow", "quu&amp;amp;amp;amp;#X78;marrow", true],
    ["quill/zork", "quill&amp;amp;sol;zork", true],
    ["quuxmarrow", "quu\\\\\\\\\\x78marrow", true],
    ["quuxmarrow", "quu\\\\U00000078marrow", true],
    ["quuxmarrow", "quu\\\\u{78}marrow", true],
    ["quu😀zork", "quu\\\\\\ud83d\\ude00zork", true],
    ["quu😀zork", "quu\\ud83d\\\\\\\\ude00zork", true],
    ["quillé", "quill%25C3\\\\xA9", true],
    ["zork%zz", "zork%2525zz", true],
    ["zork\\\\u0078marrow", "zork%255Cu0078marrow", true],
    ["zorkx\\\\\\\\\\\\marrow", "zork%2578\\\\\\marrow", true],
    ["zorkx\\\\marrow", "zork%2578\\\\\\marrow", false],
  ].filter(([entry, text, found]) => read(entry, text) !== found);
  assert.deepEqual(wrong.map(([entry, text, found]) => `${entry} in ${text}: want ${found ? "found" : "not found"}`), []);
});

test("names: a line is found by any of its readings, the one between the others too", () => {
  const read = textRead();
  const line = "quu%2578marrow and quu%2578marrow";
  assert.equal(read("quu%2578marrow", line), true, "as it stands");
  assert.equal(read("quu%78marrow", line), true, "decoded");
  assert.equal(read("quuxmarrow", line), true, "with the repeated mark read as one");
  assert.equal(read("quu78marrow", line), false, "none of them");
});

// codedName is the fake name with one letter written as a code, and repeatedName with that code's mark repeated.
const codedName = fakeName.replace("f", "%66");
const repeatedName = fakeName.replace("f", "%2566");

for (const [kind, name] of [["a name in codes", codedName], ["a name in codes with a repeated mark", repeatedName]]) {
  test(`names: ${kind} is found in a text file, a path, a link's target and each text, and gives the one line`, () => {
    const plain = { PR_TITLE: "t", PR_BODY: "b" };
    const at = "2026-01-02T03:04:05Z";
    const link = repo({ "a.txt": "x\n" }, "m");
    const g = (...a) => execFileSync("git", ["-C", link.dir, "-c", "user.name=t", "-c", "user.email=t@example.com", "-c", "commit.gpgsign=false", ...a], { encoding: "utf8" }).trim();
    symlinkSync(name, join(link.dir, "l"));
    g("add", "l");
    g("commit", "-q", "-m", "m");
    const rows = [
      ["a text file", repo({ "a.txt": `x\nsee ${name} here\n` }, "m"), plain],
      ["a path", repo({ [`dir/${name}.txt`]: "x\n" }, "m"), plain],
      ["a link's target", { ...link, head: g("rev-parse", "HEAD") }, plain],
      ["the branch name", repo({ "a.txt": "x\n" }, "m"), { ...plain, PR_BRANCH: `b/${name}` }],
      ["the title", repo({ "a.txt": "x\n" }, "m"), { ...plain, PR_TITLE: `t ${name}` }],
      ["the body", repo({ "a.txt": "x\n" }, "m"), { ...plain, PR_BODY: `fine\n${name}` }],
      ["an earlier body", repo({ "a.txt": "x\n" }, "m"), plain, { title: [], body: [{ at, text: `fine\n${name}` }] }],
      ["a commit message", repo({ "a.txt": "x\n" }, `subject\n\nhas ${name} in it`), plain],
      ["an author", repo({}, "m", { GIT_AUTHOR_NAME: name }), plain],
    ];
    for (const [what, r, env, revisions] of rows) {
      const hit = check(r, env, ["--names-list", namesList()], revisions);
      const quiet = check(r, env, ["--names-list", quietList()], revisions);
      assert.equal(hit.code, 1, `${what}: ${hit.out}`);
      assert.equal(quiet.code, 0, `${what}: ${quiet.out}`);
      oneLine(hit.out);
      assert.equal(besides(hit.out), quiet.out, what);
    }
  });
}

test("names: a binary file is read as it stands", () => {
  const holding = (name) => withNames(repo({ "a.bin": `\0say ${name} here\n` }, "m"));
  const coded = holding(codedName);
  assert.equal(coded.code, 0, coded.out);
  const repeated = holding(repeatedName);
  assert.equal(repeated.code, 0, repeated.out);
  assert.equal(holding(fakeName).code, 1);
});

test("names: a slash with a backslash before it, or written as a code, is a slash in a file and in a commit message", () => {
  const list = listFile("quill/zork\n");
  for (const [what, r] of [
    ["a file", repo({ "a.txt": "say quill\\/zork here\n" }, "m")],
    ["a commit message", repo({ "a.txt": "x\n" }, "add quill&sol;zork")],
  ]) {
    const { code, out } = withNames(r, {}, list);
    assert.equal(code, 1, `${what}: ${out}`);
    oneLine(out);
  }
});

test("names: the classes of patterns.json read a line as it stands", () => {
  const home = j("/Use", "rs/fixture/x");
  const text = (line) => withNames(repo({ "a.txt": `${line}\n` }, "m"), {}, quietList());
  assert.equal(text(home).code, 1);
  for (const code of ["%73/", "%2573/"]) {
    const coded = text(home.replace("s/", code));
    assert.equal(coded.code, 0, coded.out);
  }
});

test("names: the time to decode a line grows with its length, and no faster", () => {
  const read = textRead();
  const n = 100_000;
  for (const [what, long] of [
    ["backslashes with no slash after them", "\\".repeat(n)],
    ["digits in one code", `&#${"0".repeat(n)}65;`],
    ["digits in one code past the last character", `\\u{${"1".repeat(n)}}`],
    ["digits with no end", `&#${"1".repeat(n)}`],
    ["two backslashes and a slash", "\\\\/".repeat(n)],
    ["%25", "%25".repeat(n)],
    ["&amp;", "&amp;".repeat(n)],
    ["one % with 25 to the end", `%${"25".repeat(n)}`],
    ["one & with amp; to the end", `&${"amp;".repeat(n)}`],
  ]) {
    const t0 = performance.now();
    assert.equal(read("quill", `${long} qui%6Cl`), true, what);
    const ms = Math.round(performance.now() - t0);
    assert.ok(ms < 1000, `${what}: ${ms} ms`);
  }
});

// Every kind of line that is refused: the words that say why, outside Actions, and made-up entries of that kind.
const refusedKinds = [
  ["a letter's escape", "has an escape this check does not read", ["\\p{L}quill", "(?<n>zork)-\\k<n>", "\\Qquill", "\\Aquill", "quill\\cA", "[\\q]uill", "\\équill", "\\x7quill", "\\u{71}uill"]],
  ["an escaped half of a surrogate pair", "has an escape this check does not read", ["\\uD83D\\uDE00quill", "\\ud83dquill", "[\\uDFFF]quill"]],
  ["a flag", "sets a flag, which this check does not read", ["(?i)quill", "(?-i)quill", "(?i:quill)", "a(?s:.)quill", "quill(?i)"]],
  ["a [ in a set", "has a [ in a set that is not written \\[", ["[[:space:]]quill", "[a-z-[aeiou]]quill", "[[]quill"]],
  ["a ] first in a set", "has a ] first in a set that is not written \\]", ["[]x]quill", "[^]x]quill", "[]quill", "[^]quill"]],
  ["\\w and a character outside ASCII in a set", "has a set with \\w or \\W beside", ["[\\wé]quill", "[^\\w\\u00e9]quill", "[\\w\\xe9]quill", "[\\w!-é]quill"]],
  ["\\W and a letter in a set", "has a set with \\w or \\W beside", ["[\\Wq]uill", "[^\\Wq]uill", "[\\W\\x71]uill", "[\\W!-~]quill", "[\\Wé]quill"]],
  ["\\w and \\W in a set", "has a set with \\w or \\W beside", ["[\\w\\W]quill", "[\\W\\w]quill"]],
  ["an escaped - at an end of a range", "or with \\- at an end of a range", ["[\\--z]quill", "[+-\\-]quill"]],
  ["an anchor in a negative lookaround", "has an anchor this check cannot read", ["quill(?!$)"]],
  ["an anchor and a back reference", "has an anchor this check cannot read", ["(^quill)\\1"]],
  ["no expression", "is not a regular expression", ["(quill"]],
  ["the empty text", "matches the empty text", ["q*"]],
];
for (const [kind, why, entries] of refusedKinds) {
  test(`names: a refused line is named by its number and its kind outside Actions, and by neither in Actions: ${kind}`, () => {
    const dir = mkdtempSync(join(tmpdir(), "public-text-empty-"));
    for (const entry of entries) {
      const list = listFile(`${"# made up\n".repeat(6)}${entry}\n`);
      const summary = join(mkdtempSync(join(tmpdir(), "public-text-summary-")), "summary");
      const outside = check({ dir, base: "", head: "" }, {}, ["--names-list", list]);
      assert.equal(outside.code, 2, `${entry}: ${outside.out}`);
      assert.ok(outside.out.startsWith("::error title=public-text::names list line 7 ") && outside.out.includes(why), `${entry}: ${outside.out}`);
      assert.ok(!outside.out.includes(entry) && !outside.out.includes("\n"), `${entry}: ${outside.out}`);
      const inActions = check({ dir, base: "", head: "" }, { GITHUB_ACTIONS: "true", GITHUB_STEP_SUMMARY: summary }, ["--names-list", list], { title: [], body: [] });
      assert.deepEqual(inActions, { code: 2, out: `::error title=public-text::${namesRefused}` }, entry);
      assert.ok(!existsSync(summary), `${entry}: the summary is written`);
    }
  });
}

test("names: what is said in Actions of a refused line holds no digit and no kind", () => {
  assert.ok(!/\d/.test(namesRefused), namesRefused);
  assert.ok(!/escape|flag|\bset\b|anchor|expression|empty|\[|\]|\\/.test(namesRefused), namesRefused);
});

test("names: an escape, a set and a group that the engines read alike are read", () => {
  const empty = mkdtempSync(join(tmpdir(), "public-text-empty-"));
  execFileSync("git", ["init", "-q", empty]);
  const none = execFileSync("git", ["-C", empty, "hash-object", "-t", "tree", "--stdin"], { encoding: "utf8", input: "" }).trim();
  for (const [entry, text] of [
    ["\\x71uill", "quill"],
    ["\\u0071uill", "quill"],
    ["\\ud7ffquill", "\ud7ffquill"],
    ["\\Bquill\\D\\S\\W", "aquill-- "],
    ["quill\\t\\v\\f", "quill\t\v\f"],
    ["(zork)-\\1", "zork-zork"],
    ["(?<n>zork)", "zork"],
    ["[(?i)]quill", "?quill"],
    ["[\\w\\s.-]quill", ".quill"],
    ["[\\W0-9_]quill", "7quill"],
    ["[\\W×]quill", "×quill"],
    ["[a-z\\-]quill", "-quill"],
    ["[é]quill", "équill"],
  ]) {
    assert.equal(plainNames(parsePlain(listFile(`${entry}\n`), {}), empty, none, [text]).hit, true, entry);
  }
});

test("names: an entry with anchors that hits gives the one line and no other difference", () => {
  const list = listFile(`^${fakeName}$\n`);
  const plain = { PR_TITLE: "t", PR_BODY: "b" };
  const rows = [
    ["a file", repo({ "a.txt": `one\nsee "${fakeName}", here\n` }, "m"), plain],
    ["a path", repo({ [`dir/a ${fakeName}.txt`]: "x\n" }, "m"), plain],
    ["the branch name", repo({ "a.txt": "x\n" }, "m"), { ...plain, PR_BRANCH: `fix/${fakeName}` }],
    ["the title", repo({ "a.txt": "x\n" }, "m"), { ...plain, PR_TITLE: `t: ${fakeName}` }],
    ["the body", repo({ "a.txt": "x\n" }, "m"), { ...plain, PR_BODY: `fine\n(${fakeName})` }],
    ["a message", repo({ "a.txt": "x\n" }, `subject\n\nhas ${fakeName} in it`), plain],
  ];
  for (const [what, r, env] of rows) {
    const hit = withNames(r, env, list);
    const quiet = withNames(r, env, quietList());
    assert.equal(hit.code, 1, `${what}: ${hit.out}`);
    assert.equal(quiet.code, 0, `${what}: ${quiet.out}`);
    oneLine(hit.out);
    assert.equal(besides(hit.out), quiet.out, what);
  }
  const beside = withNames(repo({ "a.txt": `x${fakeName} ${fakeName}s\n` }, "m"), {}, list);
  assert.equal(beside.code, 0, beside.out);
});

test("names: the list's result is one line, beside another class's hit and the exception notice", () => {
  // a file whose path is a fake name and whose content is a home path
  const home = j("/Use", "rs/fixture/x");
  const path = `dir/${fakeName}.txt`;
  const r = repo({ [path]: `see ${home}\n` }, "m");
  const hit = withNames(r);
  assert.equal(hit.code, 1, hit.out);
  oneLine(hit.out);
  assert.ok(hit.out.includes(`::error file=${path},line=1,title=public-text home::${path}, line 1: `), hit.out);
  assert.match(hit.out, /^public-text: 1 hits \(home 1\) over /m);
  const quiet = withNames(r, {}, quietList());
  assert.equal(quiet.code, 1, quiet.out);
  assert.equal(besides(hit.out), quiet.out);
  // with no list at all, the class's own line is that line too
  const own = (out) => out.split("\n").filter((l) => /public-text home::/.test(l));
  assert.deepEqual(own(hit.out), own(check(r, {}).out));

  const ex = join(mkdtempSync(join(tmpdir(), "public-text-ex-")), "exceptions.json");
  const sha = createHash("sha256").update(`see ${home}\n`).digest("hex");
  writeFileSync(ex, JSON.stringify({ version: 1, exceptions: [{ repo: "o/r", path, sha256: sha, reason: "a fixture" }] }));
  const withEx = (list) => check(r, { GITHUB_REPOSITORY: "o/r" }, ["--names-list", list, "--exceptions", ex]);
  const noted = withEx(namesList());
  // only the names list is left: the home hit is excepted
  assert.equal(noted.code, 1, noted.out);
  oneLine(noted.out);
  assert.ok(noted.out.includes(`::notice title=public-text exception::${path} is read as an exception`), noted.out);
  const notedQuiet = withEx(quietList());
  assert.equal(notedQuiet.code, 0, notedQuiet.out);
  assert.equal(besides(noted.out), notedQuiet.out);
});

// A short made-up name, under 5 characters, and what the check says of one binary file for an entry of the list.
// content is bytes as latin1 text, so a character past ASCII is written as its UTF-8 bytes.
const short = "qzx";
const bytes = (content) => Buffer.from(content, "latin1");
const shortIn = (content, entry = short, files = {}) => withNames(repo({ ...files, "art/logo.bin": bytes(content) }, "m"), {}, listFile(`${entry}\n`));
const chance = `\0\x01${short}\xff\x02${short}\x03`;

for (const [row, content, entry] of [
  ["the author of a PNG text chunk", `\x89PNG\x1a\0\0\0\x01tEXtAuthor\0${short}\x9c\x01`],
  ["a source path in a wasm file", j("\0asm\x01\0\0\0\xff/Us", "ers/", short, "/src/main.go\0\xff")],
  ["a long name between two bytes", "\0\x01qzxvkw\xff\x02", "qzxvkw"],
  ["a run over line ends, in a text with a NUL", `a first line\0\nan ordinary line\n${short}\nand one more\n`],
]) {
  test(`names: a binary's name is found: ${row}`, () => {
    const { code, out } = shortIn(content, entry);
    assert.equal(code, 1, out);
    oneLine(out);
  });
}

// Where the rule turns: the length of a name and of a run, the NUL that joins a run, the places after bytes that
// are more than one to a character or no character at all, and an entry with a boundary.
const before = `\0\xff\xfe${"\xc3\xa9".repeat(20)}\x01`;
const bare = `\x01\xff \xc3\xa9\x01${short}\x02`;
const written = `written by ${short} here`;
for (const [row, want, content, entry] of [
  ["4 characters", 0, "\0\x01qzxv\xff\x02", "qzxv"],
  ["5 characters", 1, "\0\x01qzxvk\xff\x02", "qzxvk"],
  ["4 characters, one of them two UTF-16 units", 0, "\0\x01qz\xf0\x9f\x98\x80x\xff\x02", "qz\u{1f600}x"],
  ["a run of 11", 0, `\0\x01written ${short}\x01`],
  ["a run of 12", 1, `\0\x01written: ${short}\x01`],
  ["a run of 11, after the name", 0, `\0\x01${short} written\x01`],
  ["a run of 12, after the name", 1, `\0\x01${short} :written\x01`],
  ["one NUL, both sides needed", 1, `\0\x01name:\0${short} src\x01`],
  ["two NULs", 0, `\0\x01name:\0\0${short} src\x01`],
  ["one byte that is no text and no NUL", 0, `\0\x01name:\x01${short} src\x01`],
  ["one that does not count after one that does, on one line", 1, before + written + bare],
  ["one that counts after one that does not, on one line", 1, `${before}${short}\x02\xff \xc3\xa9\x01${written}\x01`],
  ["a boundary, between two bytes", 0, `\0\x01${short}\xff\x02`, `\\b${short}\\b`],
  ["a boundary, in text", 1, `\0\x01${written}\x01`, `\\b${short}\\b`],
  ["a ^ and a $, between two bytes", 0, `\0\x01${short}\xff\x02`, `^${short}$`],
  ["a ^ and a $, in text", 1, `\0\x01${written}\x01`, `^${short}$`],
  ["a NUL in byte 8000", 0, `\x01${short}\x02${"\x01".repeat(7994)}\0`],
  ["a first NUL in byte 8001, so a text file", 1, `\x01${short}\x02${"\x01".repeat(7995)}\0`],
]) {
  test(`names: a short name of a binary counts by its run: ${row}`, () => {
    const { code, out } = shortIn(content, entry);
    assert.equal(code, want, out);
  });
}

// tarred is a tar of one empty file, "a", in format, with the user and group names given. A pax one has an extended
// header before the file's own.
function tarred(format, user, group) {
  const header = (type, name, size, uname, gname) => {
    const b = Buffer.alloc(512);
    b.write(name, 0);
    const octal = (n, at, width) => b.write(n.toString(8).padStart(width - 1, "0"), at);
    octal(0o600, 100, 8);
    octal(0, 108, 8);
    octal(0, 116, 8);
    octal(size, 124, 12);
    octal(0, 136, 12);
    b.write(type, 156);
    b.write(format === "gnu" ? "ustar  \0" : "ustar\x0000", 257);
    b.write(uname, 265);
    b.write(gname, 297);
    // the sum of the header's bytes, its own field read as spaces
    b.fill(" ", 148, 156);
    b.write(`${b.reduce((sum, x) => sum + x, 0).toString(8).padStart(6, "0")}\0 `, 148);
    return b;
  };
  const record = Buffer.alloc(512);
  const size = record.write("15 mtime=1.500\n");
  const extended = format === "pax" ? [header("x", "PaxHeaders.0/a", size, "", ""), record] : [];
  return Buffer.concat([...extended, header("0", "a", 0, user, group), Buffer.alloc(1024)]).toString("latin1");
}

// The rows of hatch's test of the same rule (internal/leak/shortfield_test.go): a field, and a marker in a run.
for (const [row, want, content] of [
  ["the user of a ustar tar", 1, tarred("ustar", short, "")],
  ["the group of a ustar tar", 1, tarred("ustar", "", short)],
  ["the user of a GNU tar", 1, tarred("gnu", short, "")],
  ["the group of a GNU tar", 1, tarred("gnu", "", short)],
  ["the user of a pax tar", 1, tarred("pax", short, "")],
  ["the group of a pax tar", 1, tarred("pax", "", short)],
  ["a PNG text chunk with a keyword of 2", 1, `\0\x01tEXtBy\0${short}\x01`],
  ["a field", 1, `\x01\0\0${short}\0\0\x01`],
  ["a field at the file's start", 1, `${short}\0\0\x01`],
  ["a field at the file's end", 1, `\x01\0\0${short}`],
  ["a field after one NUL, the file's first byte", 1, `\0${short}\0\0\x01`],
  ["a field before one NUL, the file's last byte", 1, `\x01\0\0${short}\0`],
  ["between two bytes", 0, `\0\x01${short}\xff\x02`],
  ["one NUL before", 0, `\x01\0${short}\0\0\x01`],
  ["one NUL after", 0, `\x01\0\0${short}\0\x01`],
  ["a marker after the name", 0, `\0\x01${short}\0tEXt\x01`],
  ["a marker two NULs before the name", 0, `\0\x01ustar\0\0${short}\x01`],
]) {
  test(`names: a short name of a binary counts by its field or its marker: ${row}`, () => {
    const { code, out } = shortIn(content);
    assert.equal(code, want, out);
  });
}

test("names: a match that does not count in a binary changes nothing in the output", () => {
  const none = shortIn("\0\x01abc\xff\x02abc\x03");
  const some = shortIn(chance);
  assert.equal(none.code, 0, none.out);
  assert.deepEqual(some, none);
  // beside one that counts, the output is the one line
  const both = shortIn(`${chance}${written}\x04`);
  assert.equal(both.code, 1, both.out);
  oneLine(both.out);
  assert.equal(besides(both.out), none.out);
});

test("names: a short name counts wherever it stands in all that is no binary file's content", () => {
  const list = listFile(`${short}\n`);
  const plain = { PR_TITLE: "t", PR_BODY: "b" };
  const r = repo({ "a.txt": "x\n" }, "m");
  const at = "2026-01-02T03:04:05Z";
  // a link whose target is the name, in a commit of its own
  const link = repo({ "a.txt": "x\n" }, "m");
  symlinkSync(short, join(link.dir, "l"));
  const g = (...a) => execFileSync("git", ["-C", link.dir, "-c", "user.name=t", "-c", "user.email=t@example.com", "-c", "commit.gpgsign=false", ...a], { encoding: "utf8" });
  g("add", "l");
  g("commit", "-q", "-m", "m");
  link.head = g("rev-parse", "HEAD").trim();
  for (const [what, from, env, revisions] of [
    ["a text file", repo({ "a.txt": `\x01${short}\x02` }, "m"), plain],
    ["a text file that .gitattributes calls binary", repo({ ".gitattributes": "*.txt binary\n", "a.txt": `\x01${short}\x02` }, "m"), plain],
    ["a binary's path", repo({ [`${short}.bin`]: bytes("\0\x01") }, "m"), plain],
    ["a link's target", link, plain],
    ["the branch name", r, { ...plain, PR_BRANCH: short }],
    ["the title", r, { ...plain, PR_TITLE: short }],
    ["the body", r, { ...plain, PR_BODY: short }],
    ["an earlier title", r, plain, { title: [{ at, text: short }], body: [] }],
    ["an earlier body", r, plain, { title: [], body: [{ at, text: short }] }],
    ["a message", repo({ "a.txt": "x\n" }, short), plain],
    ["an author", repo({}, "m", { GIT_AUTHOR_NAME: short }), plain],
  ]) {
    const { code, out } = check(from, env, ["--names-list", list], revisions);
    assert.equal(code, 1, `${what}: ${out}`);
    oneLine(out);
  }
  // and .gitattributes that calls a binary file text does not make it one
  const attrs = shortIn(chance, short, { ".gitattributes": "*.bin diff\n" });
  assert.equal(attrs.code, 0, attrs.out);
});

test("names: another class reads a binary file as it did, beside a short match that does not count", () => {
  const home = j("/Use", "rs/fixture/x");
  const { code, out } = shortIn(`${chance}\n${home}\n`);
  assert.equal(code, 1, out);
  assert.match(out, /::error file=art\/logo\.bin,line=2,title=public-text home::/);
  assert.ok(!out.includes(namesLine), out);
});

test("names: a tracked file that cannot be read is 2 with a fixed line", () => {
  // The file is the base's too, so the names read alone reads its object: one that is gone, one whose bytes end
  // before its size, and one of another type.
  for (const [what, spoiled] of [["gone", null], ["cut short", "blob 40\0x\n"], ["no file", "tree 0\0"]]) {
    const r = repo({ [`${fakeName}.txt`]: "x\n", "b.txt": "y\n" }, "m");
    const g = (...a) => execFileSync("git", ["-C", r.dir, "-c", "user.name=t", "-c", "user.email=t@example.com", "-c", "commit.gpgsign=false", ...a], { encoding: "utf8" }).trim();
    const id = g("rev-parse", `HEAD:${fakeName}.txt`);
    g("commit", "-q", "--allow-empty", "-m", "m");
    const later = { dir: r.dir, base: r.head, head: g("rev-parse", "HEAD") };
    assert.match(withNames(later, {}, quietList()).out, /^names read: 3 files/m);
    const object = join(r.dir, ".git", "objects", id.slice(0, 2), id.slice(2));
    rmSync(object);
    if (spoiled !== null) writeFileSync(object, deflateSync(spoiled));
    const { code, out } = withNames(later, {}, quietList());
    assert.equal(code, 2, `${what}: ${out}`);
    assert.match(out, /a tracked file of the head could not be read, so nothing was checked/, what);
    noName(out);
  }
});

// cloned is r as the workflow has it: a clone with nothing checked out.
const cloned = (r) => {
  const dir = join(mkdtempSync(join(tmpdir(), "public-text-clone-")), "pr");
  execFileSync("git", ["clone", "-q", "--no-checkout", r.dir, dir]);
  return { ...r, dir };
};

test("names: a file is read as git holds it, whatever the pull request's .gitattributes says of it", () => {
  // The attributes come after the file, so git takes the file in as it is written here.
  const said = (text, attributes) => cloned(repo({ "a.txt": text, ...(attributes ? { ".gitattributes": `*.txt ${attributes}\n` } : {}) }, "m"));
  for (const [what, text, attributes, entry, want] of [
    ["working-tree-encoding", `one\n${fakeName}\n`, "text working-tree-encoding=UTF-16LE", fakeName, 1],
    ["ident, a name beside it", `$${"Id$"} ${fakeName}\n`, "ident", fakeName, 1],
    ["ident, what it would write", `$${"Id$"}\n`, "ident", "Id: [0-9a-f]{40}", 0],
    ["eol, a name at a line's end", `${fakeName}\ntwo\n`, "text eol=crlf", `${fakeName}$`, 1],
    ["eol, what it would write", "one\ntwo\n", "text eol=crlf", "one\\r", 0],
  ]) {
    for (const a of [attributes, ""]) {
      const { code, out } = runShOn(said(text, a), `${entry}\n`);
      assert.equal(code, want, `${what}, ${a ? "with" : "without"} the attribute: ${out}`);
      assert.equal(out.split("\n").includes(namesLine), want === 1, out);
    }
  }
});

test("names: a link is read as its target and not followed, and a submodule is a path and no file", () => {
  const other = "1".repeat(40);
  for (const [what, add, want] of [
    ["a target that is a name", (dir, g) => { symlinkSync(fakeName, join(dir, "l")); g("add", "l"); }, [1, 3]],
    ["a file outside that holds a name", (dir, g) => { symlinkSync("../aside", join(dir, "l")); g("add", "l"); }, [0, 3]],
    ["a submodule", (dir, g) => g("update-index", "--add", "--cacheinfo", `160000,${other},sub`), [0, 2]],
    ["a submodule whose path is a name", (dir, g) => g("update-index", "--add", "--cacheinfo", `160000,${other},${fakeName}`), [1, 2]],
  ]) {
    const r = repo({ "a.txt": "x\n" }, "m");
    const g = (...a) => execFileSync("git", ["-C", r.dir, "-c", "user.name=t", "-c", "user.email=t@example.com", "-c", "commit.gpgsign=false", ...a], { encoding: "utf8" }).trim();
    add(r.dir, g);
    g("commit", "-q", "-m", "m");
    const c = cloned({ ...r, head: g("rev-parse", "HEAD") });
    writeFileSync(join(c.dir, "..", "aside"), `${fakeName}\n`);
    const { code, out } = withNames(c);
    assert.equal(code, want[0], `${what}: ${out}`);
    assert.match(out, new RegExp(`^names read: ${want[1]} files, list present$`, "m"), what);
  }
});

test("names: files one after another are each read to their end, an empty one and two of one object among them", () => {
  const files = { "a.bin": big(2 * MiB, []), "b.txt": "", "c.bin": big(MiB, []), "d.bin": big(MiB, []), "e.txt": "x" };
  const clean = withNames(repo(files, "m"));
  assert.equal(clean.code, 0, clean.out);
  assert.match(clean.out, /^names read: 6 files, list present$/m);
  for (const [f, size] of [["a.bin", 2 * MiB], ["d.bin", MiB]]) {
    const { code, out } = withNames(repo({ ...files, [f]: big(size, [size - 40]) }, "m"));
    assert.equal(code, 1, `${f}: ${out}`);
    oneLine(out);
  }
});

test("names: a list that cannot be matched is a fixed line", () => {
  const r = repo({ "a.txt": "x\n" }, "m");
  const res = [{ test: () => { throw new Error("an entry"); } }];
  assert.throws(() => plainNames(res, r.dir, r.head, []), { message: "the names list could not be matched, so nothing was checked" });
});

// The workflow's one step: public-text/run.sh, run on a folder of its own with a fake list as base64.
const runSh = (names, extra = {}) => {
  const tmp = mkdtempSync(join(tmpdir(), "public-text-runsh-"));
  const r = spawnSync("bash", [join(here, "run.sh")], {
    cwd: tmp,
    encoding: "utf8",
    env: { PATH: process.env.PATH, RUNNER_TEMP: tmp, NAMES: names, NAMES_REQUIRED: "false", HEAD_SHA: "0".repeat(40), ...extra },
  });
  return { code: r.status, out: `${r.stdout}${r.stderr}`, tmp };
};
test("run.sh: no list is 0, or 1 when required; a longer or a non-base64 secret is 1, and no line of the list is printed", () => {
  const list = Buffer.from(`${j("ZZFAKE", "[a-z]*ZZ")}\nzzother[0-9]+zz\n`).toString("base64");
  const none = runSh("");
  assert.match(none.out, /no private names list on this run/);
  const req = runSh("", { NAMES_REQUIRED: "true" });
  assert.equal(req.code, 1, req.out);
  assert.match(req.out, /requires/);
  // GNU base64 (the runner's) refuses text that is no base64; some others, macOS's, decode anything.
  const strict = spawnSync("base64", ["-d"], { input: "a" }).status !== 0;
  for (const bad of [`${list}\n${list}`, `${list}\r${list}`, ...(strict ? ["not base64 !!"] : [])]) {
    const { code, out, tmp } = runSh(bad);
    assert.equal(code, 1, out);
    assert.match(out, /more than one line|is not base64/);
    assert.ok(!/ZZFAKE|zzother/i.test(out) && !out.includes(list), `a line of the list is printed: ${out}`);
    assert.ok(!existsSync(join(tmp, "names")), "the list's folder is left behind");
  }
});

// runShOn runs run.sh in a folder holding the clone as ./pr and a gitleaks that finds nothing.
const quietGitleaks = `#!/bin/bash
all=
canary() { all="$all${"$"}{all:+,}{\\"RuleID\\":\\"${canaryRule}\\",\\"File\\":\\"$1\\",\\"StartLine\\":$(wc -l | tr -d " ")}"; }
if [ "$1" = stdin ]; then canary ""; else for f in *; do canary "$f" < "$f"; done; fi
while [ $# -gt 0 ]; do [ "$1" = --report-path ] && echo "[$all]" > "$2"; shift; done
`;
const runShOn = (r, list, extra = {}, gitleaksText = quietGitleaks) => {
  const tmp = mkdtempSync(join(tmpdir(), "public-text-runsh-"));
  symlinkSync(r.dir, join(tmp, "pr"));
  mkdirSync(join(tmp, "gitleaks"));
  writeFileSync(join(tmp, "gitleaks", "gitleaks"), gitleaksText, { mode: 0o755 });
  const s = spawnSync("bash", [join(here, "run.sh")], {
    cwd: tmp,
    encoding: "utf8",
    env: {
      PATH: process.env.PATH,
      RUNNER_TEMP: tmp,
      NAMES: Buffer.from(list).toString("base64"),
      NAMES_REQUIRED: "true",
      HEAD_SHA: r.head,
      BASE_SHA: r.base,
      PR_TITLE: "t",
      PR_BODY: "b",
      ...extra,
    },
  });
  return { code: s.status, out: `${s.stdout}${s.stderr}`, tmp };
};
const fakeList = `${j("ZZFAKE", "[a-z]*ZZ")}\nzzother[0-9]+zz\n`;

test("run.sh: a valid list is decoded, read to the end, and its folder is gone after a green run and after a red one", () => {
  const green = runShOn(repo({ "a.txt": "x\n" }, "m"), fakeList);
  assert.equal(green.code, 0, green.out);
  assert.match(green.out, /with the names list/);
  noName(green.out);
  assert.ok(!existsSync(join(green.tmp, "names")), "the list is left behind after a green run");
  const red = runShOn(repo({ "p.wasm": big(2 * MiB, [MiB + 7]) }, "m"), fakeList);
  assert.equal(red.code, 1, red.out);
  assert.ok(red.out.split("\n").includes(namesLine), red.out);
  noName(red.out);
  assert.ok(!existsSync(join(red.tmp, "names")), "the list is left behind after a red run");
});

test("run.sh: the folder gitleaks reads is private, outside the clone, and gone after a green run, a red one, and a check that was killed", () => {
  const r = repo({ "a.txt": "x\n" }, "m");
  const work = "public-text-work";
  // Where the inputs are, told by the gitleaks that is given them.
  const tell = quietGitleaks.replace("all=\n", 'all=\npwd >> "$(dirname "$0")/at"\nls -ld . >> "$(dirname "$0")/at"\n');
  assert.notEqual(tell, quietGitleaks);
  const green = runShOn(r, fakeList, {}, tell);
  assert.equal(green.code, 0, green.out);
  const at = readFileSync(join(green.tmp, "gitleaks", "at"), "utf8");
  assert.match(at, new RegExp(`/${work}/public-text-[^/]+/inputs\\ndrwx------`));
  assert.ok(!existsSync(join(green.tmp, work)), "the inputs are left behind after a green run");
  const red = runShOn(r, fakeList, { PR_BODY: j("/ho", "me/fixture/") }, tell);
  assert.equal(red.code, 1, red.out);
  assert.ok(!existsSync(join(red.tmp, work)), "the inputs are left behind after a red run");
  // gitleaks ends the check that started it, which then removes nothing itself.
  const killed = runShOn(r, fakeList, {}, '#!/bin/bash\npwd > "$(dirname "$0")/at"\nkill -9 "$PPID"\n');
  assert.notEqual(killed.code, 0, killed.out);
  assert.match(readFileSync(join(killed.tmp, "gitleaks", "at"), "utf8"), new RegExp(`/${work}/`));
  assert.ok(!existsSync(join(killed.tmp, work)), "the inputs are left behind by a check that was killed");
  assert.ok(!existsSync(join(killed.tmp, "names")), "the list is left behind by a check that was killed");
});

// The limit is read in the process that runs check.mjs, from a file node loads before it, so a flag that stands
// in run.sh and does not reach that process is red.
test("run.sh: check.mjs runs with a heap limit of 9216 MiB, and a check that runs out of heap is red", () => {
  const r = repo({ "a.txt": "x\n" }, "m");
  const before = (text) => {
    const f = join(mkdtempSync(join(tmpdir(), "public-text-heap-")), "before.cjs");
    writeFileSync(f, text);
    return { out: `${f}.out`, env: { NODE_OPTIONS: `--require=${f}` } };
  };
  const tell = before(`require("node:fs").writeFileSync(__filename + ".out", JSON.stringify([process.argv[1], require("node:v8").getHeapStatistics().heap_size_limit]));\n`);
  const green = runShOn(r, fakeList, tell.env);
  assert.equal(green.code, 0, green.out);
  const [script, limit] = JSON.parse(readFileSync(tell.out, "utf8"));
  assert.equal(script, join(here, "check.mjs"));
  // node counts the young generation in, so the limit it tells is a little above the flag's.
  assert.ok(limit >= 9216 * MiB && limit < (9216 + 1024) * MiB, `the heap limit is ${Math.round(limit / MiB)} MiB`);
  // process.abort ends node as running out of heap does: by SIGABRT, with nothing printed by the check.
  const died = runShOn(r, fakeList, before("process.abort();\n").env);
  assert.equal(died.code, 134, died.out);
});

test("run.sh: a head that cannot be checked out is read all the same", () => {
  const r = repo({ "a.txt": "x\n" }, "m");
  const g = (...a) => execFileSync("git", ["-C", r.dir, ...a], { encoding: "utf8", input: a[0] === "hash-object" ? "x\n" : undefined }).trim();
  const blob = g("hash-object", "-w", "--stdin");
  g("update-index", "--add", "--cacheinfo", `100644,${blob},${fakeName}${"a".repeat(260)}`);
  const tree = g("write-tree");
  const head = execFileSync("git", ["-C", r.dir, "-c", "user.name=t", "-c", "user.email=t@example.com", "commit-tree", tree, "-p", r.head, "-m", "m"], { encoding: "utf8" }).trim();
  g("reset", "-q", "--hard", r.base);
  const { code, out } = runShOn({ ...r, head }, fakeList);
  assert.equal(code, 1, out);
  assert.ok(out.split("\n").includes(namesLine), out);
  noName(out);
});

test("names: the log says the read ran and over how many files", () => {
  const r = repo({ "a.txt": "nothing here\n", "dir/b.txt": "or here\n" }, "add two");
  const tracked = execFileSync("git", ["ls-files"], { cwd: r.dir, encoding: "utf8" }).split("\n").filter(Boolean).length;
  const clean = withNames(r);
  assert.equal(clean.code, 0, clean.out);
  const lines = clean.out.split("\n").filter((l) => l.startsWith("names read"));
  assert.deepEqual(lines, [`names read: ${tracked} files, list present`]);
  assert.match(lines[0], /^names read: [1-9]\d* files, list present$/);
  noName(clean.out);
  const hit = withNames(repo({ "a.txt": `${fakeName}\n`, "dir/b.txt": "or here\n" }, "add two"));
  assert.equal(hit.code, 1, hit.out);
  assert.deepEqual(hit.out.split("\n").filter((l) => l.startsWith("names read")), lines);
  // with no list there is no such line
  const none = check(r, {});
  assert.ok(!/names read/.test(none.out), none.out);
});

// The plan and bare decision classes let by a line a diff adds to a file git calls binary when the line holds
// a byte text never has, and the milestone class every such line (binaryLine); milestone and bare
// decision let by a Go checksum line anywhere (allowLine). Nothing more: the same bytes on a text file's line, in the body or in a --texts entry, and a
// checksum line with anything beside it, are hits.
test("plan, milestone and bare-decision: a binary file's line and a Go checksum line pass, and the same id elsewhere is a hit", () => {
  const ids = { plan: j("g", "4.2"), milestone: j("G", "12"), "bare-decision": j("D", "4") };
  const binOf = (text) => scan(classes, text, true).map((h) => h.cls.name);
  for (const [name, id] of Object.entries(ids)) {
    for (const b of ["\x00", "\x01", "\x1b", "\x7f", "�"]) {
      assert.deepEqual(binOf(`x${b} ${id} y`), [], `${name} on a binary file's line with ${JSON.stringify(b)}`);
      assert.deepEqual(classesOf(`x${b} ${id} y`), [name], `${name} on a text line with ${JSON.stringify(b)}`);
    }
    for (const b of ["", "\t", "\r", "\u2028", "\u2029"]) {
      const want = name === "milestone" ? [] : [name];
      assert.deepEqual(binOf(`x${b} ${id} y`), want, `${name} on a binary file's line with ${JSON.stringify(b)}`);
      assert.deepEqual(classesOf(`x${b} ${id} y`), [name], `${name} on a text line with ${JSON.stringify(b)}`);
    }
  }
  const sum = (id) => j("golang.org/x/mod v0.1.0 h1:abc/", id, "+", "a".repeat(43 - 5 - id.length), "=");
  for (const name of ["milestone", "bare-decision"]) {
    const line = sum(ids[name]);
    assert.equal(line.split("h1:")[1].length, 44);
    assert.deepEqual(classesOf(line), [], `${name} in a checksum line`);
    assert.deepEqual(classesOf(j(line, " x")), [name], `${name} in a checksum line with more on it`);
    assert.deepEqual(classesOf(line.replace(" h1:", " h2:")), [name], `${name} in a line of another hash`);
  }
});

// Compressed bytes hold a three or four byte id by chance, so on a binary file's line the agent class
// lets by W-<n> and the decision class an id of one digit; a line that also holds a longer form has all its hits.
test("agent and decision: a binary file's line lets by the short forms alone, and a longer one is a hit", () => {
  const binOf = (text) => scan(classes, text, true).map((h) => h.cls.name);
  const short = { agent: [j("W", "-1"), j("W", "-14")], decision: [j("P", "D-3"), j("D", "L-1"), j("CM", "D-7")] };
  const long = {
    agent: [j("ci", "-2"), j("files", "-lead"), j("platform", "-hub"), j("L-se", "c-1"), j("L-sp", "are")],
    decision: [j("P", "D-34"), j("D", "L-886"), j("CM", "D-12")],
  };
  for (const [name, ids] of Object.entries(short)) {
    for (const id of ids) {
      for (const b of ["\x00", "\x1b", "\x7f", "�"]) {
        assert.deepEqual(binOf(`x${b} ${id} y`), [], `${id} on a binary file's line with ${JSON.stringify(b)}`);
        assert.deepEqual(classesOf(`x${b} ${id} y`), [name], `${id} on a text line with ${JSON.stringify(b)}`);
      }
      assert.deepEqual(binOf(`x\t ${id} y`), [name], `${id} on a binary file's line with a tab alone`);
    }
    for (const id of long[name]) {
      assert.deepEqual(binOf(`x\x00 ${id} y`), [name], `${id} on a binary file's line`);
      assert.deepEqual(binOf(`${ids[0]} \x00 ${id}`), [name, name], `${id} after ${ids[0]}`);
      assert.deepEqual(binOf(`${id} \x00 ${ids[0]}`), [name, name], `${id} before ${ids[0]}`);
    }
  }
  // The longer forms are the class's own pattern less the short one, so a form added to it is held here too.
  const raw = Object.fromEntries(JSON.parse(readFileSync(patterns, "utf8")).classes.map((c) => [c.name, c]));
  assert.ok(raw.agent.binaryLine[0].includes(raw.agent.pattern.replace("|W-\\d+", "")));
  assert.ok(raw.decision.binaryLine[0].includes(raw.decision.pattern.replaceAll("-\\d+\\b", "-\\d{2,}\\b")));
});

// It takes some milliseconds: the bound is wide for a busy runner, and far below what a pattern that backtracks takes.
test("binaryLine: a line of 1 MB is read at once", () => {
  const own = classes.filter((c) => c.binaryLine.length > 0);
  assert.deepEqual(own.map((c) => c.name).sort(), ["agent", "bare-decision", "decision", "milestone", "plan"]);
  for (const tail of [j(" W", "-1"), j(" W", "-1 \x00"), j(" P", "D-3 \x00"), j(" P", "D-34 \x00")]) {
    for (const word of ["aB-1D-", "aB-1D- "]) {
      const line = word.repeat(175000) + tail;
      const t0 = performance.now();
      scan(own, line, true);
      assert.ok(performance.now() - t0 < 5000, JSON.stringify(word + tail));
    }
  }
});

// A pull request may add a line of any length, base64 for example. The shorter lines come first, so a class
// that takes the square of the length is red in seconds here, not after the minutes 1 MB would take it.
test("patterns: every class reads one unbroken run of 1 MB in under a second", () => {
  const local = "a".repeat(8);
  for (const size of [100000, 1000000]) {
    const lines = {
      "a run": "a".repeat(size),
      "base64": "aB3+x9".repeat(size / 6),
      "a run, then @": j("a".repeat(size), "@"),
      "@, then a run": j(local, "@", "b".repeat(size)),
      "@, then dots": j(local, "@", "b1.".repeat(size / 3), "1"),
      "many @": j(local, "@").repeat(size / 9),
    };
    for (const [name, line] of Object.entries(lines)) {
      for (const c of classes) {
        const t0 = performance.now();
        const hits = scan([c], line);
        const ms = Math.round(performance.now() - t0);
        assert.equal(hits.length, 0, `${c.name}, ${name}`);
        assert.ok(ms < 1000, `${c.name}: ${name}, ${line.length} characters, took ${ms} ms`);
      }
    }
  }
});

// The email class reads at most 8 characters before the @, which bounds its time. 8 is one more than the
// longest name an allow entry gives whole, noreply, so a longer name that ends in it is still a hit.
test("email: a name longer than the pattern reads, and a second address in one run, are each a hit", () => {
  const n = (t) => classesOf(t).filter((c) => c === "email").length;
  assert.equal(n(j("noreply", "@", "github.com")), 0);
  assert.equal(n(j("xnoreply", "@", "github.com")), 1);
  assert.equal(n(j("x.".repeat(50), "noreply", "@", "github.com")), 1);
  assert.equal(n(j("a", "@", "example.com_real", "@", "birdtable.fixture")), 1);
  assert.equal(n(j("x".repeat(100), "@", "users.noreply.github.com")), 0);
});

test("binaryPaths: the paths numstat calls binary, a rename's new one, and a line it cannot read throws", () => {
  assert.deepEqual([...binaryPaths("1\t0\ta.txt\0-\t-\tb.png\0-\t-\t\0old.bin\0new.bin\0" + "3\t1\t\0o.txt\0n.txt\0")], ["b.png", "new.bin"]);
  assert.deepEqual([...binaryPaths("\n-\t-\tc d\te.bin\0")], ["c d\te.bin"]);
  assert.deepEqual([...binaryPaths("")], []);
  assert.throws(() => binaryPaths("x\0"));
  assert.throws(() => binaryPaths("-\t-\t\0old.bin\0"));
});

test("run: a binary line passes only in a file git calls binary, by git's own test and never the pull request's attributes", () => {
  const id = j("G", "12");
  const bin = Buffer.concat([Buffer.from("\x89PNG\r\n\x1a\n\0\0\0\rIHDR\n"), Buffer.from(`x\x01 ${id}\n`)]);
  // A file git calls binary: its added line with the id and a control byte is let by.
  const png = repo({ "a.png": bin }, "add a.png");
  assert.equal(check(png, { PR_TITLE: "t", PR_BODY: "b" }).code, 0);
  // A plan id on a binary file's line with nothing text never has is a hit.
  const plain = repo({ "a.png": Buffer.concat([bin, Buffer.from(`as ${j("g", "4.2")} says\n`)]) }, "add a.png");
  const p = check(plain, { PR_TITLE: "t", PR_BODY: "b" });
  assert.equal(p.code, 1, p.out);
  assert.match(p.out, /a\.png, line 5: a plan id/);
  // A text file's line with the id and a U+FFFD or a control byte is a hit, in the diff and in the
  // commit's patch.
  for (const b of ["�", "\x01"]) {
    const t = check(repo({ "a.md": `x${b} ${id}\n` }, "add a.md"), { PR_TITLE: "t", PR_BODY: "b" });
    assert.equal(t.code, 1, t.out);
    assert.match(t.out, /a\.md, line 1: a milestone id/);
  }
  // The pull request's own .gitattributes cannot call a text file binary.
  const attr = check(repo({ ".gitattributes": "*.md binary\n", "a.md": `x� ${id}\n` }, "add a.md"), { PR_TITLE: "t", PR_BODY: "b" });
  assert.equal(attr.code, 1, attr.out);
  assert.match(attr.out, /a\.md, line 1: a milestone id/);
  // In a commit's own patch too: a line one commit adds and a later one removes is read there, with
  // git's test of binary and not the pull request's attributes; a binary file's line still passes.
  const later = (files, removed) => {
    const r = repo(files, "add");
    const git = (...a) => execFileSync("git", ["-C", r.dir, "-c", "user.name=t", "-c", "user.email=t@example.com", "-c", "commit.gpgsign=false", ...a], { encoding: "utf8" });
    writeFileSync(join(r.dir, removed), "y\n");
    git("add", removed);
    git("commit", "-q", "-m", "remove");
    return { ...r, head: git("rev-parse", "HEAD").trim() };
  };
  const gone = check(later({ ".gitattributes": "*.md binary\n", "a.md": `x\ufffd ${id}\n` }, "a.md"), { PR_TITLE: "t", PR_BODY: "b" });
  assert.equal(gone.code, 1, gone.out);
  assert.match(gone.out, /commit [0-9a-f]{40}, a\.md, line 1: a milestone id/);
  assert.equal(check(later({ "a.png": bin }, "a.png"), { PR_TITLE: "t", PR_BODY: "b" }).code, 0);
  // A body line with a milestone id and a U+FFFD is a hit, as are the title and the branch name.
  const r = repo({ "a.txt": "x\n" }, "m");
  const body = check(r, { PR_TITLE: "t", PR_BODY: `clean\nx� ${id}` });
  assert.equal(body.code, 1, body.out);
  assert.match(body.out, /the pull request's body, line 2: a milestone id/);
  assert.ok(!body.out.includes(id));
  assert.equal(check(r, { PR_TITLE: `x� ${id}`, PR_BODY: "b" }).code, 1);
  assert.equal(check(r, { PR_BRANCH: `x\x01${id}`, PR_TITLE: "t", PR_BODY: "b" }).code, 1);
  // A commit message line with them is a hit.
  assert.equal(check(repo({ "a.txt": "x\n" }, `m\n\nx� ${id}`), { PR_TITLE: "t", PR_BODY: "b" }).code, 1);
});

// A compiled file's content: bytes with a NUL, then lines of text with no byte that text never has.
const compiled = (...lines) => Buffer.concat([Buffer.from("\x7fELF\0\0\x01\n", "latin1"), Buffer.from(lines.map((l) => `${l}\n`).join(""))]);
// removed is a repository where one commit adds files and the next replaces each one's content, so the
// first commit's patch alone holds what they held.
const removed = (files) => {
  const r = repo(files, "add");
  const git = (...a) => execFileSync("git", ["-C", r.dir, "-c", "user.name=t", "-c", "user.email=t@example.com", "-c", "commit.gpgsign=false", ...a], { encoding: "utf8" });
  for (const p of Object.keys(files)) {
    writeFileSync(join(r.dir, p), "y\n");
    git("add", p);
  }
  git("commit", "-q", "-m", "remove");
  return { ...r, head: git("rev-parse", "HEAD").trim() };
};
const clean = { PR_BRANCH: "b", PR_TITLE: "t", PR_BODY: "b" };

test("run: a milestone id passes on every line of a compiled file, in the head diff and in a commit's patch", () => {
  const id = j("G", "12");
  for (const line of [`as ${id} says`, `as\r ${id} says`, `as\u2028 ${id} says`]) {
    for (const [place, r] of [["head diff", repo({ "a.bin": compiled(line) }, "add")], ["patch", removed({ "a.bin": compiled(line) })]]) {
      const { code, out } = check(r, clean);
      assert.equal(code, 0, `${place}, ${JSON.stringify(line.replace(id, ""))}: ${out}`);
    }
  }
});

test("run: a milestone id anywhere but a compiled file's content is a hit", () => {
  const id = j("G", "12");
  const bin = compiled("x");
  const text = { "a.md": `as ${id} says\n` };
  const attrs = { ".gitattributes": "*.md binary\n", ...text };
  for (const [place, r, env, where] of [
    ["a text file", repo(text, "add"), {}, /a\.md, line 1: a milestone id/],
    ["a text file's patch", removed(text), {}, /commit [0-9a-f]{40}, a\.md, line 1: a milestone id/],
    ["a text file .gitattributes calls binary", repo(attrs, "add"), {}, /a\.md, line 1: a milestone id/],
    ["its patch", removed(attrs), {}, /commit [0-9a-f]{40}, a\.md, line 1: a milestone id/],
    ["a text file's path", repo({ [`${id}.md`]: "x\n" }, "add"), {}, /the path of file 1 of the diff: a milestone id/],
    ["a compiled file's path", repo({ [`${id}.bin`]: bin }, "add"), {}, /the path of file 1 of the diff: a milestone id/],
    ["the branch name", repo({ "a.bin": bin }, "add"), { PR_BRANCH: `${id}-fix` }, /the pull request's branch name: a milestone id/],
    ["the title", repo({ "a.bin": bin }, "add"), { PR_TITLE: `as ${id} says` }, /the pull request's title: a milestone id/],
    ["the body", repo({ "a.bin": bin }, "add"), { PR_BODY: `as ${id} says` }, /the pull request's body, line 1: a milestone id/],
    ["a commit's message", repo({ "a.bin": bin }, `add\n\nas ${id} says`), {}, /message line 3: a milestone id/],
  ]) {
    const { code, out } = check(r, { ...clean, ...env });
    assert.equal(code, 1, `${place}: ${out}`);
    assert.match(out, where, place);
    assert.ok(!out.includes(id), place);
  }
});

// madeOf is a repository of these commits, each one {path: content, or null to remove it}. A commit
// with side merges a branch from the first commit that adds side's files, and writes its own files
// into the merge. The first commit is the base.
const madeOf = (...steps) => {
  const r = repo(steps[0], "base");
  const git = (...a) => execFileSync("git", ["-C", r.dir, "-c", "user.name=t", "-c", "user.email=t@example.com", "-c", "commit.gpgsign=false", ...a], { encoding: "utf8", stdio: ["ignore", "pipe", "ignore"] }).trim();
  const write = (files) => {
    for (const [p, v] of Object.entries(files)) {
      if (v === null) git("rm", "-q", p);
      else {
        writeFileSync(join(r.dir, p), v);
        git("add", p);
      }
    }
  };
  const main = git("rev-parse", "--abbrev-ref", "HEAD");
  for (const { side, ...files } of steps.slice(1)) {
    if (side) {
      git("checkout", "-q", "-b", "side", r.head);
      write(side);
      git("commit", "-q", "-m", "side");
      git("checkout", "-q", main);
      git("merge", "-q", "--no-ff", "--no-commit", "side");
    }
    write(files);
    git("commit", "-q", "-m", "step");
  }
  return { dir: r.dir, base: r.head, head: git("rev-parse", "HEAD") };
};

// A file is binary by its new side alone, in the head diff, a commit's patch and a merge's.
const besideBinary = ["line a", "line b", "line c", "line d", "line e", "line f"];
const withId = `as ${j("G", "12")} says\n`;
const oldBinary = compiled(...besideBinary);
const patchHit = /commit [0-9a-f]{40}, a\.md, line 1: a milestone id/;
for (const [what, steps, where] of [
  ["a text file at a binary one's path", [{ "a.md": oldBinary }, { "a.md": withId }], /::a\.md, line 1: a milestone id/],
  ["a binary file renamed to a text one", [{ "a.bin": oldBinary }, { "a.bin": null, "b.md": `${besideBinary.join("\n")}\n${withId}` }], /::b\.md, line 7: a milestone id/],
  ["the same in a commit's patch", [{ "z.txt": "z\n" }, { "a.md": oldBinary }, { "a.md": withId }, { "a.md": "x\n" }], patchHit],
  ["the same in a merge's patch", [{ "z.txt": "z\n" }, { "a.md": oldBinary }, { side: { "q.txt": "q\n" }, "a.md": withId }, { "a.md": "x\n" }], patchHit],
]) {
  test(`run: binary by the new side: ${what} is read as text`, () => {
    const r = madeOf(...steps);
    const { code, out } = check(r, clean);
    assert.equal(code, 1, out);
    assert.match(out, where);
    assert.ok(!out.includes(withId.trim()));
    // The renamed file is one change to git, not a file gone and a new one.
    if (steps[1]["a.bin"] === null) {
      assert.match(execFileSync("git", ["-C", r.dir, "diff", "-M", "--name-status", r.base, r.head], { encoding: "utf8" }), /^R\d+\ta\.bin\tb\.md$/m);
    }
  });
}

test("run: binary by the new side: a text file that becomes a compiled one passes", () => {
  const { code, out } = check(madeOf({ "a.md": "x\n" }, { "a.md": compiled(withId.trim()) }), clean);
  assert.equal(code, 0, out);
});

// What the head diff holds is not read again in a commit's patch, but a line it holds in a binary file
// never stands in for a text file's line, which a class may let by in the one and not in the other.
const planLine = `as ${j("g", "4.2")} says\n`;
const inPatch = (what) => new RegExp(`^::error title=public-text [a-z]+::commit [0-9a-f]{40}, a\\.md, line 1: a ${what} id`);
const atHead = (what, line) => new RegExp(`::a\\.md, line ${line}: a ${what} id`);
for (const [what, before, after, want] of [
  ["a milestone id in a text file that becomes a compiled one with the same line is a hit, in the patch alone", withId, compiled(withId.trim()), [inPatch("milestone")]],
  ["a milestone id in a compiled file, in a commit and at the head, passes", compiled(withId.trim()), compiled(withId.trim(), "more"), []],
  ["a milestone id in a text file, in a commit and at the head, is one hit", withId, `${withId}more\n`, [atHead("milestone", 1)]],
  ["a plan id in a compiled file, in a commit and at the head, is one hit", compiled(planLine.trim()), compiled(planLine.trim(), "more"), [atHead("plan", 2)]],
  ["a plan id in a text file that becomes a compiled one with the same line is two hits", planLine, compiled(planLine.trim()), [atHead("plan", 2), inPatch("plan")]],
]) {
  test(`run: held by the head diff: ${what}`, () => {
    const { code, out } = check(madeOf({ "z.txt": "z\n" }, { "a.md": before }, { "a.md": after }), clean);
    assert.equal(code, want.length === 0 ? 0 : 1, out);
    const hits = out.split("\n").filter((l) => /: a (milestone|plan) id/.test(l));
    assert.equal(hits.length, want.length, out);
    want.forEach((re, i) => assert.match(hits[i], re));
  });
}

test("run: binary by the new side: a file whose path is no UTF-8, which the check cannot name to git, is read as text", () => {
  const r = madeOf({ "z.txt": "z\n" }, { "a.bin": compiled(withId.trim()) });
  const git = (input, ...a) => execFileSync("git", ["-C", r.dir, "-c", "user.name=t", "-c", "user.email=t@example.com", "-c", "commit.gpgsign=false", ...a], { input, encoding: "utf8" }).trim();
  const blob = git("", "rev-parse", `${r.head}:a.bin`);
  git(Buffer.concat([Buffer.from(`100644 ${blob}\tb`), Buffer.from([0xff]), Buffer.from(".bin\n")]), "update-index", "--index-info");
  git("", "commit", "-q", "-m", "odd");
  const { code, out } = check({ dir: r.dir, base: r.head, head: git("", "rev-parse", "HEAD") }, clean);
  assert.equal(code, 1, out);
  assert.match(out, /line 2: a milestone id/);
});

// A path is matched to git's list of binary files as git names it: git ends the diff's +++ line with a
// tab when the name holds a space, and a name that is no UTF-8 is read with U+FFFD, as another can be written.
test("run: a path with a space: a milestone id passes in a compiled file, in the head diff and in a commit's patch", () => {
  const files = { "x y.bin": compiled(withId.trim()) };
  for (const [place, r] of [["head diff", repo(files, "add")], ["patch", removed(files)]]) {
    const { code, out } = check(r, clean);
    assert.equal(code, 0, `${place}: ${out}`);
  }
});

test("run: a path with a space: a text file beside a binary one of the same name and a tab is read as text, and named without a tab", () => {
  const { code, out } = check(repo({ "x y": withId, "x y\t": oldBinary }, "add"), clean);
  assert.equal(code, 1, out);
  assert.match(out, /::x y, line 1: a milestone id/);
});

test("run: a path with a space: a hit in a text file names the path without a tab", () => {
  for (const [place, r] of [["head diff", repo({ "x y.md": withId }, "add")], ["patch", removed({ "x y.md": withId })]]) {
    const { code, out } = check(r, clean);
    assert.equal(code, 1, `${place}: ${out}`);
    assert.match(out, /x y\.md, line 1: a milestone id/, place);
    assert.ok(!/\t|%09/.test(out), place);
  }
});

test("run: a path with a space: a recorded exception matches it, and another content of the file is read", () => {
  const entry = { repo: "o/r", path: "x y.md", sha256: createHash("sha256").update(withId).digest("hex"), reason: "a fixture" };
  const env = { ...clean, GITHUB_REPOSITORY: "o/r" };
  const ok = check(repo({ "x y.md": withId }, "add"), env, ["--exceptions", exceptionFile([entry])]);
  assert.equal(ok.code, 0, ok.out);
  assert.match(ok.out, /x y\.md is read as an exception/);
  const other = check(repo({ "x y.md": `${withId}more\n` }, "add"), env, ["--exceptions", exceptionFile([entry])]);
  assert.equal(other.code, 1, other.out);
});

test("run: binary by the new side: a text file whose path is no UTF-8, beside a binary one at the path it is read as, is read as text", () => {
  const r = madeOf({ "z.txt": "z\n" }, { "a.md": withId, "b\ufffd.md": oldBinary });
  const git = (input, ...a) => execFileSync("git", ["-C", r.dir, "-c", "user.name=t", "-c", "user.email=t@example.com", "-c", "commit.gpgsign=false", ...a], { input, encoding: "utf8" }).trim();
  const blob = git("", "rev-parse", `${r.head}:a.md`);
  git("", "rm", "-q", "a.md");
  git(Buffer.concat([Buffer.from(`100644 ${blob}\tb`), Buffer.from([0xff]), Buffer.from(".md\n")]), "update-index", "--index-info");
  git("", "commit", "-q", "-m", "odd", "--amend");
  const { code, out } = check({ dir: r.dir, base: r.base, head: git("", "rev-parse", "HEAD") }, clean);
  assert.equal(code, 1, out);
  assert.match(out, /line 1: a milestone id/);
});

for (const [name, id] of [["plan", j("g", "4.2")], ["bare-decision", j("D", "4")], ["agent", j("W", "-14")], ["decision", j("P", "D-3")]]) {
  test(`run: binary by the new side: ${name} reads a text file at a binary one's path as text, a control byte on the line too`, () => {
    const { code, out } = check(madeOf({ "a.md": oldBinary }, { "a.md": `x\x01 ${id} y\n` }), clean);
    assert.equal(code, 1, out);
    assert.match(out, new RegExp(`title=public-text ${name}::a\\.md, line 1`));
  });
}

test("run: every other class and the names list read a compiled file's line of text, beside a milestone id too", () => {
  const id = j("G", "12");
  for (const [name, text] of [
    ["plan", j("g", "4.2")],
    ["bare-decision", j("D", "4")],
    ["decision", j("X", "D-9")],
    ["home", j("/ho", "me/fixture/")],
    ["private", j("https://github.com/birdtable/go-proc", "-private/issues/480")],
    ["agent", j("console", "-99")],
  ]) {
    for (const [place, r] of [["head diff", repo({ "a.bin": compiled(`${id} ${text} x`) }, "add")], ["patch", removed({ "a.bin": compiled(`${id} ${text} x`) })]]) {
      const { code, out } = check(r, clean);
      assert.equal(code, 1, `${name}, ${place}: ${out}`);
      assert.match(out, new RegExp(`title=public-text ${name}::`), `${name}, ${place}`);
      assert.ok(!/a milestone id/.test(out) && !out.includes(text), `${name}, ${place}`);
    }
  }
  const names = withNames(repo({ "a.bin": compiled(`${id} ${fakeName} x`) }, "add"), clean);
  assert.equal(names.code, 1, names.out);
  noName(names.out);
});

test("run: the real gitleaks finds a secret on a compiled file's line of text, beside a milestone id too", (t) => {
  const bin = realGitleaks(t);
  if (!bin) return;
  const secret = madePat(204);
  const files = { "a.bin": compiled(`${j("G", "12")} ${secret}`) };
  for (const [place, r] of [["head diff", repo(files, "add")], ["patch", removed(files)]]) {
    const { code, out } = check(r, clean, ["--gitleaks", bin]);
    assert.equal(code, 1, `${place}: ${out}`);
    assert.match(out, /a\.bin, line 2: a secret \(gitleaks rule /, place);
    assert.ok(!out.includes(secret), place);
  }
});

test("run: the branch name is read, from PR_BRANCH and in Actions from the event's head.ref, named by place, never by text", () => {
  const r = repo({ "a.txt": "x\n" }, "m");
  const plan = j("g", "4.2");
  const agent = j("console", "-99");
  const off = check(r, { PR_BRANCH: j(plan, "-fix"), PR_TITLE: "t", PR_BODY: "b" });
  assert.equal(off.code, 1, off.out);
  assert.match(off.out, /::error title=public-text plan::the pull request's branch name: a plan id/);
  assert.match(off.out, /over 1 files, the branch name, the title, the body and/);
  assert.ok(!off.out.includes(plan));
  assert.equal(check(r, { PR_BRANCH: "fix-a", PR_TITLE: "t", PR_BODY: "b" }).code, 0);
  const dir = mkdtempSync(join(tmpdir(), "public-text-test-"));
  const event = (head) => {
    const f = join(dir, `e${Math.random()}.json`);
    writeFileSync(f, JSON.stringify({ pull_request: { base: { sha: r.base }, head: { sha: r.head, ...head }, title: "t", body: "b" } }));
    return { GITHUB_ACTIONS: "true", GITHUB_EVENT_NAME: "pull_request", GITHUB_EVENT_PATH: f };
  };
  const none = { title: [], body: [] };
  // The event's branch is read, and the environment's clean one is not.
  const hit = check(r, { ...event({ ref: j("skein/", agent) }), PR_BRANCH: "clean" }, [], none);
  assert.equal(hit.code, 1, hit.out);
  assert.match(hit.out, /::error title=public-text agent::the pull request's branch name: an agent name/);
  assert.ok(!hit.out.includes(agent));
  assert.equal(check(r, event({ ref: "fix-a" }), [], none).code, 0);
  assert.equal(check(r, event({}), [], none).code, 0);
  assert.equal(check(r, event({ ref: 7 }), [], none).code, 2);
});

// texts writes a texts file of entries, and runs --texts on it with the arguments given after it.
function texts(entries, extra = []) {
  const f = join(mkdtempSync(join(tmpdir(), "public-text-texts-")), "texts.json");
  writeFileSync(f, typeof entries === "string" ? entries : JSON.stringify(entries));
  const lines = [];
  const code = run(["--patterns", patterns, "--texts", f, ...extra], {}, (l) => lines.push(l));
  return { code, out: lines.join("\n"), lines };
}

test("texts: a clean entry is 0 and prints nothing", () => {
  const { code, out } = texts([{ place: "commit abc, message", text: "fix the reader\n\nIt reads go1.22 and gosec G304." }, { place: "branch", text: "" }]);
  assert.equal(code, 0, out);
  assert.equal(out, "");
});

test("texts: the line of a home hit names what to write in place of the account name, and each is let by", () => {
  const { code, lines } = texts([{ place: "p", text: j("/ho", "me/fixture") }]);
  assert.equal(code, 1, lines.join("\n"));
  assert.deepEqual(lines, ["p, line 1: home, a home folder path: write <name>, user, you or a shell variable in place of the account name"]);
  for (const name of ["<name>", "user", "you", "$USER", "${USER}"]) assert.deepEqual(classesOf(j("/ho", `me/${name}`)), [], name);
});

test("texts: a hit of each class is 1, one line each, its place, line, class and what, never the text", () => {
  const entries = Object.entries(cases).map(([name, { hit }]) => ({ place: `the ${name} entry`, text: `clean line\n${hit[0]}` }));
  const { code, lines } = texts(entries);
  assert.equal(code, 1, lines.join("\n"));
  assert.deepEqual(
    lines,
    entries.map((e, i) => {
      const name = Object.keys(cases)[i];
      return `the ${name} entry, line 2: ${name}, ${classes.find((c) => c.name === name).what}`;
    }),
  );
  for (const { hit } of Object.values(cases)) assert.ok(!lines.join("\n").includes(hit[0]), `the output holds ${hit[0]}`);
});

test("texts: an allow-listed id and a checksum line are 0, a binary line is a hit; a place that holds an id is named by its entry", () => {
  const sum = j("golang.org/x/mod v0.1.0 h1:abc/", "D", "4+", "a".repeat(36), "=");
  assert.equal(texts([{ place: "body", text: j("gosec G", "702 and G", "304\n", sum) }]).code, 0);
  // A --texts entry is no binary file: a line with a control byte or a U+FFFD and an id is a hit.
  for (const b of ["\x00", "\ufffd"]) assert.equal(texts([{ place: "body", text: j("x", b, " G", "12") }]).code, 1);
  const id = j("g", "4.2");
  const { code, lines } = texts([{ place: "clean", text: "x" }, { place: j("branch ", id), text: j("as D", "7 says") }]);
  assert.equal(code, 1);
  assert.deepEqual(lines, ["entry 2's place, line 1: plan, a plan id", "entry 2's place, line 1: bare-decision, a bare decision id"]);
  assert.ok(!lines.join("\n").includes(id));
});

test("texts: a usage, parse or patterns error is 2 with a fixed line, and no text of the file is printed", () => {
  const id = j("g", "4.2");
  const usage = /^public-text: usage: check\.mjs --patterns <file> --texts <file>/;
  for (const [entries, why] of [
    ["[", /cannot be read as JSON/],
    // JSON.parse's own message quotes the input: [1, <id>] would print the id.
    [`[1, ${id}]`, /cannot be read as JSON/],
    [`{"place": "p", "text": "${id}"}`, /not a list of one or more entries/],
    [[], /not a list of one or more entries/],
    [[null], /entry 1 is not an object/],
    [[["p", id]], /entry 1 is not an object/],
    [[{ place: "p", text: "x" }, { text: id }], /entry 2 has no place/],
    [[{ place: " ", text: id }], /entry 1 has no place/],
    [[{ place: "p" }], /entry 1 has no text/],
    [[{ place: "p", text: 7 }], /entry 1 has no text/],
    [[{ place: "p\nq", text: id }], /entry 1's place holds a line break/],
    [[{ place: "p q", text: id }], /entry 1's place holds a line break/],
    [[{ place: "p\x1bq", text: id }], /entry 1's place holds a line break or a control character/],
    [[{ place: "::stop-commands::x", text: id }], /entry 1's place starts with ::/],
    [[{ place: " ::warning::x", text: id }], /entry 1's place starts with ::/],
    [[{ place: "##[group]x", text: id }], /entry 1's place holds ##\[/],
    [[{ place: " ##[error]x", text: id }], /entry 1's place holds ##\[/],
    // The runner finds ##[ anywhere in a line, not only at its start.
    [[{ place: "x ##[warning]y", text: id }], /entry 1's place holds ##\[/],
    [[{ place: "a##[add-mask]b", text: id }], /entry 1's place holds ##\[/],
  ]) {
    const { code, out } = texts(entries);
    assert.equal(code, 2, `${JSON.stringify(entries)}: ${out}`);
    assert.match(out, why);
    assert.match(out, /so nothing was checked$/);
    assert.ok(!out.includes(id), `the output holds the text: ${out}`);
  }
  const ok = [{ place: "p", text: id }];
  // --texts takes no clone, gitleaks, exceptions or names list: each beside it is 2, the list unread.
  for (const extra of [["--repo", "."], ["--gitleaks", "gitleaks"], ["--exceptions", join(here, "exceptions.json")], ["--names-list", join(here, "no-such-list")]]) {
    const { code, out } = texts(ok, extra);
    assert.equal(code, 2, `${extra[0]}: ${out}`);
    assert.match(out, usage);
    assert.ok(!/names list/.test(out), out);
  }
  assert.equal(run(["--texts", join(here, "patterns.json")], {}, () => {}), 2);
  assert.equal(run(["--patterns", patterns, "--texts"], {}, () => {}), 2);
  const lines = [];
  assert.equal(run(["--patterns", patterns, "--texts", join(here, "no-such-texts.json")], {}, (l) => lines.push(l)), 2);
  assert.match(lines.join("\n"), /cannot be read as JSON/);
  const f = join(mkdtempSync(join(tmpdir(), "public-text-texts-")), "texts.json");
  writeFileSync(f, JSON.stringify([{ place: "p", text: "clean" }]));
  // A patterns file that is not JSON, or holds a bad expression, is a fixed line: JSON.parse's and
  // RegExp's messages quote the file. load's own messages are fixed, and are printed.
  for (const [text, why] of [
    [`[1, ${id}]`, /the patterns cannot be read, or is not JSON, or holds an expression that is not one, so nothing was checked$/],
    [JSON.stringify({ version: 1, classes: [{ name: "x", what: "w", pattern: `(${id}` }] }), /or holds an expression that is not one/],
    [JSON.stringify({ version: 1, classes: [{ name: "x", what: "w", pattern: "x", allow: [`(${id}`] }] }), /or holds an expression that is not one/],
    [JSON.stringify({ version: 2, classes: [] }), /the patterns cannot be read: patterns: want version 1/],
  ]) {
    const bad = join(mkdtempSync(join(tmpdir(), "public-text-test-")), "p.json");
    writeFileSync(bad, text);
    const out = [];
    assert.equal(run(["--patterns", bad, "--texts", f], {}, (l) => out.push(l)), 2);
    assert.match(out.join("\n"), why);
    assert.ok(!out.join("\n").includes(id), out.join("\n"));
  }
});

test("texts: run as a program, the exit codes are 0, 1 and 2", () => {
  const dir = mkdtempSync(join(tmpdir(), "public-text-texts-"));
  const exit = (entries, more = {}) => {
    const f = join(dir, `t${Math.random()}.json`);
    writeFileSync(f, JSON.stringify(entries));
    const env = { PATH: process.env.PATH ?? "", ...more };
    return spawnSync(process.execPath, [join(here, "check.mjs"), "--patterns", patterns, "--texts", f], { encoding: "utf8", env }).status;
  };
  // In Actions, --texts reads no event and no token: off a pull request, with no event or a push's, and
  // on one with a token and an API it cannot reach, it answers by its file alone.
  const push = join(dir, "push.json");
  writeFileSync(push, JSON.stringify({ ref: "refs/heads/main" }));
  const pr = join(dir, "pr.json");
  writeFileSync(pr, JSON.stringify({ pull_request: { node_id: "x", base: { sha: "a".repeat(40) }, head: { sha: "b".repeat(40), ref: "b" }, title: "t", body: "b" } }));
  for (const more of [
    {},
    { GITHUB_ACTIONS: "true" },
    { GITHUB_ACTIONS: "true", GITHUB_EVENT_NAME: "push", GITHUB_EVENT_PATH: push },
    { GITHUB_ACTIONS: "true", GITHUB_EVENT_NAME: "pull_request", GITHUB_EVENT_PATH: pr, GITHUB_TOKEN: "x", GITHUB_GRAPHQL_URL: "https://127.0.0.1:1/graphql" },
  ]) {
    assert.equal(exit([{ place: "p", text: "clean" }], more), 0, JSON.stringify(more));
    assert.equal(exit([{ place: "p", text: j("G", "12") }], more), 1, JSON.stringify(more));
    assert.equal(exit([], more), 2, JSON.stringify(more));
  }
  // The same run without --texts reads the event, and off a pull request it is 2.
  const r = spawnSync(process.execPath, [join(here, "check.mjs"), "--patterns", patterns, "--repo", dir], { encoding: "utf8", env: { PATH: process.env.PATH ?? "", GITHUB_ACTIONS: "true" } });
  assert.equal(r.status, 2, r.stdout);
  assert.match(r.stdout, /the check could not run, so nothing was checked/);
});

test("patterns: this repository's own tree holds no hit of the plan, milestone or bare decision class", () => {
  const files = execFileSync("git", ["-C", join(here, ".."), "ls-files", "-z"], { encoding: "utf8" }).split("\0").filter(Boolean);
  const mine = classes.filter((c) => ["plan", "milestone", "bare-decision"].includes(c.name));
  const found = [];
  for (const p of files) {
    let text;
    try {
      text = readFileSync(join(here, "..", p), "utf8");
    } catch {
      continue;
    }
    for (const h of scan(mine, text)) found.push(`${p}:${h.line} ${h.cls.name}`);
  }
  assert.deepEqual(found, []);
});

test("run: an input gitleaks passes over unread is 2, named, and the canary's line is never a hit", () => {
  const bin = fake();
  const skipped = check(repo({ "a.txt": "SKIPPED\n" }, "m"), {}, ["--gitleaks", bin]);
  assert.equal(skipped.code, 2, skipped.out);
  assert.match(skipped.out, /::error title=public-text::the check could not run, so nothing was checked: gitleaks did not read file 1 of the diff to its end, so it was not checked/);
  const title = check(repo({ "a.txt": "x\n" }, "m"), { PR_TITLE: "SKIPPED" }, ["--gitleaks", bin]);
  assert.equal(title.code, 2, title.out);
  assert.match(title.out, /gitleaks did not read the pull request's title to its end/);
  // The canary's own line, in a file, the title and a message, is the canary's finding and no hit.
  const r = repo({ "a.txt": `x\n${gitleaksCanary}\n` }, `m\n\n${gitleaksCanary}`);
  const quiet = check(r, { PR_TITLE: gitleaksCanary }, ["--gitleaks", bin]);
  assert.equal(quiet.code, 0, quiet.out);
});

// stacked is repo with a commit for each map of files, in order, each written over the one before:
// a text or a Buffer for each path.
function stacked(commits) {
  const dir = mkdtempSync(join(tmpdir(), "public-text-test-"));
  const git = (...a) => execFileSync("git", ["-C", dir, "-c", "user.name=t", "-c", "user.email=t@example.com", "-c", "commit.gpgsign=false", ...a], { encoding: "utf8" });
  git("init", "-q");
  writeFileSync(join(dir, "README"), "base\n");
  git("add", "README");
  git("commit", "-q", "-m", "base");
  const base = git("rev-parse", "HEAD").trim();
  const shas = [];
  for (const [i, files] of commits.entries()) {
    for (const [p, data] of Object.entries(files)) {
      mkdirSync(dirname(join(dir, p)), { recursive: true });
      writeFileSync(join(dir, p), data);
      git("add", p);
    }
    git("commit", "-q", "--allow-empty", "-m", `commit ${i + 1}`);
    shas.push(git("rev-parse", "HEAD").trim());
  }
  return { dir, base, head: shas[shas.length - 1], shas };
}

test("run: the real gitleaks reads an input whatever it begins with, and the check fails closed on one it passes over", (t) => {
  const bin = process.env.GITLEAKS;
  if (!bin) {
    assert.ok(!process.env.CI, "CI is set and GITLEAKS is not, so this test cannot run");
    t.diagnostic("GITLEAKS is not set, so the real gitleaks was not run");
    return;
  }
  // A fixed token of github-pat's shape, derived so it is never a literal here.
  const tok = j("gh", "p_", createHash("sha512").update("public-text fixture 82").digest("base64").replace(/[^A-Za-z0-9]/g, "").slice(0, 36));
  const pat = /a secret \(gitleaks rule github-pat\)/;
  const td = "plugins/golangci-lint/9.9.9/testdata";
  // Each first line gitleaks once took for a binary file's, and passed over the input it began.
  const magics = { pdf: "%PDF-1.7", rtf: "{\\rtf1", wasm: "\0asm\x01\0\0\0" };
  for (const [k, m] of Object.entries(magics)) {
    // The secret after the first line: in a testdata JSON and a go.sum, whose inputs hold no path, and in
    // a file the head diff also holds, so its first commit's patch is read without its path. A file
    // named by the first line begins its input with it.
    const r = stacked([
      { [`${td}/${k}.json`]: `${m}\n{"token":"${tok}"}\n`, "go.sum": `${m}\n${tok}\n`, "notes.txt": `${m}\n${tok}\n`, ...(k === "pdf" ? { [m]: `${tok}\n` } : {}) },
      { "notes.txt": "clean\n" },
    ]);
    const { code, out } = check(r, {}, ["--gitleaks", bin]);
    assert.equal(code, 1, `${k}: ${out}`);
    for (const place of [`${td}/${k}.json, line 2: `, "go.sum, line 2: ", `commit ${r.shas[0]}, notes.txt, line 2: `, ...(k === "pdf" ? [`${m.replace("%", "%25")}, line 1: `] : [])]) {
      assert.match(out, new RegExp(place.replace(/[.%{\\]/g, "\\$&") + pat.source), `${k}: ${place}`);
    }
  }
  // A tar's magic is at byte 257, past any first line: gitleaks still passes over that input, and
  // the check fails closed on it, naming it.
  const path = "x.txt";
  const pad = "0".repeat(257 - (gitleaksHead.length + 1) - (path.length + 1));
  const tar = check(repo({ [path]: `${pad}ustar\n${tok}\n` }, "m"), {}, ["--gitleaks", bin]);
  assert.equal(tar.code, 2, tar.out);
  assert.match(tar.out, /gitleaks did not read file 1 of the diff to its end, so it was not checked/);
  // So does it over the first piece of an input too long for one.
  const largeTar = check(repo({ "a.txt": "x\n", [path]: `${pad}ustar\n${tok}\n${"x\n".repeat(gitleaksPiece / 2)}` }, "m"), {}, ["--gitleaks", bin]);
  assert.equal(largeTar.code, 2, largeTar.out);
  assert.match(largeTar.out, /gitleaks did not read file 2 of the diff to its end, so it was not checked/);
  // A plain file is still clean.
  const plain = check(repo({ "a.txt": "nothing here\n" }, "m"), {}, ["--gitleaks", bin]);
  assert.equal(plain.code, 0, plain.out);
  // A binary larger than a pipe's buffer, rebuilt in a later commit: the first commit's patch is
  // read without its path, beginning with the binary's own first line, and is read whole.
  const blob = (seed) => {
    const b = Buffer.alloc(200000);
    for (let i = 0; i < b.length; i++) b[i] = i % 997 === 996 ? 10 : (i * 7 + seed) % 9;
    return Buffer.concat([Buffer.from("\0asm\x01\0\0\0"), b]);
  };
  const wasm = stacked([{ "plugin.wasm": blob(1) }, { "plugin.wasm": blob(2) }]);
  const rebuilt = check(wasm, {}, ["--gitleaks", bin]);
  assert.equal(rebuilt.code, 0, rebuilt.out);
});

// starts is what the fake gitleaks bin was started for: [its config's rule, the files it was given].
const starts = (bin) => readFileSync(join(dirname(bin), "starts"), "utf8").trim().split("\n").map((l) => JSON.parse(l));

test("run: gitleaks starts once for each config whatever the number of files and commits, and however long one is", () => {
  const bin = fake();
  const files = (n) => Object.fromEntries(Array.from({ length: 12 }, (_, i) => [`f${i}.txt`, `${n} ${i}\n${i % 5 === 0 ? "FAKE-SECRET\n" : ""}`]));
  const td = "plugins/golangci-lint/9.9.9/testdata/a.json";
  const r = stacked([{ ...files(1), [td]: "FAKE-SECRET\n", "go.sum": "x\nFAKE-SECRET\n" }, files(2), files(3)]);
  const { code, out } = check(r, {}, ["--gitleaks", bin]);
  assert.equal(code, 1, out);
  // The head diff's 12 files and the paths of 2 more, 12 in each of two patches, 3 messages, and the
  // branch name, the title and the body.
  assert.deepEqual(starts(bin), [["fake-rule", 14 + 24 + 3 + 3], ["fake-testdata-rule", 1], ["fake-gosum-rule", 1]]);
  // Each finding is told at its own input's place: the first file, a middle one, the last.
  const told = out.split("\n").filter((l) => l.includes("public-text secret::")).map((l) => l.replace(/^.*?public-text secret::/, "").replace(/: a secret.*rule (.*)\)$/, " $1"));
  const diffHits = ["f0.txt", "f10.txt", "f5.txt"].map((f) => `${f}, line 2 fake-rule`);
  assert.deepEqual(told, [...diffHits, `${td}, line 1 fake-testdata-rule`, "go.sum, line 2 fake-gosum-rule"]);
  // An input over a piece is two files, beside the rest.
  const large = fake();
  const two = check(repo({ "a.txt": "FAKE-SECRET\n", "b.txt": `${"x\n".repeat(gitleaksPiece / 2)}FAKE-SECRET\n`, "c.txt": "c\n" }, "m"), {}, ["--gitleaks", large]);
  assert.equal(two.code, 1, two.out);
  assert.match(two.out, /a\.txt, line 1: a secret/);
  assert.match(two.out, new RegExp(`b\\.txt, line ${gitleaksPiece / 2 + 1}: a secret`));
  assert.deepEqual(starts(large), [["fake-rule", 8]]);
  // The size is in bytes: a text of fewer characters than a piece has bytes is over it all the same.
  const wide = fake();
  const three = check(repo({ "a.txt": `${"\u00e9".repeat(gitleaksPiece / 2)}\nFAKE-SECRET\n` }, "m"), {}, ["--gitleaks", wide]);
  assert.equal(three.code, 1, three.out);
  assert.match(three.out, /a\.txt, line 2: a secret/);
  assert.deepEqual(starts(wide), [["fake-rule", 6]]);
});

test("run: one input passed over among many is 2 and named, wherever it is, and the inputs' folder is gone after every end", () => {
  const bin = fake();
  const tmp = mkdtempSync(join(tmpdir(), "public-text-test-"));
  const many = (at, text) => repo(Object.fromEntries(["a", "b", "c", "d", "e"].map((f) => [`${f}.txt`, f === at ? `${text}\n` : `${f}\n`])), "m");
  const over = `SKIPPED\n${"x\n".repeat(gitleaksPiece / 2)}`;
  const cases = [
    [many("a", "SKIPPED"), {}, 2, /gitleaks did not read file 1 of the diff to its end/],
    [many("c", "SKIPPED"), {}, 2, /gitleaks did not read file 3 of the diff to its end/],
    [many("e", "SKIPPED"), {}, 2, /gitleaks did not read file 5 of the diff to its end/],
    [many("b", over), {}, 2, /gitleaks did not read file 2 of the diff to its end/],
    [many("", ""), { PR_BODY: "SKIPPED" }, 2, /gitleaks did not read the pull request's body to its end/],
    [many("d", "FAIL"), {}, 2, /gitleaks failed on the 9 texts it was given together \(exit 3\): it failed/],
    [many("d", "FAKE-SECRET"), {}, 1, /d\.txt, line 1: a secret/],
    [many("", ""), {}, 0, /no hits/],
  ];
  const was = process.env.TMPDIR;
  process.env.TMPDIR = tmp;
  try {
    for (const [r, env, want, line] of cases) {
      const { code, out } = check(r, env, ["--gitleaks", bin]);
      assert.equal(code, want, out);
      assert.match(out, line);
      assert.deepEqual(readdirSync(tmp), [], `left behind: ${line}`);
    }
  } finally {
    if (was === undefined) delete process.env.TMPDIR;
    else process.env.TMPDIR = was;
  }
});

// besideStdin is a gitleaks that runs bin as it is told to and then once more for each file in the folder,
// as stdin with the same flags. It writes a line for each start: the sizes it was given, both ways' findings
// and their milliseconds.
function besideStdin(bin) {
  const dir = mkdtempSync(join(tmpdir(), "public-text-beside-"));
  const self = join(dir, "gitleaks");
  writeFileSync(self, `#!/usr/bin/env node
const fs = require("node:fs");
const { spawnSync } = require("node:child_process");
const a = process.argv.slice(2), at = a.indexOf("--report-path") + 1;
const start = (args, stdin) => {
  const t = process.hrtime.bigint();
  const r = spawnSync(${JSON.stringify(bin)}, args, { stdio: [stdin, "pipe", "pipe"], encoding: "utf8", maxBuffer: 1 << 28 });
  if (r.error || r.status !== 0) { console.error(r.error ? r.error.code : r.stderr); process.exit(5); }
  return Number(process.hrtime.bigint() - t) / 1e6;
};
const read = (p, name) => JSON.parse(fs.readFileSync(p, "utf8")).map((f) => [name ?? f.File, f.RuleID, f.StartLine, f.StartColumn, f.EndLine, f.EndColumn].join(" "));
const row = { sizes: fs.readdirSync(".").map((n) => fs.statSync(n).size), ms: start(a, "ignore"), oldMs: 0, old: [] };
row.found = read(a[at]);
for (const n of fs.readdirSync(".")) {
  const b = ["stdin", ...a.slice(2)];
  b[b.indexOf("--report-path") + 1] = a[at] + ".old";
  // The file itself, not a pipe: a read of it gives a whole piece at once.
  const file = fs.openSync(n);
  row.oldMs += start(b, file);
  fs.closeSync(file);
  row.old.push(...read(a[at] + ".old", n));
}
fs.appendFileSync(__dirname + "/rows", JSON.stringify(row) + "\\n");
`, { mode: 0o755 });
  return { bin: self, rows: () => readFileSync(join(dir, "rows"), "utf8").trim().split("\n").map((l) => JSON.parse(l)) };
}

// realGitleaks is the gitleaks GITLEAKS names, or undefined off CI when it names none.
function realGitleaks(t) {
  const bin = process.env.GITLEAKS;
  if (bin) return bin;
  assert.ok(!process.env.CI, "CI is set and GITLEAKS is not, so this test cannot run");
  t.diagnostic("GITLEAKS is not set, so the real gitleaks was not run");
  return undefined;
}

// Made-up secrets, derived from n so none is a literal here: a token of github-pat's shape, and a
// private key's block with body between its two lines.
const letters = (seed, n) => createHash("sha512").update(seed).digest("base64").replace(/[^A-Za-z0-9]/g, "").slice(0, n);
const madePat = (n) => j("gh", "p_", letters(`public-text piece ${n}`, 36));
const keyBlock = (body) => `${j("-----BEGIN RSA", " PRIVATE KEY-----")}\n${body}${j("-----END RSA", " PRIVATE KEY-----")}\n`;
// exactly is the text of a file at path whose input, with its path and this check's two lines, is size
// bytes: head, then lines of filler, then tail. gap is what ends each line of filler.
const exactly = (path, size, head, tail, gap = "\n") => {
  let left = size - [gitleaksHead, path, gitleaksCanary].join("\n").length - 1 - head.length - tail.length;
  const line = `plain words and nothing else here${gap}`;
  const n = Math.floor(left / line.length) - 1;
  left -= n * line.length;
  return head + line.repeat(n) + "x".repeat(left - 1) + "\n" + tail;
};

test("run: the real gitleaks reads a file of a whole piece uncut, and finds the secrets of each size around it", (t) => {
  const real = realGitleaks(t);
  if (!real) return;
  const path = "a.txt";
  for (const [size, files] of [[gitleaksPiece - 1, 1], [gitleaksPiece, 1], [gitleaksPiece + 1, 2]]) {
    const { bin, rows } = besideStdin(real);
    // No empty line anywhere, and a token on the first line, in the middle and on the last line.
    const list = exactly(path, size, `${madePat(1)}\n`, `${madePat(3)}\n`).split("\n");
    const mid = list.length >> 1;
    list.splice(mid, 2, madePat(2), "y".repeat(list[mid].length + list[mid + 1].length - madePat(2).length));
    const text = list.join("\n");
    const { code, out } = check(repo({ [path]: text }, "m"), {}, ["--gitleaks", bin]);
    assert.equal(code, 1, out);
    const lines = [...out.matchAll(/a\.txt, line (\d+): a secret \(gitleaks rule github-pat\)/g)].map((m) => Number(m[1]));
    assert.deepEqual(lines, [1, mid + 1, text.split("\n").length - 1], `${size} bytes: ${out}`);
    // The branch name, the title, the body and the message are four more.
    const [{ sizes }] = rows();
    assert.equal(sizes.length, files + 4, `${size} bytes`);
    assert.equal(sizes.includes(size), files === 1, `${size} bytes`);
  }
  // One key block from the file's first line to its last is found only if no cut falls inside it. An
  // empty line after every line lets gitleaks cut at once wherever its piece ends, so this goes red when
  // a gitleaks reads less than gitleaksPiece at a time.
  for (const gap of ["\n\n", "\n"]) {
    const [open, close] = keyBlock("|").split("|");
    const whole = check(repo({ [path]: exactly(path, gitleaksPiece, open, close, gap) }, "m"), {}, ["--gitleaks", real]);
    assert.equal(whole.code, 1, `gitleaks cut a file of ${gitleaksPiece} bytes, so gitleaksPiece is too large for it: ${whole.out}`);
    assert.match(whole.out, /a\.txt, line 1: a secret \(gitleaks rule private-key\)/);
  }
});

// The shapes of a long text: what its lines are, and its bytes are never the same at two cuts.
const longTexts = {
  "short lines": (n) => `${"plain words and nothing else ".repeat(2)}here\n`.repeat(n / 63),
  "short lines, an empty one after each": (n) => `${"plain words and nothing else ".repeat(2)}her\n\n`.repeat(n / 63),
  "one long line": (n) => `${"x ".repeat(n / 2)}\n`,
  "one long line of characters of 2 bytes": (n) => `${"\u00e9".repeat(n / 2)}\n`,
  "one long line of characters of 3 bytes": (n) => `${"\u20ac".repeat(n / 3)}\n`,
  "one long line of characters of 4 bytes": (n) => `${"\u{1f600}".repeat(n / 4)}\n`,
  "a long line between short ones": (n) => `${"short\n".repeat(n / 24)}${"x ".repeat(n / 4)}\n${"short\n".repeat(n / 24)}`,
};
// placed is each piece of text with where its bytes are in text: from start to end.
const placed = (text) => {
  const bytes = Buffer.from(text);
  return pieces(text).map((p) => {
    let start = 0;
    for (let i = 0; i < p.line; i++) start = bytes.indexOf(10, start) + 1;
    start += p.column;
    const lines = p.whole.toString("utf8").split("\n");
    assert.equal(lines[0], gitleaksHead);
    assert.equal(lines[p.last - 1], gitleaksCanary);
    assert.equal(lines.length, p.last + 1);
    const body = p.whole.subarray(gitleaksHead.length + 1, p.whole.length - gitleaksCanary.length - 1);
    let end = start + body.length;
    if (!bytes.subarray(start, end).equals(body)) end--;
    assert.ok(bytes.subarray(start, end).equals(body.subarray(0, end - start)), "a piece is not the text's own bytes");
    return { ...p, start, end };
  });
};

test("pieces: a long text is read in overlapping pieces, each of gitleaksPiece bytes or less, cut at a line's start where one is near", () => {
  for (const [name, make] of Object.entries(longTexts)) {
    const text = make(400_000);
    const bytes = Buffer.from(text);
    const all = placed(text);
    assert.ok(all.length > 3, name);
    assert.equal(all[0].start, 0, name);
    assert.equal(all[all.length - 1].end, bytes.length, name);
    all.forEach((p, i) => {
      assert.ok(p.whole.length <= gitleaksPiece, `${name}: piece ${i + 1} is ${p.whole.length} bytes`);
      // A character cut in two is no UTF-8, and this throws on it.
      new TextDecoder("utf-8", { fatal: true }).decode(p.whole);
      if (i > 0) assert.ok(all[i - 1].end - p.start >= gitleaksOverlap, `${name}: pieces ${i} and ${i + 1} share ${all[i - 1].end - p.start} bytes`);
      for (const at of [p.start, p.end]) {
        const near = bytes.subarray(Math.max(0, at - gitleaksOverlap + 4), at).includes(10);
        if (at > 0 && near) assert.equal(bytes[at - 1], 10, `${name}: piece ${i + 1} is cut inside a line at ${at}, and a line starts near`);
      }
    });
  }
  // A text that just fits is one piece, and one byte more makes it two.
  const room = gitleaksPiece - gitleaksHead.length - gitleaksCanary.length - 2;
  for (const line of ["x\n", "x"]) {
    const fits = `${line.repeat(room).slice(0, room - 1)}\n`;
    assert.deepEqual(pieces(fits).map((p) => p.whole.length), [gitleaksPiece]);
    assert.equal(pieces(`x${fits}`).length, 2);
  }
  assert.deepEqual(pieces("").map((p) => p.last), [2]);
});

test("run: a long input's findings are told once, at its own lines, and each piece must be read to its end", () => {
  const n = 40_000;
  const lines = Array.from({ length: n }, (_, i) => `l${i}`);
  // The input is the path, then the lines. One finding is in the first piece alone, one is in what the
  // first two share, one is in the last alone.
  const [first, second] = placed(`a.txt\n${lines.join("\n")}\n`);
  const inBoth = second.line + 100;
  assert.ok(inBoth < first.last - 2);
  for (const l of [5, inBoth, n]) lines[l - 1] = lines[l - 1].length < 11 ? "FAKE-SECRET" : lines[l - 1];
  const bin = fake();
  const { code, out } = check(repo({ "a.txt": `${lines.join("\n")}\n` }, "m"), {}, ["--gitleaks", bin]);
  assert.equal(code, 1, out);
  assert.deepEqual([...out.matchAll(/::a\.txt, line (\d+): a secret/g)].map((m) => Number(m[1])), [5, inBoth, n]);
  const read = placed(`a.txt\n${lines.join("\n")}\n`).length;
  assert.match(out, new RegExp(`^public-text: file 1 of the diff is long, so gitleaks read it in ${read} overlapping pieces$`, "m"));
  // A piece passed over is 2, whichever it is: the text that makes it so is on a line of one piece alone.
  const clean = Array.from({ length: n }, (_, i) => `l${i}`);
  for (const at of [2, first.last + 1000, n]) {
    const list = clean.with(at - 1, "SKIPPED");
    const skipped = check(repo({ "a.txt": `${list.join("\n")}\n` }, "m"), {}, ["--gitleaks", fake()]);
    assert.equal(skipped.code, 2, `line ${at}: ${skipped.out}`);
    assert.match(skipped.out, /gitleaks did not read file 1 of the diff to its end, so it was not checked/);
  }
  // The same for a body, and no such line for an input of one piece.
  const body = check(repo({ "a.txt": "x\n" }, "m"), { PR_BODY: `${clean.join("\n")}\nFAKE-SECRET` }, ["--gitleaks", fake()]);
  assert.equal(body.code, 1, body.out);
  assert.match(body.out, new RegExp(`the pull request's body, line ${n + 1}: a secret`));
  assert.match(body.out, /^public-text: the pull request's body is long, so gitleaks read it in \d+ overlapping pieces$/m);
  assert.ok(!body.out.includes("file 1 of the diff is long"), body.out);
});

test("run: the real gitleaks finds a secret across each cut of a long input, once and at its line", (t) => {
  const real = realGitleaks(t);
  if (!real) return;
  const files = {};
  const want = [];
  for (const [i, [name, make]] of Object.entries(longTexts).entries()) {
    const path = `f${i}.txt`;
    const text = make(400_000);
    const bytes = Buffer.from(`${path}\n${text}`);
    const all = placed(bytes.toString("utf8"));
    // The path is the input's first line, so a line of the file is one less.
    const lineAt = (at) => bytes.subarray(0, at).filter((b) => b === 10).length;
    const put = (at, s) => bytes.write(s, at);
    for (const [k, p] of all.slice(0, -1).entries()) {
      if (bytes[p.end - 1] === 10) {
        // The cut is between two lines, so what lies across it is a key's block: each of its lines is
        // written over the start of one of the text's, the cut in its middle.
        const [open, , close] = keyBlock("\n").split("\n");
        const starts = [p.end];
        for (let at = p.end - 1; starts.length < 7; at--) if (bytes[at - 1] === 10 && bytes[at] !== 10) starts.unshift(at);
        for (let at = p.end; starts.length < 13; at++) if (bytes[at] === 10 && bytes[at + 1] !== 10 && at + 1 !== p.end) starts.push(at + 1);
        const room = bytes.indexOf(10, starts[0]) - starts[0];
        if (room < open.length) continue;
        starts.forEach((at, j) => put(at, j === 0 ? open : j === 12 ? close : letters(`${name} ${k} ${j}`, 40)));
        want.push(`${path}, line ${lineAt(starts[0])} private-key`);
      } else {
        // Inside a line: a token with the cut in its middle, and another that both pieces hold whole.
        for (const [j, near] of [p.end - 20, p.end - 5000].entries()) {
          let at = near;
          while ((bytes[at] & 0xc0) === 0x80 || (i === 2 && bytes[at] === 32)) at--;
          let to = at + 42;
          while ((bytes[to] & 0xc0) === 0x80) to++;
          put(at, ` ${madePat(i * 1000 + k * 10 + j)}${" ".repeat(to - at - 41)}`);
          assert.ok(j === 1 || (at + 1 < p.end && p.end < at + 41));
          want.push(`${path}, line ${lineAt(at)} github-pat`);
        }
      }
    }
    files[path] = bytes.subarray(path.length + 1);
  }
  const { code, out } = check(repo(files, "m"), {}, ["--gitleaks", real]);
  assert.equal(code, 1, out);
  const told = [...out.matchAll(/::(f\d\.txt, line \d+): a secret \(gitleaks rule (.*)\)$/gm)].map((m) => `${m[1]} ${m[2]}`);
  assert.ok(want.filter((w) => w.endsWith("private-key")).length > 6 && want.filter((w) => w.endsWith("github-pat")).length > 24, want.join("\n"));
  assert.deepEqual(told.sort(), want.sort());
});

test("run: the real gitleaks's finding that a piece holds in part and the next one whole is one", (t) => {
  const real = realGitleaks(t);
  if (!real) return;
  const text = Buffer.from(`a.txt\n${"x ".repeat(100_000)}\n`);
  const [first] = placed(text.toString("utf8"));
  // A token of three parts, whose last part has no fixed length: 60 bytes of it are after the cut.
  const token = [j("ey", "J", letters("part 1", 30)), j("ey", "J", letters("part 2", 60)), letters("part 3", 80)].join(".");
  text.write(` ${token} `, first.end + 60 - token.length);
  const { code, out } = check(repo({ "a.txt": text.subarray(6) }, "m"), {}, ["--gitleaks", real]);
  assert.equal(code, 1, out);
  assert.equal(out.split("\n").filter((l) => l.includes("a.txt, line 1: a secret (gitleaks rule jwt)")).length, 1, out);
});

test("run: the real gitleaks's finding that a piece holds whole and the next one in part is one", (t) => {
  const real = realGitleaks(t);
  if (!real) return;
  const text = Buffer.from(`a.txt\n${"x ".repeat(100_000)}\n`);
  const second = placed(text.toString("utf8"))[1];
  // The second piece starts inside the name, and what it holds of the name is a finding too.
  const value = createHash("sha256").update("public-text whole and part").digest("base64").replace(/[^A-Za-z0-9]/g, "").slice(0, 32);
  text.write(` ${"a".repeat(30)}_${j("api_", "key")} = "${value}" `, second.start - 15);
  assert.equal(placed(text.toString("utf8"))[1].start, second.start);
  const { code, out } = check(repo({ "a.txt": text.subarray(6) }, "m"), {}, ["--gitleaks", real]);
  assert.equal(code, 1, out);
  assert.equal(out.split("\n").filter((l) => l.includes("a.txt, line 1: a secret (gitleaks rule generic-api-key)")).length, 1, out);
});

test("run: the real gitleaks reads a long input of any size to its end", (t) => {
  const real = realGitleaks(t);
  if (!real) return;
  // Sixty sizes in a row, so the last line starts at each byte from 119,155 to 119,214, in one long line
  // and in lines of 80 bytes.
  const files = {};
  for (let i = 0; i < 60; i++) {
    for (const [k, unit] of [["a", "x ".repeat(40)], ["b", `${"x ".repeat(39)}x\n`]]) {
      const path = `${k}${String(i).padStart(2, "0")}.txt`;
      const size = 119_155 + i - (gitleaksHead.length + 1) - (path.length + 1);
      files[path] = `${unit.repeat(1500).slice(0, size - 2)}x\n`;
    }
  }
  const { code, out } = check(repo(files, "m"), {}, ["--gitleaks", real]);
  assert.equal(code, 0, out);
  assert.equal(out.split("\n").filter((l) => /^public-text: file \d+ of the diff is long, so gitleaks read it in 2 overlapping pieces$/.test(l)).length, 120, out);
});

test("run: the real gitleaks reads a long input with its own config, and a recorded exception holds for a long file", (t) => {
  const real = realGitleaks(t);
  if (!real) return;
  const k = j("ke", "y");
  const sum = (i) => createHash("sha256").update(`public-text long ${i}`).digest("base64");
  const mixed = sum("mixed").replace(/[^A-Za-z0-9]/g, "").slice(0, 32);
  const td = "plugins/golangci-lint/v2.6.0/testdata/cases/long";
  const sums = Array.from({ length: 2500 }, (_, i) => `example.com/x/oauth${i} v0.1.${i} h1:${sum(i)}`);
  const linters = Array.from({ length: 5000 }, () => JSON.stringify({ [k]: "exhaustruct_v5", on: false }));
  const text = (lines) => `${lines.join("\n")}\n`;
  // The line of the text that is in the middle of what its first two pieces share: a path of one line is
  // before it.
  const shared = (path, lines) => {
    const [a, b] = placed(`${path}\n${text(lines)}`);
    return Math.floor((b.line + b.line + (a.last - 2 - b.line)) / 2);
  };
  const key = `${j("api_", k)} = "${mixed}"`;
  const atSum = shared("go.sum", sums);
  const atList = shared(`${td}/b.json`, linters);
  const files = {
    // What each config allows passes in a long file too, on lines of its own and on one line whose second
    // piece starts among it.
    "a/go.sum": text(sums),
    [`${td}/a.json`]: text(linters),
    [`${td}/one-line.json`]: `["${"x ".repeat(35_000)}",${linters.slice(0, 600).join(",")},"${"x ".repeat(20_000)}"]\n`,
    // A secret among them is told once, at its line.
    "go.sum": text(sums.with(atSum - 1, key)),
    [`${td}/b.json`]: text(linters.with(atList - 1, JSON.stringify({ [k]: mixed }))),
  };
  const r = repo(files, "m");
  const { code, out } = check(r, {}, ["--gitleaks", real]);
  assert.equal(code, 1, out);
  assert.equal([...out.matchAll(/^public-text: file \d of the diff is long, so gitleaks read it in \d overlapping pieces$/gm)].length, 5, out);
  const told = (o) => [...o.matchAll(/::(\S+), line (\d+): a secret \(gitleaks rule (.*)\)$/gm)].map((m) => [m[1], Number(m[2]), m[3]]);
  const want = [["go.sum", atSum, "generic-api-key"], [`${td}/b.json`, atList, "generic-api-key"]];
  assert.deepEqual(told(out).sort(), want.sort());
  // An exception for the one long file at its content leaves the other's finding, and a changed byte ends it.
  const entry = { repo: "o/r", path: "go.sum", sha256: createHash("sha256").update(files["go.sum"]).digest("hex"), reason: "a fixture" };
  const env = { GITHUB_REPOSITORY: "o/r" };
  const excepted = check(r, env, ["--gitleaks", real, "--exceptions", exceptionFile([entry])]);
  assert.deepEqual(told(excepted.out), want.filter(([p]) => p !== "go.sum"), excepted.out);
  const changed = check(repo({ ...files, "go.sum": `${files["go.sum"]}\n` }, "m"), env, ["--gitleaks", real, "--exceptions", exceptionFile([entry])]);
  assert.deepEqual(told(changed.out).sort(), want.sort(), changed.out);
});

test("run: the real gitleaks finds in one start all that a start for each file finds", (t) => {
  const real = realGitleaks(t);
  if (!real) return;
  const { bin, rows } = besideStdin(real);
  // Three commits that each write the same files, so the first two are read as patches: small ones, some
  // near a piece and some over it, a secret in about a third of them, and a keyword with no secret or a
  // bare commit id, which arms or needs one, in others.
  const hex = createHash("sha512").update("public-text beside").digest("hex").slice(0, 40);
  // The commit's number is in every line, so no line of a patch is one the head diff holds.
  const words = (c, n) => `commit ${c}, plain words and nothing else\n`.repeat(n);
  let planted = 0;
  const kinds = [
    (n) => (planted++, `token = "${madePat(n)}"\n`),
    () => `x := "${hex}"\n`,
    (n) => (planted++, keyBlock(`${letters(`k${n}`, 64)}\n${letters(`l${n}`, 64)}\n`)),
    () => "// github.com/sourcegraph/go-diff\n",
    () => "",
    () => "nothing\n\n",
  ];
  const commit = (c) => Object.fromEntries(Array.from({ length: 50 }, (_, i) => {
    const size = i < 44 ? i : i < 47 ? 2200 : 4000;
    return [`f${String(i).padStart(2, "0")}.txt`, `commit ${c} file ${i}\n${words(c, size)}${kinds[(i + c) % kinds.length](c * 100 + i)}${words(c, size >> 3)}`];
  }));
  const { code, out } = check(stacked([commit(1), commit(2), commit(3)]), {}, ["--gitleaks", bin]);
  assert.equal(code, 1, out);
  const all = rows();
  assert.equal(all.length, 1);
  assert.equal([...out.matchAll(/ is long, so gitleaks read it in 2 overlapping pieces$/gm)].length, 9, out);
  const [{ found, old, sizes, ms, oldMs }] = all;
  t.diagnostic(`${sizes.length} inputs of ${Math.min(...sizes)} to ${Math.max(...sizes)} bytes: ${Math.round(oldMs)} ms and ${old.length} findings in ${sizes.length} starts, ${Math.round(ms)} ms and ${found.length} findings in one`);
  assert.deepEqual(old.filter((f) => !found.includes(f)), [], "one start lost a finding");
  assert.deepEqual(found.filter((f) => !old.includes(f)), [], "one start found what a start for each did not");
  assert.equal(old.filter((f) => f.includes(canaryRule)).length, sizes.length);
  assert.equal(out.split("\n").filter((l) => /\(gitleaks rule (github-pat|private-key)\)/.test(l)).length, planted, out);
});

test("run: the real gitleaks finds nothing in check.mjs itself, which callers keep a copy of", (t) => {
  const bin = process.env.GITLEAKS;
  if (!bin) {
    assert.ok(!process.env.CI, "CI is set and GITLEAKS is not, so this test cannot run");
    t.diagnostic("GITLEAKS is not set, so the real gitleaks was not run");
    return;
  }
  const { code, out } = check(repo({ "check.mjs": readFileSync(join(here, "check.mjs"), "utf8") }, "m"), {}, ["--gitleaks", bin]);
  assert.equal(code, 0, out);
});

// A git hook sets GIT_DIR, and a test's git commands then act on that repository (git-env.mjs).
test("git-env: the GIT_* variables of a repository never reach a test's git steps", () => {
  const dir = mkdtempSync(join(tmpdir(), "public-text-victim-"));
  const git = (...a) => execFileSync("git", ["-C", dir, "-c", "user.name=t", "-c", "user.email=t@example.com", "-c", "commit.gpgsign=false", ...a], { encoding: "utf8" });
  git("init", "-q");
  git("commit", "-q", "--allow-empty", "-m", "victim");
  const gitDir = join(dir, ".git");
  const index = join(gitDir, "index");
  const state = () => [readFileSync(join(gitDir, "config"), "utf8"), git("for-each-ref"), existsSync(index) ? readFileSync(index, "base64") : ""];
  const before = state();
  const env = { ...process.env, GIT_DIR: gitDir, GIT_WORK_TREE: dir, GIT_INDEX_FILE: index };
  delete env.NODE_TEST_CONTEXT;
  const child = spawnSync(process.execPath, ["--test", "--test-name-pattern=a file git calls binary", fileURLToPath(import.meta.url)], { encoding: "utf8", env });
  assert.deepEqual(state(), before);
  assert.equal(child.status, 0, child.stdout + child.stderr);
  assert.match(child.stdout, /a file git calls binary/, "the child ran no test");
  rmSync(dir, { recursive: true, force: true });
});
