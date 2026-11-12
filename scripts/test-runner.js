// Headless core tests. Exits non-zero if any test fails; prints a success line only
// after every assertion has actually run.
const { execFile, execFileSync, execSync } = require("child_process");
const fs = require("fs");
const path = require("path");

const root = path.resolve(__dirname, "..");
const results = [];
const runnerStarted = Date.now();

// The kid hold and the grown-up hold (issue #7, slice 1) that PoolEvaluator.bs calls under a policy.
const holdCoreFiles = [
  "KotlinText",
  "RatingFacts",
  "AnimatedFamilySignal",
  "KidHold",
  "GrownUpHold",
  "PoolPolicy",
];

function record(name, ok, detail) {
  results.push({ name, ok });
  console.log(`${ok ? "PASS" : "FAIL"} ${name}${ok ? "" : `: ${detail}`}`);
}

// 1. Compile src/ to out/.
execSync("npx bsc", { cwd: root, stdio: "inherit" });

// 2. CoreVersion(), run headlessly with @rokucommunity/brs against the compiled file.
try {
  const compiled = path.join(
    root,
    "out",
    ".roku-deploy-staging",
    "source",
    "core",
    "Version.brs",
  );
  const out = execFileSync(
    path.join(root, "node_modules", ".bin", "brs"),
    [compiled, path.join(root, "tests", "core.test.brs")],
    { cwd: root, encoding: "utf-8" },
  );
  record(
    "CoreVersion",
    out.includes("PASS CoreVersion") && !out.includes("FAIL"),
    out.trim(),
  );
} catch (e) {
  record("CoreVersion", false, e.message);
}

// 3. The 64-bit primitives, run headlessly against the golden vectors. The vector data is generated into out/ for
// this run only (scripts/gen-vectors.js); the runner cannot read files itself.
try {
  const { generate, vectorCheckCount } = require("./gen-vectors");
  const staging = path.join(
    root,
    "out",
    ".roku-deploy-staging",
    "source",
    "core",
  );
  const generated = path.join(root, "out", "tests", "vectors.generated.brs");
  fs.mkdirSync(path.dirname(generated), { recursive: true });
  fs.writeFileSync(generated, generate());
  const files = [
    "U64.brs",
    "Primitives.brs",
    "U64Decimal.brs",
    "CanonicalId.brs",
    "Seeds.brs",
    "Epochs.brs",
  ].map((f) => path.join(staging, f));
  const out = execFileSync(
    path.join(root, "node_modules", ".bin", "brs"),
    [...files, generated, path.join(root, "tests", "primitives.test.brs")],
    { cwd: root, encoding: "utf-8" },
  );
  const done = /DONE\s+(\d+) checks, (\d+) failed/.exec(out);
  // The test checks for itself that every vector ran; here a clean DONE line, with no FAIL line, is required.
  const ran = done !== null ? Number(done[1]) : 0;
  const ok =
    done !== null &&
    Number(done[2]) === 0 &&
    ran > vectorCheckCount() &&
    !out.includes("FAIL");
  record(
    "primitives vectors",
    ok,
    ok ? "" : `ran ${ran}: ${out.trim().slice(0, 2000)}`,
  );
} catch (e) {
  record("primitives vectors", false, e.message);
}

// 4. The strict JSON reader, run headlessly. The test prints one FAIL line per failed check and a DONE line.
try {
  const staging = path.join(
    root,
    "out",
    ".roku-deploy-staging",
    "source",
    "core",
  );
  const out = execFileSync(
    path.join(root, "node_modules", ".bin", "brs"),
    [
      path.join(staging, "StrictJson.brs"),
      path.join(root, "tests", "strictjson.test.brs"),
    ],
    { cwd: root, encoding: "utf-8" },
  );
  const done = /DONE\s+(\d+) checks,\s+(\d+) failed/.exec(out);
  const ran = done !== null ? Number(done[1]) : 0;
  const ok =
    done !== null &&
    Number(done[2]) === 0 &&
    ran >= 60 &&
    !out.includes("FAIL");
  record(
    "strict json",
    ok,
    ok ? "" : `ran ${ran}: ${out.trim().slice(0, 2000)}`,
  );
} catch (e) {
  record("strict json", false, e.message);
}

// 4b. The byte reader. The cases of strictjson.test.brs are run through it (text to UTF-8 bytes), then its own raw-byte
// cases. The interpreter's roByteArray indexing is O(n) where a Roku's is O(1), so the large and timing cases of the
// text test are left out here (they are measured on a device).
try {
  const staging = path.join(
    root,
    "out",
    ".roku-deploy-staging",
    "source",
    "core",
  );
  const helpers = path.join(root, "tests", "strictjsonbytes.helpers.brs");
  const drop = [
    "edge = ",
    "exactly the size limit",
    "nothing but escapes past the piece cap",
    "ok20000",
    "exactly the value cap",
    "over = ",
    "one over the value cap",
    "one over the size limit",
  ];
  const text = fs
    .readFileSync(path.join(root, "tests", "strictjson.test.brs"), "utf-8")
    .split("\n")
    .filter(
      (line) =>
        !line.trim().startsWith("timed(") &&
        !drop.some((d) => line.includes(d)),
    )
    .join("\n")
    .split("StrictJsonParse(")
    .join("ParseViaBytes(");
  const generated = path.join(
    root,
    "out",
    "tests",
    "strictjson.bytes.generated.brs",
  );
  fs.mkdirSync(path.dirname(generated), { recursive: true });
  fs.writeFileSync(generated, text);
  for (const [label, file, minimum] of [
    ["strict json bytes (text cases)", generated, 100],
    [
      "strict json bytes (raw bytes)",
      path.join(root, "tests", "strictjsonbytes.test.brs"),
      90,
    ],
  ]) {
    const out = execFileSync(
      path.join(root, "node_modules", ".bin", "brs"),
      [
        path.join(staging, "StrictJson.brs"),
        path.join(staging, "StrictJsonBytes.brs"),
        helpers,
        file,
      ],
      { cwd: root, encoding: "utf-8" },
    );
    const done = /DONE\s+(\d+) checks,\s+(\d+) failed/.exec(out);
    const ran = done !== null ? Number(done[1]) : 0;
    const ok =
      done !== null &&
      Number(done[2]) === 0 &&
      ran >= minimum &&
      !out.includes("FAIL");
    record(label, ok, ok ? "" : `ran ${ran}: ${out.trim().slice(0, 2000)}`);
  }
} catch (e) {
  record("strict json bytes", false, e.message);
}

// 4c. The rules vocabulary: names, limits and checks, run headlessly.
try {
  const staging = path.join(
    root,
    "out",
    ".roku-deploy-staging",
    "source",
    "core",
  );
  const out = execFileSync(
    path.join(root, "node_modules", ".bin", "brs"),
    [
      path.join(staging, "RulesVocabulary.brs"),
      path.join(root, "tests", "vocabulary.test.brs"),
    ],
    { cwd: root, encoding: "utf-8" },
  );
  const done = /DONE\s+(\d+) checks,\s+(\d+) failed/.exec(out);
  const ran = done !== null ? Number(done[1]) : 0;
  const ok =
    done !== null &&
    Number(done[2]) === 0 &&
    ran >= 90 &&
    !out.includes("FAIL");
  record(
    "rules vocabulary",
    ok,
    ok ? "" : `ran ${ran}: ${out.trim().slice(0, 2000)}`,
  );
} catch (e) {
  record("rules vocabulary", false, e.message);
}

// 4d. The name fold and studio-name cleaning, run headlessly (it uses StrictJsonJoin from the strict JSON reader).
try {
  const staging = path.join(
    root,
    "out",
    ".roku-deploy-staging",
    "source",
    "core",
  );
  const out = execFileSync(
    path.join(root, "node_modules", ".bin", "brs"),
    [
      path.join(staging, "StrictJson.brs"),
      path.join(staging, "NameFold.brs"),
      path.join(root, "tests", "namefold.test.brs"),
    ],
    { cwd: root, encoding: "utf-8" },
  );
  const done = /DONE\s+(\d+) checks,\s+(\d+) failed/.exec(out);
  const ran = done !== null ? Number(done[1]) : 0;
  const ok =
    done !== null &&
    Number(done[2]) === 0 &&
    ran >= 130 &&
    !out.includes("FAIL");
  record("name fold", ok, ok ? "" : `ran ${ran}: ${out.trim().slice(0, 2000)}`);
} catch (e) {
  record("name fold", false, e.message);
}

// 4e. The rules field helpers, run headlessly against values made by the strict JSON reader.
try {
  const staging = path.join(
    root,
    "out",
    ".roku-deploy-staging",
    "source",
    "core",
  );
  const out = execFileSync(
    path.join(root, "node_modules", ".bin", "brs"),
    [
      path.join(staging, "StrictJson.brs"),
      path.join(staging, "RulesVocabulary.brs"),
      path.join(staging, "RulesFields.brs"),
      path.join(root, "tests", "rulesfields.test.brs"),
    ],
    { cwd: root, encoding: "utf-8" },
  );
  const done = /DONE\s+(\d+) checks,\s+(\d+) failed/.exec(out);
  const ran = done !== null ? Number(done[1]) : 0;
  const ok =
    done !== null &&
    Number(done[2]) === 0 &&
    ran >= 90 &&
    !out.includes("FAIL");
  record(
    "rules fields",
    ok,
    ok ? "" : `ran ${ran}: ${out.trim().slice(0, 2000)}`,
  );
} catch (e) {
  record("rules fields", false, e.message);
}

// 4f. The timing decoder, run headlessly against values made by the strict JSON reader.
try {
  const staging = path.join(
    root,
    "out",
    ".roku-deploy-staging",
    "source",
    "core",
  );
  const out = execFileSync(
    path.join(root, "node_modules", ".bin", "brs"),
    [
      path.join(staging, "StrictJson.brs"),
      path.join(staging, "RulesVocabulary.brs"),
      path.join(staging, "RulesFields.brs"),
      path.join(staging, "RulesTiming.brs"),
      path.join(root, "tests", "rulestiming.test.brs"),
    ],
    { cwd: root, encoding: "utf-8" },
  );
  const done = /DONE\s+(\d+) checks,\s+(\d+) failed/.exec(out);
  const ran = done !== null ? Number(done[1]) : 0;
  const ok =
    done !== null &&
    Number(done[2]) === 0 &&
    ran >= 200 &&
    !out.includes("FAIL");
  record(
    "rules timing",
    ok,
    ok ? "" : `ran ${ran}: ${out.trim().slice(0, 2000)}`,
  );
} catch (e) {
  record("rules timing", false, e.message);
}

// 4g. The source decoder, run headlessly against values made by the strict JSON reader.
try {
  const staging = path.join(
    root,
    "out",
    ".roku-deploy-staging",
    "source",
    "core",
  );
  const out = execFileSync(
    path.join(root, "node_modules", ".bin", "brs"),
    [
      path.join(staging, "StrictJson.brs"),
      path.join(staging, "CanonicalId.brs"),
      path.join(staging, "RulesVocabulary.brs"),
      path.join(staging, "RulesFields.brs"),
      path.join(staging, "RulesSources.brs"),
      path.join(root, "tests", "rulessources.test.brs"),
    ],
    { cwd: root, encoding: "utf-8" },
  );
  const done = /DONE\s+(\d+) checks,\s+(\d+) failed/.exec(out);
  const ran = done !== null ? Number(done[1]) : 0;
  const ok =
    done !== null &&
    Number(done[2]) === 0 &&
    ran >= 175 &&
    !out.includes("FAIL");
  record(
    "rules sources",
    ok,
    ok ? "" : `ran ${ran}: ${out.trim().slice(0, 2000)}`,
  );
} catch (e) {
  record("rules sources", false, e.message);
}

// 4h. The filters decoder, run headlessly against values made by the strict JSON reader.
try {
  const staging = path.join(
    root,
    "out",
    ".roku-deploy-staging",
    "source",
    "core",
  );
  const out = execFileSync(
    path.join(root, "node_modules", ".bin", "brs"),
    [
      path.join(staging, "StrictJson.brs"),
      path.join(staging, "RulesVocabulary.brs"),
      path.join(staging, "RulesFields.brs"),
      path.join(staging, "RulesSources.brs"),
      path.join(staging, "RulesFilters.brs"),
      path.join(root, "tests", "rulesfilters.test.brs"),
    ],
    { cwd: root, encoding: "utf-8" },
  );
  const done = /DONE\s+(\d+) checks,\s+(\d+) failed/.exec(out);
  const ran = done !== null ? Number(done[1]) : 0;
  const ok =
    done !== null &&
    Number(done[2]) === 0 &&
    ran >= 180 &&
    !out.includes("FAIL");
  record(
    "rules filters",
    ok,
    ok ? "" : `ran ${ran}: ${out.trim().slice(0, 2000)}`,
  );
} catch (e) {
  record("rules filters", false, e.message);
}

// 4i. The ordering and filler decoders, run headlessly against values made by the strict JSON reader.
try {
  const staging = path.join(
    root,
    "out",
    ".roku-deploy-staging",
    "source",
    "core",
  );
  const out = execFileSync(
    path.join(root, "node_modules", ".bin", "brs"),
    [
      path.join(staging, "StrictJson.brs"),
      path.join(staging, "CanonicalId.brs"),
      path.join(staging, "RulesVocabulary.brs"),
      path.join(staging, "RulesFields.brs"),
      path.join(staging, "RulesSources.brs"),
      path.join(staging, "RulesOrdering.brs"),
      path.join(root, "tests", "rulesordering.test.brs"),
    ],
    { cwd: root, encoding: "utf-8" },
  );
  const done = /DONE\s+(\d+) checks,\s+(\d+) failed/.exec(out);
  const ran = done !== null ? Number(done[1]) : 0;
  const ok =
    done !== null &&
    Number(done[2]) === 0 &&
    ran >= 192 &&
    !out.includes("FAIL");
  record(
    "rules ordering",
    ok,
    ok ? "" : `ran ${ran}: ${out.trim().slice(0, 2000)}`,
  );
} catch (e) {
  record("rules ordering", false, e.message);
}

// 4j. The top-level rules decoder, run headlessly against documents made by the strict JSON reader.
try {
  const staging = path.join(
    root,
    "out",
    ".roku-deploy-staging",
    "source",
    "core",
  );
  const out = execFileSync(
    path.join(root, "node_modules", ".bin", "brs"),
    [
      ...[
        "StrictJson",
        "CanonicalId",
        "U64",
        "Primitives",
        "U64Decimal",
        "Seeds",
        "RulesVocabulary",
        "RulesFields",
        "RulesSources",
        "RulesFilters",
        "RulesTiming",
        "RulesOrdering",
        "RulesDecode",
      ].map((name) => path.join(staging, `${name}.brs`)),
      path.join(root, "tests", "rulesdecode.test.brs"),
    ],
    { cwd: root, encoding: "utf-8" },
  );
  const done = /DONE\s+(\d+) checks,\s+(\d+) failed/.exec(out);
  const ran = done !== null ? Number(done[1]) : 0;
  const ok =
    done !== null &&
    Number(done[2]) === 0 &&
    ran >= 295 &&
    !out.includes("FAIL");
  record(
    "rules decode",
    ok,
    ok ? "" : `ran ${ran}: ${out.trim().slice(0, 2000)}`,
  );
} catch (e) {
  record("rules decode", false, e.message);
}

// 4k. The rules reader against every published example file, read from the reference checkout as bytes and compared
// with the reference reader's verdicts (tests/exampleResults.js).
try {
  const { generateExamples } = require("./gen-vectors");
  const staging = path.join(
    root,
    "out",
    ".roku-deploy-staging",
    "source",
    "core",
  );
  const generated = path.join(root, "out", "tests", "examples.generated.brs");
  fs.mkdirSync(path.dirname(generated), { recursive: true });
  const examples = generateExamples();
  fs.writeFileSync(generated, examples.text);
  const out = execFileSync(
    path.join(root, "node_modules", ".bin", "brs"),
    [
      ...[
        "StrictJson",
        "StrictJsonBytes",
        "CanonicalId",
        "U64",
        "Primitives",
        "U64Decimal",
        "Seeds",
        "RulesVocabulary",
        "RulesFields",
        "RulesSources",
        "RulesFilters",
        "RulesTiming",
        "RulesOrdering",
        "RulesDecode",
        "RulesReader",
      ].map((name) => path.join(staging, `${name}.brs`)),
      generated,
      path.join(root, "tests", "examples.test.brs"),
    ],
    { cwd: root, encoding: "utf-8" },
  );
  const done = /DONE\s+(\d+) checks,\s+(\d+) failed/.exec(out);
  const ran = done !== null ? Number(done[1]) : 0;
  const ok =
    done !== null &&
    Number(done[2]) === 0 &&
    ran === examples.count &&
    ran >= 70 &&
    !out.includes("FAIL");
  record(
    "rules reader examples",
    ok,
    ok ? "" : `ran ${ran}: ${out.trim().slice(0, 2000)}`,
  );
} catch (e) {
  record("rules reader examples", false, e.message);
}

// 4l. The rules reader's version gate and classification, run headlessly.
try {
  const staging = path.join(
    root,
    "out",
    ".roku-deploy-staging",
    "source",
    "core",
  );
  const out = execFileSync(
    path.join(root, "node_modules", ".bin", "brs"),
    [
      ...[
        "StrictJson",
        "StrictJsonBytes",
        "CanonicalId",
        "U64",
        "Primitives",
        "U64Decimal",
        "Seeds",
        "RulesVocabulary",
        "RulesFields",
        "RulesSources",
        "RulesFilters",
        "RulesTiming",
        "RulesOrdering",
        "RulesDecode",
        "RulesReader",
      ].map((name) => path.join(staging, `${name}.brs`)),
      path.join(root, "tests", "rulesreader.test.brs"),
    ],
    { cwd: root, encoding: "utf-8" },
  );
  const done = /DONE\s+(\d+) checks,\s+(\d+) failed/.exec(out);
  const ran = done !== null ? Number(done[1]) : 0;
  const ok =
    done !== null &&
    Number(done[2]) === 0 &&
    ran >= 45 &&
    !out.includes("FAIL");
  record(
    "rules reader",
    ok,
    ok ? "" : `ran ${ran}: ${out.trim().slice(0, 2000)}`,
  );
} catch (e) {
  record("rules reader", false, e.message);
}

// 4m. The channel pool (issue #5), run headlessly: the pool vectors (pool.json, pool-v2.json, pool-v3.json), generated from the
// reference files at test time, then the hand-written fail-closed case ("Verify your client" item 16).
try {
  const { generatePool } = require("./gen-vectors");
  const staging = path.join(
    root,
    "out",
    ".roku-deploy-staging",
    "source",
    "core",
  );
  const generated = path.join(root, "out", "tests", "pool.generated.brs");
  fs.mkdirSync(path.dirname(generated), { recursive: true });
  const pool = generatePool();
  fs.writeFileSync(generated, pool.text);
  const files = [
    "StrictJson",
    "StrictJsonBytes",
    "CanonicalId",
    "U64",
    "Primitives",
    "U64Decimal",
    "Seeds",
    "Epochs",
    "NameFold",
    "Rating",
    "RulesVocabulary",
    "RulesFields",
    "RulesSources",
    "RulesFilters",
    "RulesTiming",
    "RulesOrdering",
    "RulesDecode",
    "RulesReader",
    "RuleSnapshot",
    "NameMatch",
    "SourceMatcher",
    "ItemFilters",
    "CeilingCheck",
    ...holdCoreFiles,
    "PoolEvaluator",
    "GroupCollections",
    "EpochPool",
  ].map((name) => path.join(staging, `${name}.brs`));
  const out = execFileSync(
    path.join(root, "node_modules", ".bin", "brs"),
    [
      ...files,
      generated,
      path.join(root, "tests", "pool.helpers.brs"),
      path.join(root, "tests", "pool.test.brs"),
    ],
    { cwd: root, encoding: "utf-8" },
  );
  const done = /DONE\s+(\d+) checks,\s+(\d+) failed/.exec(out);
  const ran = done !== null ? Number(done[1]) : 0;
  const ok =
    done !== null &&
    Number(done[2]) === 0 &&
    ran > pool.count &&
    !out.includes("FAIL");
  record(
    "pool vectors",
    ok,
    ok ? "" : `ran ${ran}: ${out.trim().slice(0, 2000)}`,
  );
} catch (e) {
  record("pool vectors", false, e.message);
}

// 4n. The pool of an epoch (grace hours, minimum runtime and the runtime filter), run headlessly.
try {
  const staging = path.join(
    root,
    "out",
    ".roku-deploy-staging",
    "source",
    "core",
  );
  const files = [
    "StrictJson",
    "StrictJsonBytes",
    "CanonicalId",
    "U64",
    "Primitives",
    "U64Decimal",
    "Seeds",
    "Epochs",
    "NameFold",
    "Rating",
    "RulesVocabulary",
    "RulesFields",
    "RulesSources",
    "RulesFilters",
    "RulesTiming",
    "RulesOrdering",
    "RulesDecode",
    "RulesReader",
    "RuleSnapshot",
    "NameMatch",
    "SourceMatcher",
    "ItemFilters",
    "CeilingCheck",
    ...holdCoreFiles,
    "PoolEvaluator",
    "GroupCollections",
    "EpochPool",
  ].map((name) => path.join(staging, `${name}.brs`));
  const out = execFileSync(
    path.join(root, "node_modules", ".bin", "brs"),
    [
      ...files,
      path.join(root, "tests", "pool.helpers.brs"),
      path.join(root, "tests", "epochpool.test.brs"),
    ],
    { cwd: root, encoding: "utf-8" },
  );
  const done = /DONE\s+(\d+) checks,\s+(\d+) failed/.exec(out);
  const ran = done !== null ? Number(done[1]) : 0;
  const ok =
    done !== null &&
    Number(done[2]) === 0 &&
    ran >= 35 &&
    !out.includes("FAIL");
  record(
    "epoch pool",
    ok,
    ok ? "" : `ran ${ran}: ${out.trim().slice(0, 2000)}`,
  );
} catch (e) {
  record("epoch pool", false, e.message);
}

// 4n2. The kid hold and the grown-up hold (issue #7, slice 1), run headlessly: the reference's KidHoldTest (41),
// PoolEvaluatorGrownUpHoldTest (10) and the policy cases of PoolEvaluatorTest (13), Vega's animated-family no-break-space cases
// (4 tests), then this port's own fail-closed cases. The reference's lists and version names are read from its Kotlin
// (gen-vectors.js, generateKidHold) and compared with the port's. Every test is counted: the number of each group is asserted.
try {
  const { generateKidHold } = require("./gen-vectors");
  const staging = path.join(
    root,
    "out",
    ".roku-deploy-staging",
    "source",
    "core",
  );
  const hold = generateKidHold();
  // The version names must be the reference's, exactly (CONVENTIONS.md): a reference that moved fails here before the test runs.
  if (hold.facts.kidVersion !== "kid-hold-3")
    throw new Error(`reference kid hold is ${hold.facts.kidVersion}`);
  if (hold.facts.grownVersion !== "grown-up-hold-2")
    throw new Error(`reference grown-up hold is ${hold.facts.grownVersion}`);
  const generated = path.join(root, "out", "tests", "kidhold.generated.brs");
  fs.mkdirSync(path.dirname(generated), { recursive: true });
  fs.writeFileSync(generated, hold.text);
  const files = [
    "StrictJson",
    "StrictJsonBytes",
    "CanonicalId",
    "U64",
    "Primitives",
    "U64Decimal",
    "Seeds",
    "Epochs",
    "NameFold",
    "Rating",
    "RulesVocabulary",
    "RulesFields",
    "RulesSources",
    "RulesFilters",
    "RulesTiming",
    "RulesOrdering",
    "RulesDecode",
    "RulesReader",
    "RuleSnapshot",
    "NameMatch",
    "SourceMatcher",
    "ItemFilters",
    "CeilingCheck",
    ...holdCoreFiles,
    "PoolEvaluator",
  ].map((name) => path.join(staging, `${name}.brs`));
  const started = Date.now();
  const out = execFileSync(
    path.join(root, "node_modules", ".bin", "brs"),
    [
      ...files,
      generated,
      path.join(root, "tests", "pool.helpers.brs"),
      path.join(root, "tests", "kidhold.test.brs"),
    ],
    { cwd: root, encoding: "utf-8", maxBuffer: 64 * 1024 * 1024 },
  );
  const done = /DONE\s+(\d+) checks,\s+(\d+) failed/.exec(out);
  const ran = done !== null ? Number(done[1]) : 0;
  const tests = {};
  for (const [, group, n] of out.matchAll(/^TESTS (\S+) (\d+)$/gm))
    tests[group] = Number(n);
  const expected = {
    KidHoldTest: 41,
    PoolEvaluatorGrownUpHoldTest: 10,
    PoolEvaluatorTest: 13,
    AnimatedFamilySignalTest: 4,
    Port: 13,
  };
  const counted = Object.entries(expected).every(
    ([group, n]) => tests[group] === n,
  );
  const ok =
    done !== null &&
    Number(done[2]) === 0 &&
    ran >= 580 &&
    counted &&
    hold.facts.genres.length === 8 &&
    hold.facts.studios.length === 59 &&
    !out.includes("FAIL");
  record(
    "kid hold and grown-up hold",
    ok,
    ok
      ? ""
      : `ran ${ran}, tests ${JSON.stringify(tests)}: ${out.trim().slice(0, 2000)}`,
  );
  console.log(
    `     kid hold: ${ran} checks, ${Object.entries(tests)
      .map(([group, n]) => `${group} ${n} tests`)
      .join(", ")} in ${((Date.now() - started) / 1000).toFixed(1)} s`,
  );
} catch (e) {
  record("kid hold and grown-up hold", false, e.message);
}

// 4n3. The lineup leaves, Recipe and Theme (issue #7, slice 2), run headlessly: LineupDefaults, TmdbGenres, HouseholdSources,
// Recipe (with Band and LeftoversRecipe), Theme (NameMatcher, anchors, themes) and CurationTables. Vega's lineupLeaves (10 tests),
// recipe (9) and the six of the reference's NameMatcherTest (7) that do not need LibraryNames, then this port's own cases. The
// reference's constants, lists, bands, `require` messages and curation tables are read from its Kotlin (gen-vectors.js,
// generateLineupLeaves) and compared with the port's. Every test is counted: the number of each group is asserted.
try {
  const { generateLineupLeaves } = require("./gen-vectors");
  const staging = path.join(
    root,
    "out",
    ".roku-deploy-staging",
    "source",
    "core",
  );
  const leaves = generateLineupLeaves();
  const generated = path.join(
    root,
    "out",
    "tests",
    "lineupleaves.generated.brs",
  );
  fs.mkdirSync(path.dirname(generated), { recursive: true });
  fs.writeFileSync(generated, leaves.text);
  const files = [
    "StrictJson",
    "StrictJsonBytes",
    "CanonicalId",
    "U64",
    "Primitives",
    "U64Decimal",
    "Seeds",
    "Epochs",
    "NameFold",
    "Rating",
    "RulesVocabulary",
    "RulesFields",
    "RulesSources",
    "RulesFilters",
    "RulesTiming",
    "RulesOrdering",
    "RulesDecode",
    "RulesReader",
    "RuleSnapshot",
    "LineupDefaults",
    "TmdbGenres",
    "Theme",
    "CurationTables",
    "HouseholdSources",
    "Recipe",
  ].map((name) => path.join(staging, `${name}.brs`));
  const out = execFileSync(
    path.join(root, "node_modules", ".bin", "brs"),
    [...files, generated, path.join(root, "tests", "lineupleaves.test.brs")],
    { cwd: root, encoding: "utf-8", maxBuffer: 64 * 1024 * 1024 },
  );
  const done = /DONE\s+(\d+) checks,\s+(\d+) failed/.exec(out);
  const ran = done !== null ? Number(done[1]) : 0;
  const tests = {};
  for (const [, group, n] of out.matchAll(/^TESTS (\S+) (\d+)$/gm))
    tests[group] = Number(n);
  const expected = {
    LineupLeaves: 10,
    RecipeTest: 9,
    NameMatcherTest: 6,
    Port: 12,
  };
  const counted =
    Object.keys(tests).length === Object.keys(expected).length &&
    Object.entries(expected).every(([group, n]) => tests[group] === n);
  const ok =
    done !== null &&
    Number(done[2]) === 0 &&
    ran >= 400 &&
    counted &&
    leaves.facts.genres.length === 27 &&
    leaves.facts.messages.length === 14 &&
    leaves.facts.animeStudios.length === 58 &&
    !out.includes("FAIL");
  record(
    "lineup leaves, recipe and theme",
    ok,
    ok
      ? ""
      : `ran ${ran}, tests ${JSON.stringify(tests)}: ${out.trim().slice(0, 2000)}`,
  );
  console.log(
    `     lineup leaves: ${ran} checks, ${Object.entries(tests)
      .map(([group, n]) => `${group} ${n} tests`)
      .join(", ")}`,
  );
} catch (e) {
  record("lineup leaves, recipe and theme", false, e.message);
}

// 4n4. The starter catalog (issue #7, slice 3). Its data (src/source/core/CatalogData.bs) is generated from the reference's Kotlin by
// scripts/gen-catalog.js; the first check is that the committed file is exactly what a fresh generation from the reference at
// REFERENCE_COMMIT gives (the generator also refuses a reference that is not at that commit, and a Kotlin it does not understand).
// Then the catalog is built headlessly (timed), held to the reference's frozen manifests (every recipe's fingerprint) and to the ported
// StarterCatalogTest (18), CatalogV3Test (17) and CatalogManifestTest (12), with this port's own cases. The reference's catalog 2,
// manifests, anchor and studio pins are read from its Kotlin at test time (gen-catalog.js, generateCatalogTests) and never committed.
try {
  const { checkCatalogData, generateCatalogTests } = require("./gen-catalog");
  const fresh = checkCatalogData();
  record(
    "catalog data is a fresh generation",
    fresh.same && fresh.recipes === 95,
    fresh.same
      ? `read ${fresh.recipes} recipes, expected 95`
      : "src/source/core/CatalogData.bs differs from node scripts/gen-catalog.js (run it and commit the result)",
  );
  const staging = path.join(
    root,
    "out",
    ".roku-deploy-staging",
    "source",
    "core",
  );
  const catalogTests = generateCatalogTests();
  const generated = path.join(root, "out", "tests", "catalog.generated.brs");
  fs.mkdirSync(path.dirname(generated), { recursive: true });
  fs.writeFileSync(generated, catalogTests.text);
  const files = [
    "StrictJson",
    "StrictJsonBytes",
    "CanonicalId",
    "U64",
    "Primitives",
    "U64Decimal",
    "Seeds",
    "Epochs",
    "NameFold",
    "Rating",
    "RulesVocabulary",
    "RulesFields",
    "RulesSources",
    "RulesFilters",
    "RulesTiming",
    "RulesOrdering",
    "RulesDecode",
    "RulesReader",
    "RuleSnapshot",
    "LineupDefaults",
    "TmdbGenres",
    "Theme",
    "CurationTables",
    "HouseholdSources",
    "Recipe",
    ...holdCoreFiles.slice(0, 4),
    "CatalogData",
    "StarterCatalog",
  ].map((name) => path.join(staging, `${name}.brs`));
  const out = execFileSync(
    path.join(root, "node_modules", ".bin", "brs"),
    [...files, generated, path.join(root, "tests", "catalog.test.brs")],
    { cwd: root, encoding: "utf-8", maxBuffer: 64 * 1024 * 1024 },
  );
  const done = /DONE\s+(\d+) checks,\s+(\d+) failed/.exec(out);
  const ran = done !== null ? Number(done[1]) : 0;
  const tests = {};
  for (const [, group, n] of out.matchAll(/^TESTS (\S+) (\d+)$/gm))
    tests[group] = Number(n);
  const expected = {
    StarterCatalogTest: 18,
    CatalogV3Test: 17,
    CatalogManifestTest: 12,
    Port: 10,
  };
  const counted =
    Object.keys(tests).length === Object.keys(expected).length &&
    Object.entries(expected).every(([group, n]) => tests[group] === n);
  const ok =
    done !== null &&
    Number(done[2]) === 0 &&
    ran >= 5000 &&
    counted &&
    catalogTests.facts.v2 === 95 &&
    catalogTests.facts.manifests.every((n) => n === 95) &&
    catalogTests.facts.anchorPins === 36 &&
    catalogTests.facts.studioPins === 4 &&
    !out.includes("FAIL");
  record(
    "starter catalog",
    ok,
    ok
      ? ""
      : `ran ${ran}, tests ${JSON.stringify(tests)}: ${out.trim().slice(0, 2000)}`,
  );
  console.log(
    `     starter catalog: ${ran} checks, ${Object.entries(tests)
      .map(([group, n]) => `${group} ${n} tests`)
      .join(", ")}`,
  );
  for (const [, line] of out.matchAll(/^TIMING (.*)$/gm))
    console.log(`     timing: ${line}`);
} catch (e) {
  record("starter catalog", false, e.message);
}

// 4o. The play orders (issue #6, part 1): the key-order vectors (key-order.json, key-order-v2.json, key-order-v3.json), generated
// from the reference files at test time, then the hand-written cases for "Verify your client" items 17 and 22.
try {
  const { generateKeyOrder } = require("./gen-vectors");
  const staging = path.join(
    root,
    "out",
    ".roku-deploy-staging",
    "source",
    "core",
  );
  const generated = path.join(root, "out", "tests", "keyorder.generated.brs");
  fs.mkdirSync(path.dirname(generated), { recursive: true });
  const keyOrder = generateKeyOrder();
  fs.writeFileSync(generated, keyOrder.text);
  const files = [
    "CanonicalId",
    "U64",
    "Primitives",
    "U64Decimal",
    "Seeds",
    "GroupRules",
    "Orderings",
    "Runs",
    "PlayOrders",
    "CuratedWalk",
  ].map((name) => path.join(staging, `${name}.brs`));
  const started = Date.now();
  const out = execFileSync(
    path.join(root, "node_modules", ".bin", "brs"),
    [...files, generated, path.join(root, "tests", "keyorder.test.brs")],
    { cwd: root, encoding: "utf-8", maxBuffer: 64 * 1024 * 1024 },
  );
  const done = /DONE\s+(\d+) checks,\s+(\d+) failed/.exec(out);
  const made = /GENERATED\s+(\d+)/.exec(out);
  const ran = done !== null ? Number(done[1]) : 0;
  // Every case counts toward an asserted total: the vector checks the test made must be exactly what the generator counted,
  // and the files must hold the numbers of cases the reference gives (52, 47 and 21).
  const ok =
    done !== null &&
    Number(done[2]) === 0 &&
    made !== null &&
    Number(made[1]) === keyOrder.count &&
    ran > keyOrder.count &&
    keyOrder.cases["key-order.json"] === 52 &&
    keyOrder.cases["key-order-v2.json"] === 47 &&
    keyOrder.cases["key-order-v3.json"] === 21 &&
    !out.includes("FAIL");
  record(
    "key order vectors",
    ok,
    ok ? "" : `ran ${ran}: ${out.trim().slice(0, 2000)}`,
  );
  console.log(
    `     key order: ${ran} checks (${keyOrder.count} from the vectors: ${Object.entries(
      keyOrder.cases,
    )
      .map(([f, n]) => `${f} ${n} cases`)
      .join(", ")}) in ${((Date.now() - started) / 1000).toFixed(1)} s`,
  );
} catch (e) {
  record("key order vectors", false, e.message);
}

// 4p. The whole days (issue #6, part 2): the lineup vectors (lineup.json, lineup-v2.json, lineup-v3.json), generated from the
// reference files at test time, then the named tests (worked examples 1 and 2, "Verify your client" items 14, 15, 21 and 22, the
// trim window, the tail of a day, the settings and item checks, the mapping from the pool).
const dayCoreFiles = [
  "CanonicalId",
  "U64",
  "Primitives",
  "U64Decimal",
  "Seeds",
  "Epochs",
  "NameFold",
  "Rating",
  "StrictJson",
  "StrictJsonBytes",
  "RulesVocabulary",
  "RulesFields",
  "RulesSources",
  "RulesFilters",
  "RulesTiming",
  "RulesOrdering",
  "RulesDecode",
  "RulesReader",
  "RuleSnapshot",
  "NameMatch",
  "SourceMatcher",
  "ItemFilters",
  "CeilingCheck",
  ...holdCoreFiles,
  "PoolEvaluator",
  "GroupCollections",
  "EpochPool",
  "GroupRules",
  "Orderings",
  "Runs",
  "PlayOrders",
  "CuratedWalk",
  "SchedSettings",
  "TrimWindow",
  "Timeline",
  "Day",
  "DayTail",
];
try {
  const { generateLineup } = require("./gen-vectors");
  const staging = path.join(
    root,
    "out",
    ".roku-deploy-staging",
    "source",
    "core",
  );
  const generated = path.join(root, "out", "tests", "lineup.generated.brs");
  fs.mkdirSync(path.dirname(generated), { recursive: true });
  const lineup = generateLineup();
  fs.writeFileSync(generated, lineup.text);
  const files = dayCoreFiles.map((name) => path.join(staging, `${name}.brs`));
  const started = Date.now();
  const out = execFileSync(
    path.join(root, "node_modules", ".bin", "brs"),
    [...files, generated, path.join(root, "tests", "day.test.brs")],
    { cwd: root, encoding: "utf-8", maxBuffer: 64 * 1024 * 1024 },
  );
  const done = /DONE\s+(\d+) checks,\s+(\d+) failed/.exec(out);
  const made = /GENERATED\s+(\d+)/.exec(out);
  const ran = done !== null ? Number(done[1]) : 0;
  // Every case counts toward an asserted total: the vector checks the test made must be exactly what the generator counted,
  // and the files must hold the numbers of cases the reference gives (130, 41 and 32).
  const ok =
    done !== null &&
    Number(done[2]) === 0 &&
    made !== null &&
    Number(made[1]) === lineup.count &&
    ran > lineup.count &&
    lineup.cases["lineup.json"] === 130 &&
    lineup.cases["lineup-v2.json"] === 41 &&
    lineup.cases["lineup-v3.json"] === 32 &&
    !out.includes("FAIL");
  record(
    "lineup vectors",
    ok,
    ok ? "" : `ran ${ran}: ${out.trim().slice(0, 2000)}`,
  );
  console.log(
    `     lineup: ${ran} checks (${lineup.count} from the vectors: ${Object.entries(
      lineup.cases,
    )
      .map(([f, n]) => `${f} ${n} cases`)
      .join(", ")}) in ${((Date.now() - started) / 1000).toFixed(1)} s`,
  );
} catch (e) {
  record("lineup vectors", false, e.message);
}

// 4q. The time to build one whole day of a 10,000-item synthetic pool, run headlessly. The figure is the interpreter's, not a
// device's (a device-only check in docs/spikes/device-checklist.md); the test checks the day it built as well. The interpreter
// takes minutes for the hash-keyed modes (one Fnv1a64 and Splitmix64 per item or group), so each mode is a process of its own,
// started here and awaited after the other sections: no case is skipped, the modes only run side by side.
const timingModes = [
  { mode: "shuffle", caps: false },
  { mode: "shuffle", caps: true },
  { mode: "chronological", caps: false },
  { mode: "randomInOrder", caps: false },
  { mode: "rotation", caps: true },
  { mode: "inOrder", caps: false },
  { mode: "curated", caps: false },
];
const timingRuns = [];
// The 10,000-item run takes minutes per mode in the interpreter (and about 1 GB each), so it is opt-in: SB_DAY_TIMING=1.
// Without it every mode still builds and checks a day of a 1,000-item pool. The figure that matters is a device's.
const fullTiming = process.env.SB_DAY_TIMING === "1";
const timingSeries = fullTiming ? 300 : 30;
const timingFilms = fullTiming ? 1000 : 100;
const timingSize = timingSeries * 30 + timingFilms;
try {
  const staging = path.join(
    root,
    "out",
    ".roku-deploy-staging",
    "source",
    "core",
  );
  const files = [
    "CanonicalId",
    "U64",
    "Primitives",
    "U64Decimal",
    "Seeds",
    "Epochs",
    "RulesVocabulary",
    "EpochPool",
    "GroupRules",
    "Orderings",
    "Runs",
    "PlayOrders",
    "CuratedWalk",
    "SchedSettings",
    "TrimWindow",
    "Timeline",
    "Day",
  ].map((name) => path.join(staging, `${name}.brs`));
  for (const { mode, caps } of timingModes) {
    const label = caps ? `${mode} with caps` : mode;
    const generated = path.join(
      root,
      "out",
      "tests",
      `daytiming.${mode}${caps ? ".caps" : ""}.generated.brs`,
    );
    fs.mkdirSync(path.dirname(generated), { recursive: true });
    fs.writeFileSync(
      generated,
      `' Generated by scripts/test-runner.js. Do not edit; do not commit.\n` +
        `function TimingMode() as string\n    return "${mode}"\nend function\n` +
        `function TimingCaps() as boolean\n    return ${caps}\nend function\n` +
        `function TimingSeries() as integer\n    return ${timingSeries}\nend function\n` +
        `function TimingFilms() as integer\n    return ${timingFilms}\nend function\n` +
        `function TimingPoolSize() as integer\n    return ${timingSize}\nend function\n`,
    );
    const started = Date.now();
    timingRuns.push(
      new Promise((resolve) => {
        execFile(
          path.join(root, "node_modules", ".bin", "brs"),
          [...files, generated, path.join(root, "tests", "daytiming.test.brs")],
          { cwd: root, encoding: "utf-8", maxBuffer: 64 * 1024 * 1024 },
          (error, out) => {
            resolve({
              label,
              out: error ? `${out}\n${error.message}` : out,
              seconds: (Date.now() - started) / 1000,
            });
          },
        );
      }),
    );
  }
} catch (e) {
  record(`day timing (${timingSize} items)`, false, e.message);
}

// 5. The rating ladder against rating.json, run headlessly.
try {
  const { generateRating } = require("./gen-vectors");
  const staging = path.join(
    root,
    "out",
    ".roku-deploy-staging",
    "source",
    "core",
  );
  const generated = path.join(root, "out", "tests", "rating.generated.brs");
  fs.mkdirSync(path.dirname(generated), { recursive: true });
  fs.writeFileSync(generated, generateRating());
  const out = execFileSync(
    path.join(root, "node_modules", ".bin", "brs"),
    [
      path.join(staging, "Rating.brs"),
      generated,
      path.join(root, "tests", "rating.test.brs"),
    ],
    { cwd: root, encoding: "utf-8" },
  );
  const done = /DONE\s+(\d+) checks,\s+(\d+) failed/.exec(out);
  const ran = done !== null ? Number(done[1]) : 0;
  const ok =
    done !== null &&
    Number(done[2]) === 0 &&
    ran >= 150 &&
    !out.includes("FAIL");
  record(
    "rating vectors",
    ok,
    ok ? "" : `ran ${ran}: ${out.trim().slice(0, 2000)}`,
  );
} catch (e) {
  record("rating vectors", false, e.message);
}

// Collect the timing processes started in 4q.
Promise.all(timingRuns).then((runs) => {
  for (const { label, out, seconds } of runs) {
    const done = /DONE\s+(\d+) checks,\s+(\d+) failed/.exec(out);
    const ran = done !== null ? Number(done[1]) : 0;
    const timing = out.split("\n").find((line) => line.startsWith("TIMING"));
    const ok =
      done !== null &&
      Number(done[2]) === 0 &&
      ran >= 5 &&
      timing !== undefined &&
      !out.includes("FAIL");
    record(
      `day timing, ${timingSize} items: ${label}`,
      ok,
      ok ? "" : `ran ${ran}: ${out.trim().slice(0, 2000)}`,
    );
    console.log(
      `     ${timing ?? "no TIMING line"} (whole process ${seconds.toFixed(1)} s)`,
    );
  }
  const failed = results.filter((r) => !r.ok).length;
  console.log(`${results.length - failed} passed, ${failed} failed`);
  console.log(`total ${((Date.now() - runnerStarted) / 1000).toFixed(0)} s`);
  process.exit(failed === 0 ? 0 : 1);
});
