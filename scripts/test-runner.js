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
  "RatingMap",
  "RatingTablesData",
  "BoardRatings",
  "CountryRatingTables",
  "NoiseTidy",
  "ExplicitLabels",
  "AnimatedFamilySignal",
  "KidHold",
  "KidBumpList",
  "GrownUpHold",
  "PoolPolicy",
];

// Everything from the rules reader to the recipe resolver, for the programs of issue #7, slice 5 (the lineup model, the writer, the
// resolver and the catalog tests that resolve every recipe): the compiled files each of them loads, in dependency order.
const lineupCoreFiles = [
  "StrictJson",
  "StrictJsonBytes",
  "CanonicalId",
  "U64",
  "Primitives",
  "U64Decimal",
  "Seeds",
  "Epochs",
  "NameFold",
  "StudioFold2",
  "Rating",
  "RulesVocabulary",
  "RulesFields",
  "RulesSources",
  "RulesFilters",
  "RulesTiming",
  "RulesOrdering",
  "StudioFold2Gate",
  "RulesDecode",
  "SpreadDayEnd",
  "RulesReader",
  "RulesWriter",
  "RuleSnapshot",
  "NameMatch",
  "SourceMatcher",
  "ItemFilters",
  "CeilingCheck",
  ...holdCoreFiles,
  "PoolEvaluator",
  "Orderings",
  "EpochPool",
  "SchedSettings",
  "LineupDefaults",
  "TmdbGenres",
  "Theme",
  "CurationTables",
  "HouseholdSources",
  "Recipe",
  "CatalogData",
  "StarterCatalog",
  "Lineup",
  "LineupDay",
  "CollectionNames",
  "LibraryNames",
  "KidStatus",
  "Leftovers",
  "RecipeResolver",
];

function record(name, ok, detail) {
  results.push({ name, ok });
  console.log(`${ok ? "PASS" : "FAIL"} ${name}${ok ? "" : `: ${detail}`}`);
}

// Sections. Each section below is registered here by name and run later by the loop at the end of this file, so that CI can
// split them across shards (SB_SHARD_INDEX / SB_SHARD_TOTAL, see "Sharding"). The body of each section is unchanged.
const sections = [];
function section(name, run) {
  sections.push({ name, run });
}

// 2. CoreVersion(), run headlessly with @rokucommunity/brs against the compiled file.
section("2 CoreVersion", () => {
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
});

// 3. The 64-bit primitives, run headlessly against the golden vectors. The vector data is generated into out/ for
// this run only (scripts/gen-vectors.js); the runner cannot read files itself.
section("3 primitives vectors", () => {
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
      "RulesVocabulary.brs",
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
});

// 4. The strict JSON reader, run headlessly. The test prints one FAIL line per failed check and a DONE line.
section("4 strict json", () => {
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
});

// 4b. The byte reader. The cases of strictjson.test.brs are run through it (text to UTF-8 bytes), then its own raw-byte
// cases. The interpreter's roByteArray indexing is O(n) where a Roku's is O(1), so the large and timing cases of the
// text test are left out here (they are measured on a device).
section("4b strict json bytes", () => {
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
});

// 4c. The rules vocabulary: names, limits and checks, run headlessly.
section("4c rules vocabulary", () => {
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
      ran >= 75 &&
      !out.includes("FAIL");
    record(
      "rules vocabulary",
      ok,
      ok ? "" : `ran ${ran}: ${out.trim().slice(0, 2000)}`,
    );
  } catch (e) {
    record("rules vocabulary", false, e.message);
  }
});

// 4ex. The extras filter (ExtrasFilter.bs), with the cases of Fire's ExtrasFilterTest.kt.
section("4ex extras filter", () => {
  try {
    const out = execFileSync(
      path.join(root, "node_modules", ".bin", "brs"),
      [
        ...["StrictJson", "NameFold", "ExtrasFilter"].map((name) =>
          path.join(
            root,
            "out",
            ".roku-deploy-staging",
            "source",
            "core",
            `${name}.brs`,
          ),
        ),
        path.join(root, "tests", "extrasfilter.test.brs"),
      ],
      { cwd: root, encoding: "utf-8" },
    );
    const done = /DONE\s+(\d+) checks,\s+(\d+) failed/.exec(out);
    const ran = done !== null ? Number(done[1]) : 0;
    const ok = done !== null && Number(done[2]) === 0 && ran >= 40;
    record(
      "extras filter",
      ok,
      ok ? "" : `ran ${ran}: ${out.trim().slice(0, 2000)}`,
    );
  } catch (e) {
    record(
      "extras filter",
      false,
      `${e.stdout ?? ""}${e.message}`.slice(0, 2000),
    );
  }
});

// 4d. The name fold and studio-name cleaning, run headlessly (it uses StrictJsonJoin from the strict JSON reader).
section("4d name fold", () => {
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
    record(
      "name fold",
      ok,
      ok ? "" : `ran ${ran}: ${out.trim().slice(0, 2000)}`,
    );
  } catch (e) {
    record("name fold", false, e.message);
  }
});

// 4d2. Studio fold 2 (ADR-0026, "The sets" and "The pass"): the vectors of the reference's studio-fold-2.json, generated at
// test time (gen-vectors.js, generateStudioFold2), plus the reference's sets, then this port's own cases (the joiners, a lone
// surrogate half and the length cap). The test compares the port's tables with the reference's sets element for element, so a
// mistyped code point in either shows up here.
section("4d2 studio fold 2", () => {
  try {
    const { generateStudioFold2 } = require("./gen-vectors");
    const staging = path.join(
      root,
      "out",
      ".roku-deploy-staging",
      "source",
      "core",
    );
    const generated = path.join(
      root,
      "out",
      "tests",
      "studiofold2.generated.brs",
    );
    fs.mkdirSync(path.dirname(generated), { recursive: true });
    const fold2 = generateStudioFold2();
    fs.writeFileSync(generated, fold2.text);
    const out = execFileSync(
      path.join(root, "node_modules", ".bin", "brs"),
      [
        path.join(staging, "StrictJson.brs"),
        path.join(staging, "NameFold.brs"),
        path.join(staging, "StudioFold2.brs"),
        generated,
        path.join(root, "tests", "studiofold2.test.brs"),
      ],
      { cwd: root, encoding: "utf-8", maxBuffer: 64 * 1024 * 1024 },
    );
    const done = /DONE\s+(\d+) checks,\s+(\d+) failed/.exec(out);
    const ran = done !== null ? Number(done[1]) : 0;
    // Fold 1 is skipped on inputs with a character beyond U+FFFF (the interpreter holds it as two halves): 62 of the 325 at this pin, at most 70.
    const skipped = /^SKIPPED fold 1 (\d+)$/m.exec(out);
    const ok =
      done !== null &&
      Number(done[2]) === 0 &&
      fold2.count === 325 &&
      skipped !== null &&
      Number(skipped[1]) <= 70 &&
      ran + Number(skipped[1]) >= 4 * fold2.count + 10 &&
      !out.includes("FAIL");
    record(
      "studio fold 2",
      ok,
      ok ? "" : `ran ${ran}: ${out.trim().slice(0, 2000)}`,
    );
  } catch (e) {
    record("studio fold 2", false, e.message);
  }
});

// 4e. The rules field helpers, run headlessly against values made by the strict JSON reader.
section("4e rules fields", () => {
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
      ran >= 75 &&
      !out.includes("FAIL");
    record(
      "rules fields",
      ok,
      ok ? "" : `ran ${ran}: ${out.trim().slice(0, 2000)}`,
    );
  } catch (e) {
    record("rules fields", false, e.message);
  }
});

// 4f. The timing decoder, run headlessly against values made by the strict JSON reader.
section("4f rules timing", () => {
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
});

// 4g. The source decoder, run headlessly against values made by the strict JSON reader.
section("4g rules sources", () => {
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
});

// 4h. The filters decoder, run headlessly against values made by the strict JSON reader.
section("4h rules filters", () => {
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
});

// 4i. The ordering and filler decoders, run headlessly against values made by the strict JSON reader.
section("4i rules ordering", () => {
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
});

// 4j. The top-level rules decoder, run headlessly against documents made by the strict JSON reader.
section("4j rules decode", () => {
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
          "StudioFold2Gate",
          "RulesDecode",
          "SpreadDayEnd",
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
});

// 4k. The rules reader against every published example file, read from the reference checkout as bytes and compared
// with the reference reader's verdicts (tests/exampleResults.js).
section("4k rules reader examples", () => {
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
          "StudioFold2Gate",
          "RulesDecode",
          "SpreadDayEnd",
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
});

// 4l. The rules reader's version gate and classification, run headlessly.
section("4l rules reader", () => {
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
          "StudioFold2Gate",
          "RulesDecode",
          "SpreadDayEnd",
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
});

// 4m. The channel pool (issue #5), run headlessly: the pool vectors (pool.json, pool-v2.json, pool-v3.json), generated from the
// reference files at test time, then the hand-written fail-closed case ("Verify your client" item 16).
section("4m pool vectors", () => {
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
      "StudioFold2",
      "Rating",
      "RulesVocabulary",
      "RulesFields",
      "RulesSources",
      "RulesFilters",
      "RulesTiming",
      "RulesOrdering",
      "StudioFold2Gate",
      "RulesDecode",
      "SpreadDayEnd",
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
});

// 4m2. Format version 4, `writeVersion` and the upgrade behind the gate (ADR-0026, Versioning): the ported StudioFold2FormatTest
// (11 tests) and UpgradeV4VectorsTest (3), its cases read from the reference's upgrade-v4.json at test time (gen-vectors.js,
// generateUpgradeV4). The file list is the pool section's, plus RulesWriter (the write, the write version and the upgrade).
section("4m2 studio fold 2 format", () => {
  try {
    const { generateUpgradeV4 } = require("./gen-vectors");
    const staging = path.join(
      root,
      "out",
      ".roku-deploy-staging",
      "source",
      "core",
    );
    const generated = path.join(
      root,
      "out",
      "tests",
      "upgradev4.generated.brs",
    );
    fs.mkdirSync(path.dirname(generated), { recursive: true });
    const upgrade = generateUpgradeV4();
    fs.writeFileSync(generated, upgrade.text);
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
      "StudioFold2",
      "Rating",
      "RulesVocabulary",
      "RulesFields",
      "RulesSources",
      "RulesFilters",
      "RulesTiming",
      "RulesOrdering",
      "StudioFold2Gate",
      "RulesDecode",
      "SpreadDayEnd",
      "RulesReader",
      "RulesWriter",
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
        path.join(root, "tests", "studiofold2format.test.brs"),
      ],
      { cwd: root, encoding: "utf-8", maxBuffer: 64 * 1024 * 1024 },
    );
    const done = /DONE\s+(\d+) checks,\s+(\d+) failed/.exec(out);
    const ran = done !== null ? Number(done[1]) : 0;
    const tests = {};
    for (const [, group, n] of out.matchAll(/^TESTS (\S+) (\d+)$/gm))
      tests[group] = Number(n);
    const expected = { StudioFold2FormatTest: 16, UpgradeV4VectorsTest: 3 };
    const counted =
      Object.keys(tests).length === Object.keys(expected).length &&
      Object.entries(expected).every(([group, n]) => tests[group] === n);
    const ok =
      done !== null &&
      Number(done[2]) === 0 &&
      ran >= 20 &&
      counted &&
      upgrade.count >= 10 &&
      !out.includes("FAIL");
    record(
      "studio fold 2 format",
      ok,
      ok
        ? ""
        : `ran ${ran}, tests ${JSON.stringify(tests)}: ${out.trim().slice(0, 2000)}`,
    );
    console.log(
      `     studio fold 2 format: ${ran} checks, ${Object.entries(tests)
        .map(([group, n]) => `${group} ${n} tests`)
        .join(", ")}`,
    );
  } catch (e) {
    record(
      "studio fold 2 format",
      false,
      `${e.stdout ?? ""}${e.message}`.slice(0, 2000),
    );
  }
});

// 4m3. Studio matching by format version (ADR-0026): the ported StudioFold2MatchingTest (6). A file that says 3 matches studio
// sources, studio exclusions and the studios filter under fold 1, one that says 4 under fold 2, with the empty-key rule.
section("4m3 studio fold 2 matching", () => {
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
      "StudioFold2",
      "Rating",
      "RulesVocabulary",
      "RulesFields",
      "RulesSources",
      "RulesFilters",
      "RulesTiming",
      "RulesOrdering",
      "StudioFold2Gate",
      "RulesDecode",
      "SpreadDayEnd",
      "RulesReader",
      "RulesWriter",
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
        path.join(root, "tests", "studiofold2matching.test.brs"),
      ],
      { cwd: root, encoding: "utf-8", maxBuffer: 64 * 1024 * 1024 },
    );
    const done = /DONE\s+(\d+) checks,\s+(\d+) failed/.exec(out);
    const ran = done !== null ? Number(done[1]) : 0;
    const tests = {};
    for (const [, group, n] of out.matchAll(/^TESTS (\S+) (\d+)$/gm))
      tests[group] = Number(n);
    const expected = { StudioFold2MatchingTest: 6 };
    const counted =
      Object.keys(tests).length === Object.keys(expected).length &&
      Object.entries(expected).every(([group, n]) => tests[group] === n);
    const ok =
      done !== null &&
      Number(done[2]) === 0 &&
      ran >= 15 &&
      counted &&
      !out.includes("FAIL");
    record(
      "studio fold 2 matching",
      ok,
      ok
        ? ""
        : `ran ${ran}, tests ${JSON.stringify(tests)}: ${out.trim().slice(0, 2000)}`,
    );
    console.log(
      `     studio fold 2 matching: ${ran} checks, ${Object.entries(tests)
        .map(([group, n]) => `${group} ${n} tests`)
        .join(", ")}`,
    );
  } catch (e) {
    record(
      "studio fold 2 matching",
      false,
      `${e.stdout ?? ""}${e.message}`.slice(0, 2000),
    );
  }
});

// 4n. The pool of an epoch (grace hours, minimum runtime and the runtime filter), run headlessly.
section("4n epoch pool", () => {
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
      "StudioFold2",
      "Rating",
      "RulesVocabulary",
      "RulesFields",
      "RulesSources",
      "RulesFilters",
      "RulesTiming",
      "RulesOrdering",
      "StudioFold2Gate",
      "RulesDecode",
      "SpreadDayEnd",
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
});

// 4n2. The kid hold and the grown-up hold (issue #7, slice 1), run headlessly: the reference's KidHoldTest (48),
// PoolEvaluatorGrownUpHoldTest (11) and the policy cases of PoolEvaluatorTest (13), Vega's animated-family no-break-space cases
// (4 tests, read under kid-hold-5's absence rule), then this port's own fail-closed cases and the kid-hold-4.json and
// kid-hold-5.json vectors. The reference's lists and version names are read from its Kotlin (gen-vectors.js, generateKidHold),
// its vectors from the reference's vector files, and both are compared with the port's. Every test is counted: the number of each
// group is asserted.
section("4n2 kid hold and grown-up hold", () => {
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
    if (hold.facts.kidVersion !== "kid-hold-15")
      throw new Error(`reference kid hold is ${hold.facts.kidVersion}`);
    if (hold.facts.grownVersion !== "grown-up-hold-16")
      throw new Error(`reference grown-up hold is ${hold.facts.grownVersion}`);
    const generated = path.join(root, "out", "tests", "kidhold.generated.brs");
    fs.mkdirSync(path.dirname(generated), { recursive: true });
    fs.writeFileSync(generated, hold.text);
    const ceilings = path.join(
      path.dirname(generated),
      "ceilingrows.generated.brs",
    );
    fs.writeFileSync(
      ceilings,
      require("./gen-ratings").generateTierRows().text,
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
      "StudioFold2",
      "Rating",
      "RulesVocabulary",
      "RulesFields",
      "RulesSources",
      "RulesFilters",
      "RulesTiming",
      "RulesOrdering",
      "StudioFold2Gate",
      "RulesDecode",
      "SpreadDayEnd",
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
        ceilings,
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
      KidHoldTest: 48,
      PoolEvaluatorGrownUpHoldTest: 12,
      PoolEvaluatorTest: 13,
      AnimatedFamilySignalTest: 4,
      Port: 27,
      KidHold4Vectors: 1,
      KidHold5Vectors: 1,
      KidHold6Vectors: 1,
      KidHold7Test: 16,
      RatingMapTest: 2,
      ApprovedIsUnratedTest: 3,
    };
    const counted = Object.entries(expected).every(
      ([group, n]) => tests[group] === n,
    );
    const ok =
      done !== null &&
      Number(done[2]) === 0 &&
      ran >= 580 + 2 * 154 + hold.facts.hold5Count &&
      counted &&
      hold.facts.genres.length === 8 &&
      hold.facts.studios.length === 59 &&
      hold.facts.hold4Count === 154 &&
      hold.facts.hold5Sections === 6 &&
      hold.facts.hold5Count > 12 &&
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
});

// 4s. The library choice rules (Roku item 3, library selection, slice 1), run headlessly: LibraryDefaults.bs, the pure defaults and decisions ported from
// the Fire TV app's LibraryDefaultsTest (2) and LibrarySelection.change (6 decisions), then this port's own fail-closed cases. Every test is counted.
section("4s library choice rules", () => {
  try {
    const staging = path.join(
      root,
      "out",
      ".roku-deploy-staging",
      "source",
      "core",
    );
    const files = ["CanonicalId", "RulesVocabulary", "LibraryDefaults"].map(
      (name) => path.join(staging, `${name}.brs`),
    );
    const out = execFileSync(
      path.join(root, "node_modules", ".bin", "brs"),
      [...files, path.join(root, "tests", "libraries.test.brs")],
      { cwd: root, encoding: "utf-8" },
    );
    const done = /DONE\s+(\d+) checks,\s+(\d+) failed/.exec(out);
    const ran = done !== null ? Number(done[1]) : 0;
    const tests = {};
    for (const [, group, n] of out.matchAll(/^TESTS (\S+) (\d+)$/gm))
      tests[group] = Number(n);
    const expected = {
      LibraryDefaultsTest: 2,
      LibrarySelectionChange: 6,
      Port: 10,
    };
    const counted =
      Object.keys(tests).length === Object.keys(expected).length &&
      Object.entries(expected).every(([group, n]) => tests[group] === n);
    const ok =
      done !== null &&
      Number(done[2]) === 0 &&
      ran >= 60 &&
      counted &&
      !out.includes("FAIL");
    record(
      "library choice rules",
      ok,
      ok
        ? ""
        : `ran ${ran}, tests ${JSON.stringify(tests)}: ${out.trim().slice(0, 2000)}`,
    );
  } catch (e) {
    record("library choice rules", false, e.message);
  }
});

// 4n3. The lineup leaves, Recipe and Theme (issue #7, slice 2), run headlessly: LineupDefaults, TmdbGenres, HouseholdSources,
// Recipe (with Band and LeftoversRecipe), Theme (NameMatcher, anchors, themes) and CurationTables. Vega's lineupLeaves (10 tests),
// recipe (9) and the reference's NameMatcherTest (7), then this port's own cases. The
// reference's constants, lists, bands, `require` messages and curation tables are read from its Kotlin (gen-vectors.js,
// generateLineupLeaves) and compared with the port's. Every test is counted: the number of each group is asserted.
section("4n3 lineup leaves, recipe and theme", () => {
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
      "StudioFold2",
      "Rating",
      "RulesVocabulary",
      "RulesFields",
      "RulesSources",
      "RulesFilters",
      "RulesTiming",
      "RulesOrdering",
      "StudioFold2Gate",
      "RulesDecode",
      "SpreadDayEnd",
      "RulesReader",
      "RuleSnapshot",
      "LineupDefaults",
      "TmdbGenres",
      "Theme",
      "CurationTables",
      "HouseholdSources",
      "Recipe",
      // The library names (NameMatcherTest.aNullNameMatchesNoTitleAnchor) and the snapshot builder under them.
      "KotlinText",
      "RatingFacts",
      "RatingMap",
      "Orderings",
      "CollectionNames",
      "LibraryNames",
    ].map((name) => path.join(staging, `${name}.brs`));
    const out = execFileSync(
      path.join(root, "node_modules", ".bin", "brs"),
      [
        ...files,
        generated,
        path.join(root, "tests", "pool.helpers.brs"),
        path.join(root, "tests", "lineupleaves.test.brs"),
      ],
      { cwd: root, encoding: "utf-8", maxBuffer: 64 * 1024 * 1024 },
    );
    const done = /DONE\s+(\d+) checks,\s+(\d+) failed/.exec(out);
    const ran = done !== null ? Number(done[1]) : 0;
    const tests = {};
    for (const [, group, n] of out.matchAll(/^TESTS (\S+) (\d+)$/gm))
      tests[group] = Number(n);
    const expected = {
      LineupLeaves: 10,
      RecipeTest: 10,
      NameMatcherTest: 7,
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
      leaves.facts.messages.length === 16 &&
      leaves.facts.animeStudios.length === 62 &&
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
});

// 4n4. The starter catalog (issue #7, slice 3). Its data (src/source/core/CatalogData.bs) is generated from the reference's Kotlin by
// scripts/gen-catalog.js; the first check is that the committed file is exactly what a fresh generation from the reference at
// REFERENCE_COMMIT gives (the generator also refuses a reference that is not at that commit, and a Kotlin it does not understand).
// Then the catalog is built headlessly (timed), held to the reference's frozen manifests (every recipe's fingerprint) and to the ported
// StarterCatalogTest (18), CatalogV3Test (17) and CatalogManifestTest (13), with this port's own cases. The reference's catalog 2,
// manifests, anchor and studio pins are read from its Kotlin at test time (gen-catalog.js, generateCatalogTests) and never committed.
section("4n4 starter catalog", () => {
  try {
    const { checkCatalogData, generateCatalogTests } = require("./gen-catalog");
    const fresh = checkCatalogData();
    record(
      "catalog data is a fresh generation",
      fresh.same && fresh.recipes === 109,
      fresh.same
        ? `read ${fresh.recipes} recipes, expected 109`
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
    const files = lineupCoreFiles.map((name) =>
      path.join(staging, `${name}.brs`),
    );
    const out = execFileSync(
      path.join(root, "node_modules", ".bin", "brs"),
      [
        ...files,
        generated,
        path.join(root, "tests", "pool.helpers.brs"),
        path.join(root, "tests", "catalog.helpers.brs"),
        path.join(root, "tests", "catalog.test.brs"),
      ],
      { cwd: root, encoding: "utf-8", maxBuffer: 64 * 1024 * 1024 },
    );
    const done = /DONE\s+(\d+) checks,\s+(\d+) failed/.exec(out);
    const ran = done !== null ? Number(done[1]) : 0;
    const tests = {};
    for (const [, group, n] of out.matchAll(/^TESTS (\S+) (\d+)$/gm))
      tests[group] = Number(n);
    const expected = {
      StarterCatalogTest: 19,
      CatalogV3Test: 23,
      CatalogManifestTest: 20,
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
      catalogTests.facts.manifests.length === 32 &&
      catalogTests.facts.manifests.at(-1) === 109 &&
      catalogTests.facts.anchorPins === 36 &&
      catalogTests.facts.studioPins === 12 &&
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
});

// 4n5. The rules writer (issue #7, slice 5). RulesWriter.bs writes rules in the reference's one stable form; the check is that every
// published example file of the reference (outside the invalid directories: 34 files, read at test time by gen-vectors.js,
// generateWriterExamples) reads and then writes back to the same bytes, plus the ported RulesRoundTripTest (11) and SourceEntryTest (2)
// and this port's own cases. The one example the headless interpreter cannot read (100 supplementary-plane characters are 200 UTF-16 units
// there) is counted apart and listed in docs/spikes/device-checklist.md.
section("4n5 rules writer", () => {
  try {
    const { generateWriterExamples } = require("./gen-vectors");
    const overrides = require("../tests/exampleInterpreterOverrides.js");
    const staging = path.join(
      root,
      "out",
      ".roku-deploy-staging",
      "source",
      "core",
    );
    const examples = generateWriterExamples();
    const generated = path.join(root, "out", "tests", "writer.generated.brs");
    fs.mkdirSync(path.dirname(generated), { recursive: true });
    fs.writeFileSync(generated, examples.text);
    const files = [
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
      "StudioFold2Gate",
      "RulesDecode",
      "SpreadDayEnd",
      "RulesReader",
      "RulesWriter",
    ].map((name) => path.join(staging, `${name}.brs`));
    const out = execFileSync(
      path.join(root, "node_modules", ".bin", "brs"),
      [...files, generated, path.join(root, "tests", "ruleswriter.test.brs")],
      { cwd: root, encoding: "utf-8", maxBuffer: 64 * 1024 * 1024 },
    );
    const done = /DONE\s+(\d+) checks,\s+(\d+) failed/.exec(out);
    const ran = done !== null ? Number(done[1]) : 0;
    const tests = {};
    for (const [, group, n] of out.matchAll(/^TESTS (\S+) (\d+)$/gm))
      tests[group] = Number(n);
    const expected = { RulesRoundTripTest: 11, SourceEntryTest: 2, Port: 10 };
    const counted =
      Object.keys(tests).length === Object.keys(expected).length &&
      Object.entries(expected).every(([group, n]) => tests[group] === n);
    // Every example is either written back byte for byte or an interpreter case: none is skipped silently.
    const trip = /^ROUNDTRIP (\d+) (\d+)$/m.exec(out);
    const roundTripped = trip !== null ? Number(trip[1]) : -1;
    const skipped = trip !== null ? Number(trip[2]) : -1;
    const ok =
      done !== null &&
      Number(done[2]) === 0 &&
      ran >= 200 &&
      counted &&
      examples.count === 34 &&
      skipped === Object.keys(overrides).length &&
      roundTripped + skipped === examples.count &&
      !out.includes("FAIL");
    record(
      "rules writer",
      ok,
      ok
        ? ""
        : `ran ${ran}, tests ${JSON.stringify(tests)}, round trips ${roundTripped}, skipped ${skipped}: ${out.trim().slice(0, 2000)}`,
    );
    console.log(
      `     rules writer: ${ran} checks, ${roundTripped} of ${examples.count} example files written back byte for byte (${skipped} left to a device), ${Object.entries(
        tests,
      )
        .map(([group, n]) => `${group} ${n} tests`)
        .join(", ")}`,
    );
    for (const [, line] of out.matchAll(/^TIMING (.*)$/gm))
      console.log(`     timing: ${line}`);
  } catch (e) {
    record("rules writer", false, e.message);
  }
});

// 4n6. The lineup model, the library names, the kid status and the leftovers pool (issue #7, slice 5): the ported LineupTest (3),
// LineupDayTest (5), LibraryNamesTest (3), KidStatusTest (9) and LeftoversTest (11), then this port's own cases (the shape and the
// fail-closed behaviour BrightScript needs where Kotlin's types decide).
section("4n6 lineup model, kid status and leftovers", () => {
  try {
    const staging = path.join(
      root,
      "out",
      ".roku-deploy-staging",
      "source",
      "core",
    );
    const files = lineupCoreFiles.map((name) =>
      path.join(staging, `${name}.brs`),
    );
    const out = execFileSync(
      path.join(root, "node_modules", ".bin", "brs"),
      [
        ...files,
        path.join(root, "tests", "pool.helpers.brs"),
        path.join(root, "tests", "lineup.test.brs"),
      ],
      { cwd: root, encoding: "utf-8", maxBuffer: 64 * 1024 * 1024 },
    );
    const done = /DONE\s+(\d+) checks,\s+(\d+) failed/.exec(out);
    const ran = done !== null ? Number(done[1]) : 0;
    const tests = {};
    for (const [, group, n] of out.matchAll(/^TESTS (\S+) (\d+)$/gm))
      tests[group] = Number(n);
    const expected = {
      LineupTest: 3,
      LineupDayTest: 5,
      LibraryNamesTest: 3,
      KidStatusTest: 9,
      LeftoversTest: 15,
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
      !out.includes("FAIL");
    record(
      "lineup model, kid status and leftovers",
      ok,
      ok
        ? ""
        : `ran ${ran}, tests ${JSON.stringify(tests)}: ${out.trim().slice(0, 2000)}`,
    );
    console.log(
      `     lineup model: ${ran} checks, ${Object.entries(tests)
        .map(([group, n]) => `${group} ${n} tests`)
        .join(", ")}`,
    );
    for (const [, line] of out.matchAll(/^TIMING (.*)$/gm))
      console.log(`     timing: ${line}`);
  } catch (e) {
    record("lineup model, kid status and leftovers", false, e.message);
  }
});

// 4n6b. Catalog 32's bands, kid status, ceilings, floors and the explicitOnly pool policy (engine catch-up slice 3, unwired).
section("4n6b channel bounds", () => {
  try {
    const staging = path.join(
      root,
      "out",
      ".roku-deploy-staging",
      "source",
      "core",
    );
    const files = [...lineupCoreFiles, "ChannelBounds"].map((name) =>
      path.join(staging, `${name}.brs`),
    );
    const out = execFileSync(
      path.join(root, "node_modules", ".bin", "brs"),
      [
        ...files,
        path.join(root, "tests", "pool.helpers.brs"),
        path.join(root, "tests", "bounds.test.brs"),
      ],
      { cwd: root, encoding: "utf-8", maxBuffer: 64 * 1024 * 1024 },
    );
    const done = /DONE\s+(\d+) checks,\s+(\d+) failed/.exec(out);
    const ran = done !== null ? Number(done[1]) : 0;
    const ok =
      done !== null &&
      Number(done[2]) === 0 &&
      ran >= 70 &&
      !out.includes("FAIL");
    record("channel bounds", ok, ok ? "" : out.trim().slice(0, 2000));
    console.log(`     channel bounds: ${ran} checks`);
  } catch (e) {
    record("channel bounds", false, e.message);
  }
});

// 4n6c. Where an invented adult slice may air (Fire's ExplicitPoolTest.kt), through the shipped recipes and the leftovers pools; then its never-in-kids list.
section("4n6c explicit pool", () => {
  try {
    const staging = path.join(
      root,
      "out",
      ".roku-deploy-staging",
      "source",
      "core",
    );
    const files = fs
      .readdirSync(staging)
      .filter((name) => name.endsWith(".brs"))
      .map((name) => path.join(staging, name));
    const out = execFileSync(
      path.join(root, "node_modules", ".bin", "brs"),
      [
        ...files,
        path.join(root, "tests", "pool.helpers.brs"),
        path.join(root, "tests", "explicitpool.test.brs"),
      ],
      { cwd: root, encoding: "utf-8", maxBuffer: 64 * 1024 * 1024 },
    );
    const done = /DONE\s+(\d+) checks,\s+(\d+) failed/.exec(out);
    const ran = done !== null ? Number(done[1]) : 0;
    const ok =
      done !== null &&
      Number(done[2]) === 0 &&
      ran >= 500 &&
      !out.includes("FAIL");
    record("explicit pool", ok, ok ? "" : out.trim().slice(0, 4000));
    console.log(`     explicit pool: ${ran} checks`);
  } catch (e) {
    record("explicit pool", false, e.message);
  }
});

// 4n7. The recipe resolver (issue #7, slice 5): the ported RecipeResolverTest (9), against catalog 2 (read from the reference's Kotlin at
// test time, gen-catalog.js) and the shipped catalog, then this port's own cases. Its themed recipes are 4n8.
section("4n7 recipe resolver", () => {
  try {
    const { generateCatalogTests } = require("./gen-catalog");
    const staging = path.join(
      root,
      "out",
      ".roku-deploy-staging",
      "source",
      "core",
    );
    const catalogTests = generateCatalogTests();
    const generated = path.join(
      root,
      "out",
      "tests",
      "recipeResolver.generated.brs",
    );
    fs.mkdirSync(path.dirname(generated), { recursive: true });
    fs.writeFileSync(generated, catalogTests.text);
    const files = lineupCoreFiles.map((name) =>
      path.join(staging, `${name}.brs`),
    );
    const out = execFileSync(
      path.join(root, "node_modules", ".bin", "brs"),
      [
        ...files,
        generated,
        path.join(root, "tests", "pool.helpers.brs"),
        path.join(root, "tests", "catalog.helpers.brs"),
        path.join(root, "tests", "resolver.helpers.brs"),
        path.join(root, "tests", "recipeResolver.test.brs"),
      ],
      { cwd: root, encoding: "utf-8", maxBuffer: 64 * 1024 * 1024 },
    );
    const done = /DONE\s+(\d+) checks,\s+(\d+) failed/.exec(out);
    const ran = done !== null ? Number(done[1]) : 0;
    const tests = {};
    for (const [, group, n] of out.matchAll(/^TESTS (\S+) (\d+)$/gm))
      tests[group] = Number(n);
    const expected = { RecipeResolverTest: 11, Port: 4 };
    const counted =
      Object.keys(tests).length === Object.keys(expected).length &&
      Object.entries(expected).every(([group, n]) => tests[group] === n);
    const ok =
      done !== null &&
      Number(done[2]) === 0 &&
      ran >= 700 &&
      counted &&
      catalogTests.facts.v2 === 95 &&
      !out.includes("FAIL");
    record(
      "recipe resolver",
      ok,
      ok
        ? ""
        : `ran ${ran}, tests ${JSON.stringify(tests)}: ${out.trim().slice(0, 2000)}`,
    );
    console.log(
      `     recipe resolver: ${ran} checks, ${Object.entries(tests)
        .map(([group, n]) => `${group} ${n} tests`)
        .join(", ")}`,
    );
    for (const [, line] of out.matchAll(/^TIMING (.*)$/gm))
      console.log(`     timing: ${line}`);
  } catch (e) {
    record("recipe resolver", false, e.message);
  }
});

// 4n14. The viewer's own channels in the registry (issue #67): CustomChannels.bs.
section("4n14 custom channel store", () => {
  try {
    const staging = path.join(root, "out", ".roku-deploy-staging", "source");
    const xml = fs.readFileSync(
      path.join(root, "src", "components", "LineupTask.xml"),
      "utf-8",
    );
    const core = [...xml.matchAll(/pkg:\/source\/core\/(\w+)\.bs/g)].map((m) =>
      path.join(staging, "core", `${m[1]}.brs`),
    );
    const out = execFileSync(
      path.join(root, "node_modules", ".bin", "brs"),
      [
        ...core,
        path.join(staging, "platform", "RegistryBudget.brs"),
        path.join(staging, "platform", "AccountKey.brs"),
        path.join(staging, "app", "ViewerChoicesOrder.brs"),
        path.join(staging, "app", "ViewerChoices.brs"),
        path.join(staging, "app", "CustomChannels.brs"),
        path.join(root, "tests", "customchannels.test.brs"),
      ],
      { cwd: root, encoding: "utf-8", maxBuffer: 64 * 1024 * 1024 },
    );
    const done = /DONE\s+(\d+) checks,\s+(\d+) failed/.exec(out);
    const ran = done !== null ? Number(done[1]) : 0;
    const ok =
      done !== null &&
      Number(done[2]) === 0 &&
      ran >= 30 &&
      !out.includes("FAIL");
    record(
      "custom channel store",
      ok,
      ok ? "" : `ran ${ran}: ${out.trim().slice(0, 2000)}`,
    );
  } catch (e) {
    record(
      "custom channel store",
      false,
      `${e.stdout ?? ""}${e.message}`.slice(0, 2000),
    );
  }
});

// 4n8. The recipe resolver's themed recipes (issue #7, slice 5): the ported RecipeResolverThemeTest (16) over a synthetic library, with
// the byte budget of a starter's rules, then this port's own case.
section("4n8 recipe resolver, themed recipes", () => {
  try {
    const staging = path.join(
      root,
      "out",
      ".roku-deploy-staging",
      "source",
      "core",
    );
    const files = lineupCoreFiles.map((name) =>
      path.join(staging, `${name}.brs`),
    );
    const out = execFileSync(
      path.join(root, "node_modules", ".bin", "brs"),
      [
        ...files,
        path.join(root, "tests", "pool.helpers.brs"),
        path.join(root, "tests", "resolver.helpers.brs"),
        path.join(root, "tests", "recipeResolverTheme.test.brs"),
      ],
      { cwd: root, encoding: "utf-8", maxBuffer: 64 * 1024 * 1024 },
    );
    const done = /DONE\s+(\d+) checks,\s+(\d+) failed/.exec(out);
    const ran = done !== null ? Number(done[1]) : 0;
    const tests = {};
    for (const [, group, n] of out.matchAll(/^TESTS (\S+) (\d+)$/gm))
      tests[group] = Number(n);
    const expected = { RecipeResolverThemeTest: 16, Port: 1 };
    const counted =
      Object.keys(tests).length === Object.keys(expected).length &&
      Object.entries(expected).every(([group, n]) => tests[group] === n);
    const ok =
      done !== null &&
      Number(done[2]) === 0 &&
      ran >= 100 &&
      counted &&
      !out.includes("FAIL");
    record(
      "recipe resolver, themed recipes",
      ok,
      ok
        ? ""
        : `ran ${ran}, tests ${JSON.stringify(tests)}: ${out.trim().slice(0, 2000)}`,
    );
    console.log(
      `     recipe resolver, themed: ${ran} checks, ${Object.entries(tests)
        .map(([group, n]) => `${group} ${n} tests`)
        .join(", ")}`,
    );
    for (const [, line] of out.matchAll(/^TIMING (.*)$/gm))
      console.log(`     timing: ${line}`);
  } catch (e) {
    record("recipe resolver, themed recipes", false, e.message);
  }
});

// 4o2. The best-fit selection of rules format 5 (the spread day end): SchedBestFit and SchedBestGroupedFit, the port of
// Breaks.kt's bestFit and bestGroupedFit (through the Vega OS port breaks.ts and its test bestFit.test.ts, one to one), run
// headlessly.
section("4o2 best fit", () => {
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
        path.join(staging, "Breaks.brs"),
        path.join(root, "tests", "bestfit.test.brs"),
      ],
      { cwd: root, encoding: "utf-8" },
    );
    const done = /DONE\s+(\d+) checks,\s+(\d+) failed/.exec(out);
    const ran = done !== null ? Number(done[1]) : 0;
    const tests = /^TESTS BestFitTest (\d+)$/m.exec(out);
    const ok =
      done !== null &&
      Number(done[2]) === 0 &&
      ran >= 1000 &&
      tests !== null &&
      Number(tests[1]) === 12 &&
      !out.includes("FAIL");
    record(
      "best fit",
      ok,
      ok ? "" : `ran ${ran}: ${out.trim().slice(0, 2000)}`,
    );
  } catch (e) {
    record("best fit", false, e.message);
  }
});

// 4o. The play orders (issue #6, part 1): the key-order vectors (key-order.json, key-order-v2.json, key-order-v3.json), generated
// from the reference files at test time, then the hand-written cases for "Verify your client" items 17 and 22.
section("4o key order vectors", () => {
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
      "RulesVocabulary",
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
});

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
  "StudioFold2",
  "Rating",
  "StrictJson",
  "StrictJsonBytes",
  "RulesVocabulary",
  "RulesFields",
  "RulesSources",
  "RulesFilters",
  "RulesTiming",
  "RulesOrdering",
  "StudioFold2Gate",
  "RulesDecode",
  "SpreadDayEnd",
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
  "Breaks",
  "Spread",
  "Day",
  "DayTail",
];
section("4p lineup vectors", () => {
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
    // and the files must hold the numbers of cases the reference gives (130, 41, 32 and 22).
    const ok =
      done !== null &&
      Number(done[2]) === 0 &&
      made !== null &&
      Number(made[1]) === lineup.count &&
      ran > lineup.count &&
      lineup.cases["lineup.json"] === 130 &&
      lineup.cases["lineup-v2.json"] === 41 &&
      lineup.cases["lineup-v3.json"] === 32 &&
      lineup.cases["lineup-v5.json"] === 22 &&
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
});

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
section("4q day timing", () => {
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
      "Breaks",
      "Spread",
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
            [
              ...files,
              generated,
              path.join(root, "tests", "daytiming.test.brs"),
            ],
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
});

// 4r. The lineup the guide shows, from a library snapshot (issue #10): LineupFromSnapshot.bs, with the synthetic snapshot it runs on.
// It loads the whole engine (the lineup core files, then the scheduler's) and the guide model it feeds. The engine takes about 1.7 s a
// starter headless, so the test runs it as few times as it can (see the top of tests/lineupfromsnapshot.test.brs).
// Its checks run in two halves (lineupfromsnapshot.a.main.brs and .b.main.brs), one section each, so two CI shards share them.
for (const [name, label, half, least] of [
  ["4r lineup from snapshot", "lineup from snapshot", "a", 143],
  [
    "4r3 lineup from snapshot, leftovers and curation",
    "lineup from snapshot, leftovers and curation",
    "b",
    69,
  ],
]) {
  section(name, () => {
    try {
      const staged = (dir, name) =>
        path.join(
          root,
          "out",
          ".roku-deploy-staging",
          "source",
          dir,
          `${name}.brs`,
        );
      const schedulerFiles = [
        "GroupRules",
        "Runs",
        "PlayOrders",
        "CuratedWalk",
        "TrimWindow",
        "Timeline",
        "Breaks",
        "Spread",
        "Day",
        "DayTail",
      ];
      const files = [
        ...lineupCoreFiles.map((name) => staged("core", name)),
        ...schedulerFiles.map((name) => staged("core", name)),
        staged("core", "GapFill"),
        staged("core", "GroupCollections"),
        staged("core", "StandIn"),
        ...[
          "Season",
          "ChannelBounds",
          "Titles",
          "FitScore",
          "CurationDefaults",
          "CurationLanes",
          "Curation",
          "CurationSelection",
          "PlannerSelection",
          "LineupPlanner",
          "CivilDate",
        ].map((name) => staged("core", name)),
        staged("core", "MsParts"),
        staged("app", "SyntheticSnapshot"),
        staged("app", "ViewerChoices"),
        staged("app", "StandInPool"),
        staged("jellyfin", "JfDebug"),
        staged("app", "LineupRepair"),
        staged("core", "ReIdMatch"),
        staged("app", "KeptDays"),
        staged("platform", "SnapshotCacheFile"),
        staged("core", "ExtrasFilter"),
        staged("app", "LineupFromSnapshot"),
        staged("ui", "ChannelMarks"),
        staged("ui", "GuideModel"),
        staged("playback", "PlaybackUrl"),
        staged("playback", "PlaybackOnAir"),
        path.join(root, "tests", "lineupfromsnapshot.test.brs"),
        path.join(root, "tests", `lineupfromsnapshot.${half}.main.brs`),
      ];
      const out = execFileSync(
        path.join(root, "node_modules", ".bin", "brs"),
        files,
        { cwd: root, encoding: "utf-8", maxBuffer: 64 * 1024 * 1024 },
      );
      const done = /DONE\s+(\d+) checks,\s+(\d+) failed/.exec(out);
      const ran = done !== null ? Number(done[1]) : 0;
      const ok =
        done !== null &&
        Number(done[2]) === 0 &&
        ran >= least &&
        !out.includes("FAIL");
      record(label, ok, ok ? "" : `ran ${ran}: ${out.trim().slice(0, 2000)}`);
      for (const [, line] of out.matchAll(/^ {5}(engine run: .*)$/gm))
        console.log(`     ${line}`);
    } catch (e) {
      record(label, false, `${e.stdout ?? ""}${e.message}`.slice(0, 2000));
    }
  });
}

// 4n15. The channel builder's preview (issue #67): DraftPreview.bs, with what the lineup from a snapshot loads.
section("4n15 draft preview", () => {
  try {
    const staged = (dir, name) =>
      path.join(
        root,
        "out",
        ".roku-deploy-staging",
        "source",
        dir,
        `${name}.brs`,
      );
    const schedulerFiles = [
      "GroupRules",
      "Runs",
      "PlayOrders",
      "CuratedWalk",
      "TrimWindow",
      "Timeline",
      "Breaks",
      "Spread",
      "Day",
      "DayTail",
    ];
    const files = [
      ...lineupCoreFiles.map((name) => staged("core", name)),
      ...schedulerFiles.map((name) => staged("core", name)),
      staged("app", "PreviewGate"),
      staged("app", "CatalogPicker"),
      staged("core", "DraftRules"),
      staged("core", "GapFill"),
      staged("core", "GroupCollections"),
      staged("core", "StandIn"),
      ...[
        "Season",
        "ChannelBounds",
        "Titles",
        "FitScore",
        "CurationDefaults",
        "CurationLanes",
        "Curation",
        "CurationSelection",
        "PlannerSelection",
        "LineupPlanner",
        "CivilDate",
      ].map((name) => staged("core", name)),
      staged("core", "MsParts"),
      staged("app", "SyntheticSnapshot"),
      staged("app", "ViewerChoices"),
      staged("app", "StandInPool"),
      staged("jellyfin", "JfDebug"),
      staged("core", "ExtrasFilter"),
      staged("app", "LineupFromSnapshot"),
      staged("ui", "ChannelMarks"),
      staged("ui", "GuideModel"),
      staged("playback", "PlaybackUrl"),
      staged("playback", "PlaybackOnAir"),
      staged("core", "ChannelDraft"),
      staged("app", "DraftPreview"),
      path.join(root, "tests", "draftpreview.test.brs"),
    ];
    const out = execFileSync(
      path.join(root, "node_modules", ".bin", "brs"),
      files,
      { cwd: root, encoding: "utf-8", maxBuffer: 64 * 1024 * 1024 },
    );
    const done = /DONE\s+(\d+) checks,\s+(\d+) failed/.exec(out);
    const ran = done !== null ? Number(done[1]) : 0;
    const ok =
      done !== null &&
      Number(done[2]) === 0 &&
      ran >= 24 &&
      !out.includes("FAIL");
    record(
      "draft preview",
      ok,
      ok ? "" : `ran ${ran}: ${out.trim().slice(0, 2000)}`,
    );
  } catch (e) {
    record(
      "draft preview",
      false,
      `${e.stdout ?? ""}${e.message}`.slice(0, 2000),
    );
  }
});

// 4n16. The channel builder's three pages (issue #67): BuilderModel.bs.
section("4n16 builder model", () => {
  try {
    const staging = path.join(root, "out", ".roku-deploy-staging", "source");
    const xml = fs.readFileSync(
      path.join(root, "src", "components", "LineupTask.xml"),
      "utf-8",
    );
    const core = [...xml.matchAll(/pkg:\/source\/core\/(\w+)\.bs/g)].map((m) =>
      path.join(staging, "core", `${m[1]}.brs`),
    );
    const files = [
      ...core,
      path.join(staging, "core", "LineupEdits.brs"),
      path.join(staging, "ui", "BuilderModel.brs"),
      path.join(root, "tests", "buildermodel.test.brs"),
    ];
    const out = execFileSync(
      path.join(root, "node_modules", ".bin", "brs"),
      files,
      { cwd: root, encoding: "utf-8", maxBuffer: 64 * 1024 * 1024 },
    );
    const done = /DONE\s+(\d+) checks,\s+(\d+) failed/.exec(out);
    const ran = done !== null ? Number(done[1]) : 0;
    const ok =
      done !== null &&
      Number(done[2]) === 0 &&
      ran >= 90 &&
      !out.includes("FAIL");
    record(
      "builder model",
      ok,
      ok ? "" : `ran ${ran}: ${out.trim().slice(0, 2000)}`,
    );
  } catch (e) {
    record(
      "builder model",
      false,
      `${e.stdout ?? ""}${e.message}`.slice(0, 2000),
    );
  }
});

// 4n17. The channel builder's presses and save in ChannelsTask.bs (issue #67), over every script that task loads.
section("4n17 builder flow", () => {
  try {
    const staging = path.join(root, "out", ".roku-deploy-staging");
    const xml = fs.readFileSync(
      path.join(root, "src", "components", "ChannelsTask.xml"),
      "utf-8",
    );
    const files = [...xml.matchAll(/uri="pkg:\/([\w/]+)\.bs"/g)].map((m) =>
      path.join(staging, `${m[1]}.brs`),
    );
    files.push(path.join(staging, "source", "app", "WatchNew.brs"));
    files.push(path.join(staging, "source", "app", "DraftPreview.brs"));
    files.push(path.join(staging, "source", "app", "SyntheticSnapshot.brs"));
    const out = execFileSync(
      path.join(root, "node_modules", ".bin", "brs"),
      [...files, path.join(root, "tests", "builderflow.test.brs")],
      { cwd: root, encoding: "utf-8", maxBuffer: 64 * 1024 * 1024 },
    );
    const done = /DONE\s+(\d+) checks,\s+(\d+) failed/.exec(out);
    const ran = done !== null ? Number(done[1]) : 0;
    const ok =
      done !== null &&
      Number(done[2]) === 0 &&
      ran >= 39 &&
      !out.includes("FAIL");
    record(
      "builder flow",
      ok,
      ok ? "" : `ran ${ran}: ${out.trim().slice(0, 2000)}`,
    );
  } catch (e) {
    record(
      "builder flow",
      false,
      `${e.stdout ?? ""}${e.message}`.slice(0, 2000),
    );
  }
});

// 5. The rating ladder against rating.json, run headlessly.
section("5 rating vectors", () => {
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
      ran >= 130 &&
      !out.includes("FAIL");
    record(
      "rating vectors",
      ok,
      ok ? "" : `ran ${ran}: ${out.trim().slice(0, 2000)}`,
    );
  } catch (e) {
    record("rating vectors", false, e.message);
  }
});

// 7. The Jellyfin client's network-free half (issue #8), src/source/jellyfin/. Each section runs one test file headlessly with
// the compiled files it needs ("core/X" or "jellyfin/X", in load order) and requires a clean DONE line with at least
// `minimum` checks. Test data is synthetic only (CONVENTIONS.md, Privacy).
function jellyfinSection(name, label, files, testFile, minimum) {
  section(name, () => {
    try {
      const staging = path.join(root, "out", ".roku-deploy-staging", "source");
      const out = execFileSync(
        path.join(root, "node_modules", ".bin", "brs"),
        [
          ...files.map((f) => path.join(staging, `${f}.brs`)),
          path.join(root, "tests", testFile),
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
    } catch (e) {
      record(label, false, e.message);
    }
  });
}

// 4n9. The Channels screen's model (spec 21): ChannelsModel.bs over the real catalog, with the edits and the stored choices.
section("4n9 channels model", () => {
  try {
    const staging = path.join(root, "out", ".roku-deploy-staging", "source");
    const xml = fs.readFileSync(
      path.join(root, "src", "components", "LineupTask.xml"),
      "utf-8",
    );
    const core = [...xml.matchAll(/pkg:\/source\/core\/(\w+)\.bs/g)].map((m) =>
      path.join(staging, "core", `${m[1]}.brs`),
    );
    const out = execFileSync(
      path.join(root, "node_modules", ".bin", "brs"),
      [
        ...core,
        path.join(staging, "core", "LineupEdits.brs"),
        path.join(staging, "app", "ViewerChoices.brs"),
        path.join(staging, "ui", "ChannelMarks.brs"),
        path.join(staging, "ui", "ChannelsModel.brs"),
        path.join(staging, "ui", "ChannelPlays.brs"),
        path.join(staging, "ui", "ChannelsWindow.brs"),
        path.join(staging, "ui", "HoldingsText.brs"),
        path.join(root, "tests", "channelsmodel.test.brs"),
      ],
      { cwd: root, encoding: "utf-8", maxBuffer: 64 * 1024 * 1024 },
    );
    const done = /DONE\s+(\d+) checks,\s+(\d+) failed/.exec(out);
    const ran = done !== null ? Number(done[1]) : 0;
    const ok =
      done !== null &&
      Number(done[2]) === 0 &&
      ran >= 270 &&
      !out.includes("FAIL");
    record(
      "channels model",
      ok,
      ok ? "" : `ran ${ran}: ${out.trim().slice(0, 2000)}`,
    );
  } catch (e) {
    record(
      "channels model",
      false,
      `${e.stdout ?? ""}${e.message}`.slice(0, 2000),
    );
  }
});

// 4n10. The channel builder's draft (issue #67): ChannelDraft.bs, with the engine core it reads.
section("4n10 channel draft", () => {
  try {
    const staging = path.join(root, "out", ".roku-deploy-staging", "source");
    const xml = fs.readFileSync(
      path.join(root, "src", "components", "LineupTask.xml"),
      "utf-8",
    );
    const core = [...xml.matchAll(/pkg:\/source\/core\/(\w+)\.bs/g)].map((m) =>
      path.join(staging, "core", `${m[1]}.brs`),
    );
    const out = execFileSync(
      path.join(root, "node_modules", ".bin", "brs"),
      [...core, path.join(root, "tests", "channeldraft.test.brs")],
      { cwd: root, encoding: "utf-8", maxBuffer: 64 * 1024 * 1024 },
    );
    const done = /DONE\s+(\d+) checks,\s+(\d+) failed/.exec(out);
    const ran = done !== null ? Number(done[1]) : 0;
    const ok =
      done !== null &&
      Number(done[2]) === 0 &&
      ran >= 101 &&
      !out.includes("FAIL");
    record(
      "channel draft",
      ok,
      ok ? "" : `ran ${ran}: ${out.trim().slice(0, 2000)}`,
    );
  } catch (e) {
    record(
      "channel draft",
      false,
      `${e.stdout ?? ""}${e.message}`.slice(0, 2000),
    );
  }
});

// 4n11. A channel draft to rules and back (issue #67): DraftRules.bs, with the engine core it reads.
section("4n11 draft rules", () => {
  try {
    const staging = path.join(root, "out", ".roku-deploy-staging", "source");
    const xml = fs.readFileSync(
      path.join(root, "src", "components", "LineupTask.xml"),
      "utf-8",
    );
    const core = [...xml.matchAll(/pkg:\/source\/core\/(\w+)\.bs/g)].map((m) =>
      path.join(staging, "core", `${m[1]}.brs`),
    );
    const out = execFileSync(
      path.join(root, "node_modules", ".bin", "brs"),
      [...core, path.join(root, "tests", "draftrules.test.brs")],
      { cwd: root, encoding: "utf-8", maxBuffer: 64 * 1024 * 1024 },
    );
    const done = /DONE\s+(\d+) checks,\s+(\d+) failed/.exec(out);
    const ran = done !== null ? Number(done[1]) : 0;
    const ok =
      done !== null &&
      Number(done[2]) === 0 &&
      ran === 96 &&
      !out.includes("FAIL");
    record(
      "draft rules",
      ok,
      ok ? "" : `ran ${ran}: ${out.trim().slice(0, 2000)}`,
    );
  } catch (e) {
    record(
      "draft rules",
      false,
      `${e.stdout ?? ""}${e.message}`.slice(0, 2000),
    );
  }
});

// 4n12. The builder's source pickers (issue #67): CatalogPicker.bs, with the engine core it reads.
section("4n12 catalog picker", () => {
  try {
    const staging = path.join(root, "out", ".roku-deploy-staging", "source");
    const xml = fs.readFileSync(
      path.join(root, "src", "components", "LineupTask.xml"),
      "utf-8",
    );
    const core = [...xml.matchAll(/pkg:\/source\/core\/(\w+)\.bs/g)].map((m) =>
      path.join(staging, "core", `${m[1]}.brs`),
    );
    const out = execFileSync(
      path.join(root, "node_modules", ".bin", "brs"),
      [
        ...core,
        path.join(staging, "app", "CatalogPicker.brs"),
        path.join(root, "tests", "pool.helpers.brs"),
        path.join(root, "tests", "catalogpicker.test.brs"),
      ],
      { cwd: root, encoding: "utf-8", maxBuffer: 64 * 1024 * 1024 },
    );
    const done = /DONE\s+(\d+) checks,\s+(\d+) failed/.exec(out);
    const ran = done !== null ? Number(done[1]) : 0;
    const ok =
      done !== null &&
      Number(done[2]) === 0 &&
      ran === 33 &&
      !out.includes("FAIL");
    record(
      "catalog picker",
      ok,
      ok ? "" : `ran ${ran}: ${out.trim().slice(0, 2000)}`,
    );
  } catch (e) {
    record(
      "catalog picker",
      false,
      `${e.stdout ?? ""}${e.message}`.slice(0, 2000),
    );
  }
});

// 4n8. The viewer's lineup edits (spec 21): LineupEdits.bs, with the whole engine core it reads (the catalog's kid-safe keys).
section("4n8 lineup edits", () => {
  try {
    const staging = path.join(root, "out", ".roku-deploy-staging", "source");
    const xml = fs.readFileSync(
      path.join(root, "src", "components", "LineupTask.xml"),
      "utf-8",
    );
    const core = [...xml.matchAll(/pkg:\/source\/core\/(\w+)\.bs/g)].map((m) =>
      path.join(staging, "core", `${m[1]}.brs`),
    );
    const out = execFileSync(
      path.join(root, "node_modules", ".bin", "brs"),
      [
        ...core,
        path.join(staging, "core", "LineupEdits.brs"),
        path.join(root, "tests", "pool.helpers.brs"),
        path.join(root, "tests", "lineupedits.test.brs"),
        path.join(root, "tests", "customedits.test.brs"),
      ],
      { cwd: root, encoding: "utf-8", maxBuffer: 64 * 1024 * 1024 },
    );
    const done = /DONE\s+(\d+) checks,\s+(\d+) failed/.exec(out);
    const ran = done !== null ? Number(done[1]) : 0;
    const tests = {};
    for (const [, group, n] of out.matchAll(/^TESTS (\S+) (\d+)$/gm))
      tests[group] = Number(n);
    const ok =
      done !== null &&
      Number(done[2]) === 0 &&
      ran >= 1300 &&
      tests.LineupEditsTest === 37 &&
      tests.Port === 5 &&
      tests.CustomEditsTest === 28 &&
      !out.includes("FAIL");
    record(
      "lineup edits",
      ok,
      ok
        ? ""
        : `ran ${ran}, tests ${JSON.stringify(tests)}: ${out.trim().slice(0, 2000)}`,
    );
  } catch (e) {
    record(
      "lineup edits",
      false,
      `${e.stdout ?? ""}${e.message}`.slice(0, 2000),
    );
  }
});

jellyfinSection(
  "4r2 viewer channel choices",
  "viewer channel choices",
  [
    "core/CanonicalId",
    "core/RulesVocabulary",
    "platform/RegistryBudget",
    "platform/AccountKey",
    "app/ViewerChoicesOrder",
    "app/ViewerChoices",
  ],
  "viewerchoices.test.brs",
  55,
);

jellyfinSection(
  "7n registry budget",
  "registry budget",
  [
    "core/StrictJson",
    "core/CanonicalId",
    "core/NameFold",
    "core/StudioFold2",
    "core/RulesVocabulary",
    "jellyfin/JfAddress",
    "jellyfin/JfAuth",
    "jellyfin/JfErrors",
    "jellyfin/JfDevice",
    "jellyfin/JfRequests",
    "core/CivilDate",
    "jellyfin/JfWire",
    "jellyfin/JfItemsWire",
    "jellyfin/JfTransportPlan",
    "jellyfin/JfDebugSignIn",
    "jellyfin/JfSession",
    "jellyfin/JfSignIn",
    "platform/RegistryBudget",
    "platform/SessionStore",
    "platform/AccountKey",
    "platform/LibraryChoiceStore",
    "platform/HouseholdFlagStore",
    "core/LibraryDefaults",
    "app/ViewerChoicesOrder",
    "app/ViewerChoices",
    "app/AccountValuesBudget",
    "app/LibrarySetup",
    "platform/FirstVisitStore",
    "platform/FirstSyncStore",
    "core/U64",
    "core/Primitives",
    "core/Orderings",
    "core/Timeline",
    "core/Day",
    "playback/TransportMath",
    "playback/PausedPlace",
    "platform/PausedPlaceStore",
  ],
  "registrybudget.test.brs",
  294,
);

// Family Mode's rules and registry record (#264).
jellyfinSection(
  "4sf family lock",
  "family lock",
  [
    "platform/RegistryBudget",
    "ui/ChannelMarks",
    "app/FamilyLock",
    "app/FamilyReset",
    "platform/FamilyLockStore",
  ],
  "familylock.test.brs",
  26,
);

// 4sg. Family Mode's PIN pad (#264): ui/FamilyPad.bs, pure.
jellyfinSection(
  "4sg family pad",
  "family pad",
  ["ui/FamilyPad"],
  "familypad.test.brs",
  19,
);

// 4t. The library picker model (Roku item 3, slice 4): ui/LibraryPicker.bs, pure, over the library rules and the store's reason words.
jellyfinSection(
  "4t library picker model",
  "library picker model",
  [
    "core/CanonicalId",
    "core/RulesVocabulary",
    "core/LibraryDefaults",
    "platform/AccountKey",
    "platform/RegistryBudget",
    "platform/LibraryChoiceStore",
    "ui/LibraryPicker",
    "ui/LibraryPickerCopy",
  ],
  "librarypicker.test.brs",
  75,
);

// 4u. The library router (Roku item 3, slice 5b): app/LibraryRoute.bs, pure, over the library rules. Every row of the route table, the failed-fetch routes and the
// cancel-and-refetch decision.
jellyfinSection(
  "4u library router",
  "library router",
  [
    "core/CanonicalId",
    "core/RulesVocabulary",
    "core/LibraryDefaults",
    "jellyfin/JfErrors",
    "app/ResultGate",
    "app/LoadState",
    "app/DialogBeacon",
    "ui/LibraryPicker",
    "app/LibraryHost",
    "app/LibraryRoute",
  ],
  "libraryroute.test.brs",
  40,
);

// 4w. The loading screen of a library load (Roku item 4, PR 2): ui/SyncScreen.bs, pure: Fire's words for each phase, the count and the never-backward bar, and the old cards behind the switch.
jellyfinSection(
  "4w sync screen",
  "sync screen",
  ["ui/SyncScreen"],
  "syncscreen.test.brs",
  38,
);

// 4v. The catalog sync's policy (Roku item 4, PR 1): app/SyncPolicy.bs, pure. How a sync ends (retry, stop), when a refresh is due, what it runs and the Update library lines, ported from Fire.
jellyfinSection(
  "4v sync policy",
  "sync policy",
  ["app/SyncPolicy"],
  "syncpolicy.test.brs",
  149,
);

// 4vb. The stay-current passes over the kept library (#74): app/SnapshotDelta.bs, pure.
jellyfinSection(
  "4vb snapshot delta",
  "snapshot delta",
  ["app/SnapshotDelta"],
  "snapshotdelta.test.brs",
  15,
);

// The task's side of a refresh over the kept library (#74): no headless run reaches it, so its source is pinned.
section("4vc refresh task wiring", () => {
  const task = fs.readFileSync(
    path.join(root, "src", "components", "SnapshotTask.bs"),
    "utf8",
  );
  const wanted = [
    "if cacheKey <> invalid and m.top.background",
    "current = JfSnapshotBegin(session, choice, kept, startedMs)",
    'else if current.kind = "rewalk"',
    "current = JfSnapshotStart(session, choice)",
    "SnapshotCacheFileWrite(io, cacheKey, startedMs, current.raw, held)",
  ];
  const absent = wanted.filter((line) => !task.includes(line));
  record(
    "a background refresh reads over the kept library, restarts in full on a rewalk, and stamps the cache with when it began",
    absent.length === 0 &&
      task.indexOf("startedMs = wallNowMs()") <
        task.indexOf("JfSnapshotBegin("),
    absent.join("\n"),
  );
});

// 4x. The stay-current refresh (Roku item 4, PR 3): app/SyncRefresh.bs, pure, over SyncPolicy.bs: when the background walk starts and what the scene does with its answer.
jellyfinSection(
  "4x sync refresh",
  "sync refresh",
  ["app/SyncPolicy", "app/SyncRefresh"],
  "syncrefresh.test.brs",
  55,
);

// 4y. The Update library chip's state (Roku item 4, PR 5): app/SyncNow.bs, pure, over SyncPolicy.bs: what a press does, how a refresh's answer maps to the state, the 15-minute bound and the line under the chip.
jellyfinSection(
  "4y sync now",
  "sync now",
  [
    "app/SyncPolicy",
    "app/SyncRefresh",
    "ui/ChannelMarks",
    "ui/GuideModel",
    "app/SyncNow",
  ],
  "syncnow.test.brs",
  150,
);

// 4z. The gap fill (Roku item 4, PR 6a): core/GapFill.bs, pure, against the reference's GapFillTest and its pinned order. Unwired.
jellyfinSection(
  "4z gap fill",
  "gap fill",
  ["core/U64", "core/Primitives", "core/Orderings", "core/GapFill"],
  "gapfill.test.brs",
  67,
);

// 4zb. The debug traces for the exit at an Update library press (JfDebug.bs): the key word list and the release-build no-ops.
section("4zb exit trace", () => {
  try {
    const staging = path.join(root, "out", ".roku-deploy-staging", "source");
    const out = execFileSync(
      path.join(root, "node_modules", ".bin", "brs"),
      [
        path.join(staging, "jellyfin", "JfDebug.brs"),
        path.join(root, "tests", "jfdebugkey.test.brs"),
      ],
      { cwd: root, encoding: "utf-8" },
    );
    const done = /DONE\s+(\d+) checks,\s+(\d+) failed/.exec(out);
    const lines = out.split("\n").filter((l) => l.trim() !== "");
    // A release build prints nothing: the test's whole output is its DONE line and any FAIL lines, so a stray [sb-debug] line (a trace that printed) fails.
    const quiet = lines.every((l) => /^(DONE|FAIL) /.test(l));
    const ok =
      done !== null &&
      Number(done[2]) === 0 &&
      Number(done[1]) >= 41 &&
      !out.includes("FAIL") &&
      quiet;
    record(
      "exit trace",
      ok,
      ok
        ? ""
        : `ran ${done !== null ? done[1] : 0}: ${out.trim().slice(0, 2000)}`,
    );
  } catch (e) {
    record("exit trace", false, e.message);
  }
});

// 4za. The lost-block repair of a lineup (Roku item 4, PR 6a): app/LineupRepair.bs, pure, and app/KeptDays.bs, with the evidence that a plain swap of the pool re-lays the day out (over the real day builder).
jellyfinSection(
  "4za lineup repair",
  "lineup repair",
  [
    ...dayCoreFiles.map((f) => `core/${f}`),
    "core/GapFill",
    "platform/SnapshotCacheFile",
    "app/LineupRepair",
    "core/ReIdMatch",
    "app/KeptDays",
  ],
  "lineuprepair.test.brs",
  71,
);

// 4zc. The stand-in pick (Roku item 6, 6c-1): core/StandIn.bs, pure, against the reference's StandInTest and its golden order. Unwired.
jellyfinSection(
  "4zc stand-in pick",
  "stand-in pick",
  [...dayCoreFiles.map((f) => `core/${f}`), "core/GapFill", "core/StandIn"],
  "standin.test.brs",
  18,
);

// Channel marks, slice A (Roku channel-marks track): ui/ChannelMarks.bs, pure: the bundled files' names, the bucket pick, the mark key of a channel, the initials and the guide's clash rule, against Fire's own tests. The row models carry the key (guide model, channels model).
jellyfinSection(
  "4zh channel marks",
  "channel marks",
  ["ui/ChannelMarks"],
  "channelmarks.test.brs",
  93,
);

// Info panel details, c1: playback/ItemDetailsReduce.bs, pure: what the fetch task hands back (the cleaned details, or a failure that holds no server text).
jellyfinSection(
  "4zi item details reduce",
  "item details reduce",
  [
    "core/StrictJson",
    "core/CanonicalId",
    "core/NameFold",
    "core/StudioFold2",
    "jellyfin/JfAddress",
    "jellyfin/JfAuth",
    "jellyfin/JfErrors",
    "jellyfin/JfDevice",
    "jellyfin/JfRequests",
    "core/CivilDate",
    "jellyfin/JfWire",
    "jellyfin/JfItemsWire",
    "playback/ItemDetailsReduce",
  ],
  "itemdetailsreduce.test.brs",
  15,
);

// 6c-3. The stand-in's pool and the answer to the scene's request (Roku item 6): app/StandInPool.bs, pure, over StandIn.bs; asked from LineupTask.
jellyfinSection(
  "4zc2 stand-in pool",
  "stand-in pool",
  [
    ...dayCoreFiles.map((f) => `core/${f}`),
    "core/GapFill",
    "core/StandIn",
    "core/MsParts",
    "app/StandInPool",
    "playback/StandInLay",
    "playback/StandInRun",
  ],
  "standinpool.test.brs",
  132,
);

// 6c-3. The declarations of the stand-in pick on LineupTask, pinned in the source: the node cannot run headless here. What the task holds between runs is decided by
// StandInPoolHold and tested behaviourally in "4zc2 stand-in pool"; read from source are the fields, the includes and the few lines of the call site that
// decide it (the lifecycle call, where it is reached, when the old store goes, when the request is cleared), which only a running node could otherwise show.
section("4zc3 stand-in task declarations", () => {
  try {
    const dir = path.join(root, "src", "components");
    const xml = fs.readFileSync(path.join(dir, "LineupTask.xml"), "utf-8");
    const bs = fs.readFileSync(path.join(dir, "LineupTask.bs"), "utf-8");
    const build = /sub build\(\)\n([\s\S]*?)\nend sub/.exec(bs);
    const answer = /sub answerStandIn\(\)([\s\S]*?)\nend sub/.exec(bs);
    const checks = [
      [
        "the request and the answer are fields of the task",
        /<field id="standInRequest" type="assocarray" \/>/.test(xml) &&
          /<field id="standInResult" type="assocarray" \/>/.test(xml),
      ],
      [
        "the pools, their hashes and the held count are fields (the task's `m` does not outlive a run on a device, so a store held there was lost at the next run)",
        /<field id="standInPools" type="assocarray" \/>/.test(xml) &&
          /<field id="standInTable" type="assocarray" \/>/.test(xml) &&
          /<field id="standInHashes" type="assocarray" \/>/.test(xml) &&
          /<field id="standInHeldChannels" type="integer" value="0" \/>/.test(
            xml,
          ),
      ],
      [
        "the task keeps nothing for a stand-in in `m` (the field is the only store)",
        !/\bm\.standIn\b/.test(
          bs
            .split("\n")
            .filter((l) => !/^\s*'/.test(l))
            .join("\n"),
        ),
      ],
      [
        "the lifecycle call: the cached, ok and fresh arguments, and no return between the request-only return and it",
        build !== null &&
          /hold = StandInPoolHold\(\{ source: source, cached: reused, ok: lineup <> invalid \}\)\n\s*if hold = "clear"\n\s*clearStandInPools\(\)\n\s*end if\n\s*if hold <> "replace"\n\s*traceStandInHeld\(source, reused\)\n\s*end if/.test(
            build[1],
          ) &&
          !/\breturn\b/.test(
            build[1]
              .slice(0, build[1].indexOf("hold = StandInPoolHold"))
              // the request-only run's own return, pinned by the next check, is the one allowed
              .replace(/if pending\.only\n\s*return\n/, "")
              .split("\n")
              .filter((l) => !/^\s*'/.test(l))
              .join("\n"),
          ),
      ],
      [
        "a request-only run ends right after its answer, before any lineup result or store change",
        build !== null &&
          /pending = StandInPoolRunStep\(m\.top\.standInRequest\)\n\s*if pending\.answer\n\s*answerStandIn\(\)\n\s*if pending\.only\n\s*return\n/.test(
            build[1],
          ) &&
          build[1].indexOf("if pending.only") <
            build[1].indexOf("m.top.result") &&
          build[1].indexOf("if pending.only") <
            build[1].indexOf("hold = StandInPoolHold"),
      ],
      [
        "a cached lineup is marked reused, only a replace or a clear writes the pools (a cached run leaves the fields as they are), the pack comes after the result and the old pools go before the snapshot is read",
        build !== null &&
          /if cacheHolds\(cached, key, origin\)\n\s*reused = true/.test(
            build[1],
          ) &&
          (build[1].match(/m\.top\.standInPools = /g) || []).length === 1 &&
          /sub clearStandInPools\(\)\n\s*m\.top\.standInHashes = \{\}\n\s*m\.top\.standInTable = \{\}\n\s*m\.top\.standInPools = \{\}/.test(
            bs,
          ) &&
          // the pools are packed AFTER the result is handed over, and the old ones go BEFORE the snapshot is read
          build[1].indexOf("packed = StandInPoolPack(fresh)") >
            build[1].lastIndexOf(
              "m.top.result = { lineup: lineup, model: model",
            ) &&
          /clearStandInPools\(\)\n(\s*'[^\n]*\n)*\s*snapshot = m\.top\.snapshot/.test(
            build[1],
          ),
      ],
      [
        "a request is taken (cleared) before its answer is written",
        answer !== null &&
          build !== null &&
          /m\.top\.standInRequest = \{\}[\s\S]*store = StandInPoolStoreOfHeld\(m\.top\.standInPools, m\.top\.standInTable, m\.top\.standInHashes\)[\s\S]*answer = StandInPoolAnswer\(store, request\)[\s\S]*m\.top\.standInHashes = store\.hashes[\s\S]*m\.top\.standInResult = answer/.test(
            answer[1],
          ),
      ],
      [
        "the time parts: the request is built with MsPartsOf, joined with MsPartsJoin, and the debug types come from JfDebugStandInTypes, which keeps its work inside #if SB_DEBUG_SIGNIN and reads no field",
        (() => {
          const src = (f) =>
            fs.readFileSync(path.join(root, "src", f), "utf-8");
          const dbg =
            /sub JfDebugStandInTypes[\s\S]*?\n {4}#if SB_DEBUG_SIGNIN[\s\S]*?#end if\nend sub/.exec(
              src("source/jellyfin/JfDebug.bs"),
            );
          return (
            /MsPartsOf\(cover\.blockStartMs\)/.test(
              src("source/playback/StandInRun.bs"),
            ) &&
            /MsPartsJoin\(request\.blockStartHi, request\.blockStartLo\)/.test(
              src("source/app/StandInPool.bs"),
            ) &&
            dbg !== null &&
            !/standIn(Table|Pools|Hashes)/.test(dbg[0]) &&
            /JfDebugStandInTypes\(request, tableHeld\)/.test(
              src("components/LineupTask.bs"),
            ) &&
            !/tableTypeWord|partTypeWord/.test(src("components/LineupTask.bs"))
          );
        })(),
      ],
      [
        "the task loads the pick, its gap-fill helper, the time parts and the pool",
        [
          "core/StandIn",
          "core/GapFill",
          "core/MsParts",
          "app/StandInPool",
        ].every((f) => xml.includes(`pkg:/source/${f}.bs`)),
      ],
    ];
    for (const [name, ok] of checks)
      record(name, ok === true, ok ? "" : "not found");
  } catch (e) {
    record("stand-in task declarations", false, e.message);
  }
});

// 1a (engine catch-up). The non-US rating tables: core/RatingTablesData.bs (generated by gen-ratings.js from the reference at REFERENCE_COMMIT_NEXT), CountryRatingTables.bs and
// BoardRatings.bs, from the reference's AndroidTvRatingsTest and BoardRatingsTest at the table level. Unwired: the rating map reads them in slice 1b.
section("4n9b rating tables data", () => {
  // The data is what the generator gives from the reference (needs the sibling checkout).
  try {
    const { checkRatingTablesData } = require("./gen-ratings");
    const { ok } = checkRatingTablesData();
    record(
      "rating tables data is what node scripts/gen-ratings.js gives",
      ok,
      "src/source/core/RatingTablesData.bs differs from node scripts/gen-ratings.js (run it and commit the result)",
    );
  } catch (e) {
    record(
      "rating tables data is what node scripts/gen-ratings.js gives",
      false,
      e.message,
    );
  }
  // The generator reads a small subset of Kotlin and must refuse everything else, each time for the reason meant: the check above only compares the generator with itself, so these fixtures show that a
  // reference it cannot read fails with "reference changed: <the specific reason>" and is never silently read as less. They need no checkout, so they run on their own.
  try {
    const {
      readSystems,
      requireExpected,
      requireBlob,
    } = require("./gen-ratings");
    const wrap = (decl, body, rest = "", defs = "") =>
      `${decl}\n        listOf(\n${body}\n        )${rest}\n    private fun system(\n    private fun rating(\n${defs}`;
    const good = `            system(listOf("AR"), rating(0, "ATP"), rating(13, "SAM 13")),`;
    const plain = (body) => wrap("val SYSTEMS: List<System> =", body);
    // [what, text, wholeFile, the reason it must give]
    const fixtures = [
      [
        "a stray token between two arguments",
        plain(`            system(listOf("AR"), rating(0 "ATP")),`),
        false,
        /not followed by , or \)/,
      ],
      [
        "a missing comma between two calls",
        plain(`            system(listOf("AR") rating(0, "ATP")),`),
        false,
        /not followed by , or \)/,
      ],
      [
        "a lower-case country",
        plain(`            system(listOf("ar"), rating(0, "ATP")),`),
        false,
        /a system's countries/,
      ],
      [
        "a country of three letters",
        plain(`            system(listOf("ARG"), rating(0, "ATP")),`),
        false,
        /a system's countries/,
      ],
      [
        "an age hint that is a string",
        plain(`            system(listOf("AR"), rating("0", "ATP")),`),
        false,
        /a rating's hint or names/,
      ],
      [
        "a rating with no spelling",
        plain(`            system(listOf("AR"), rating(0)),`),
        false,
        /a rating's hint or names/,
      ],
      [
        "a system with no ratings",
        plain(`            system(listOf("AR")),`),
        false,
        /a system with no ratings/,
      ],
      [
        "a string with a backslash",
        plain(`            system(listOf("AR"), rating(0, "A\\B")),`),
        false,
        /an unreadable string/,
      ],
      [
        "a call that is not a system",
        plain(`            other(listOf("AR"), rating(0, "ATP")),`),
        false,
        /not a system/,
      ],
      [
        "text that ends inside a call",
        'val SYSTEMS: List<System> =\n listOf(\n system(listOf("AR"), rating(0, "ATP")\nprivate fun system(',
        false,
        /the text ended inside a call/,
      ],
      [
        "a missing private fun system(",
        `val SYSTEMS: List<System> =\n        listOf(\n${good}\n        )\n`,
        false,
        /SYSTEMS not found/,
      ],
      ["a missing SYSTEMS", "private fun system(", false, /SYSTEMS not found/],
      [
        "something before listOf (EXTRA + listOf)",
        wrap("val SYSTEMS: List<System> = EXTRA +", good),
        false,
        /SYSTEMS is not a plain listOf/,
      ],
      [
        "a second list after the first (plus listOf)",
        wrap(
          "val SYSTEMS: List<System> =",
          good,
          ` plus listOf(system(listOf("DE"), rating(0, "X")))`,
        ),
        false,
        /text after the SYSTEMS list/,
      ],
      [
        "a word after the list",
        wrap("val SYSTEMS: List<System> =", good, " extra"),
        false,
        /text after the SYSTEMS list/,
      ],
      [
        "a second list elsewhere in the file (val MORE = listOf(system(...)))",
        wrap(
          "val SYSTEMS: List<System> =",
          good,
          "",
          `    val MORE = listOf(system(listOf("DE"), rating(0, "X")))\n`,
        ),
        true,
        /the file has 3 system\( where 2 were read/,
      ],
      [
        "a rating call elsewhere in the file",
        wrap(
          "val SYSTEMS: List<System> =",
          good,
          "",
          `    val ODD = rating(5, "Y")\n`,
        ),
        true,
        /the file has 4 rating\( where 3 were read/,
      ],
    ];
    const wrong = [];
    for (const [what, text, whole, reason] of fixtures) {
      try {
        readSystems(text, whole);
        wrong.push(`${what}: read`);
      } catch (e) {
        const m = /^reference changed: (.*)$/s.exec(e.message);
        if (m === null || !reason.test(m[1]))
          wrong.push(`${what}: failed as "${e.message.slice(0, 120)}"`);
      }
    }
    record(
      "the rating tables generator refuses every Kotlin it cannot read, each time for the reason meant",
      wrong.length === 0,
      wrong.join("; "),
    );
    let control = null;
    try {
      control = readSystems(wrap("val SYSTEMS: List<System> =", good), true);
    } catch (e) {
      control = null;
    }
    record(
      "the generator reads a plain minimal table, whole-file counts included (the fixtures fail for their fault only)",
      control !== null &&
        control.length === 1 &&
        control[0].ratings.length === 2 &&
        control[0].ratings[1].names[0] === "SAM 13",
      "not read",
    );
    let sized = false;
    try {
      requireExpected(control);
    } catch (e) {
      sized =
        /^reference changed: 1 systems and 2 entries, not 14 and 508$/.test(
          e.message,
        );
    }
    record(
      "the generator refuses a table of another size than 14 systems and 508 entries",
      sized,
      "a table of one system was accepted",
    );
    let pinned = false;
    try {
      requireBlob("0123456789abcdef0123456789abcdef01234567");
    } catch (e) {
      pinned =
        /^reference changed: .* is blob 0123456789abcdef0123456789abcdef01234567, not [0-9a-f]{40}: read the change/.test(
          e.message,
        );
    }
    record(
      "the generator refuses a different blob of AndroidTvRatingSystems.kt than the one it was written against",
      pinned,
      "another blob was accepted",
    );
  } catch (e) {
    record("the rating tables generator fixtures ran", false, e.message);
  }
});
jellyfinSection(
  "4n9c rating tables",
  "rating tables",
  [
    "core/Rating",
    "core/RatingTablesData",
    "core/BoardRatings",
    "core/CountryRatingTables",
  ],
  "ratingtables.test.brs",
  30,
);

// 1b (engine catch-up). The rating map of kid-hold-15: core/RatingMap.bs, NoiseTidy.bs and ExplicitLabels.bs over the tables of 1a, run against every `ratingMap` and `explicitRating` row of the reference's
// kid-hold-6 to 15 vector files at REFERENCE_COMMIT_NEXT (gen-ratings.js, generateRatingRows: a later file's answer wins), then this port's own cases.
section("4n9d rating map", () => {
  try {
    const { generateRatingRows } = require("./gen-ratings");
    const staging = path.join(root, "out", ".roku-deploy-staging", "source");
    const rows = generateRatingRows();
    const generated = path.join(
      root,
      "out",
      "tests",
      "ratingrows.generated.brs",
    );
    fs.mkdirSync(path.dirname(generated), { recursive: true });
    fs.writeFileSync(generated, rows.text);
    const files = [
      "Rating",
      "RulesVocabulary",
      "RatingTablesData",
      "BoardRatings",
      "CountryRatingTables",
      "NoiseTidy",
      "ExplicitLabels",
      "RatingMap",
    ].map((f) => path.join(staging, "core", `${f}.brs`));
    const out = execFileSync(
      path.join(root, "node_modules", ".bin", "brs"),
      [...files, generated, path.join(root, "tests", "ratingmap.test.brs")],
      { cwd: root, encoding: "utf-8", maxBuffer: 64 * 1024 * 1024 },
    );
    const done = /DONE\s+(\d+) checks,\s+(\d+) failed/.exec(out);
    const ran = done !== null ? Number(done[1]) : 0;
    const ok =
      done !== null &&
      Number(done[2]) === 0 &&
      ran >= 30 &&
      !out.includes("FAIL") &&
      rows.maps > 1200 &&
      rows.explicits > 150;
    record(
      "rating map",
      ok,
      ok ? "" : `ran ${ran}: ${out.trim().slice(0, 2000)}`,
    );
  } catch (e) {
    record("rating map", false, `${e.stdout ?? ""}${e.message}`.slice(0, 2000));
  }
});

// The five tiers (core/KidHold.bs) and the grown-up gate (core/GrownUpHold.bs), run against every `tier`, `noMetadata` and
// `tierLimit` row of the reference's kid-hold-6 to 15 vector files.
section("4n9e rating tiers", () => {
  try {
    const { generateTierRows } = require("./gen-ratings");
    const staging = path.join(root, "out", ".roku-deploy-staging", "source");
    const rows = generateTierRows();
    const generated = path.join(root, "out", "tests", "tierrows.generated.brs");
    fs.mkdirSync(path.dirname(generated), { recursive: true });
    fs.writeFileSync(generated, rows.text);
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
      "StudioFold2",
      "Rating",
      "RulesVocabulary",
      "RulesFields",
      "RulesSources",
      "RulesFilters",
      "RulesTiming",
      "RulesOrdering",
      "StudioFold2Gate",
      "RulesDecode",
      "SpreadDayEnd",
      "RulesReader",
      "RuleSnapshot",
      "NameMatch",
      ...holdCoreFiles,
    ].map((f) => path.join(staging, "core", `${f}.brs`));
    const out = execFileSync(
      path.join(root, "node_modules", ".bin", "brs"),
      [
        ...files,
        generated,
        path.join(root, "tests", "pool.helpers.brs"),
        path.join(root, "tests", "ratingtier.test.brs"),
      ],
      { cwd: root, encoding: "utf-8", maxBuffer: 64 * 1024 * 1024 },
    );
    const done = /DONE\s+(\d+) checks,\s+(\d+) failed/.exec(out);
    const ran = done !== null ? Number(done[1]) : 0;
    const ok =
      done !== null &&
      Number(done[2]) === 0 &&
      !out.includes("FAIL") &&
      rows.tier > 200 &&
      rows.noMetadata >= 18 &&
      rows.tierLimit >= 10 &&
      ran >= rows.tier + rows.noMetadata + rows.tierLimit;
    record(
      "rating tiers",
      ok,
      ok ? "" : `ran ${ran}: ${out.trim().slice(0, 4000)}`,
    );
  } catch (e) {
    record("rating tiers", false, String(e.stdout || e.message).slice(0, 4000));
  }
});

// 6c-4. The stand-in's lay-out over its dead block and the run of stand-ins for it (Roku item 6): playback/StandInLay.bs and StandInRun.bs, pure, from Fire's standInsOf and DeadItems.fillIn.
jellyfinSection(
  "4zc4 stand-in run",
  "stand-in run",
  ["core/MsParts", "playback/StandInLay", "playback/StandInRun"],
  "standinrun.test.brs",
  55,
);

// 6c-4. The stand-in's scene hooks, pinned in the source (the scene cannot run headless; the decisions it carries out are tested in "4zc4 stand-in run"): where LiveScene.bs calls LiveStandIn.bs, and the rules that
// the carrying out keeps: a stand-in is never reported and has no transport, an answer is read only from the scene's own task, a piece's failure is the run's and not a dead program's.
section("4zc5 stand-in scene hooks", () => {
  try {
    const dir = path.join(root, "src", "components");
    const scene = fs.readFileSync(path.join(dir, "LiveScene.bs"), "utf-8");
    const xml = fs.readFileSync(path.join(dir, "LiveScene.xml"), "utf-8");
    const glue = fs.readFileSync(path.join(dir, "LiveStandIn.bs"), "utf-8");
    const subOf = (code, name) => {
      const at = code.search(new RegExp(`^(sub|function) ${name}\\(`, "m"));
      return at < 0 ? "" : code.slice(at, code.indexOf("\nend ", at));
    };
    const code = (text) =>
      text
        .split("\n")
        .filter((l) => !/^\s*'/.test(l))
        .join("\n");
    const checks = [
      [
        "the scene has the wait's timer and loads the glue, the time parts, the lay-out and the run",
        /<Timer id="standInTimer" repeat="false" duration="300" \/>/.test(
          xml,
        ) &&
          [
            "components/LiveStandIn",
            "source/core/MsParts",
            "source/playback/StandInLay",
            "source/playback/StandInRun",
          ].every((f) => xml.includes(`pkg:/${f}.bs`)),
      ],
      [
        "init sets the run up before the first task is made, and a new task is watched and the old one unwatched",
        /standInInit\(\)\n\s*newAttempt\(\)/.test(scene) &&
          /standInUnwatch\(m\.task\)/.test(subOf(scene, "newAttempt")) &&
          /m\.task\.observeField\("result", "onLineup"\)\n\s*standInWatch\(m\.task\)/.test(
            subOf(scene, "newAttempt"),
          ) &&
          /^\s*standInDrop\(\)/m.test(subOf(scene, "newAttempt")),
      ],
      [
        "a stand-in piece's failure is the run's: playDead hands it over before it plans a dead program",
        /^sub playDead\(nowMs as double\)\n(\s*'[^\n]*\n)*\s*if standInOnDead\(nowMs\)\n\s*return\n\s*end if/m.test(
          scene,
        ),
      ],
      [
        "the pick is asked only with the card plan, after the slate starts",
        /m\.deadTimer\.control = "start"\n(\s*'[^\n]*\n)*\s*if plan\.action = "card"\n\s*standInBegin\(nowMs\)\n\s*end if/.test(
          subOf(scene, "playDead"),
        ),
      ],
      [
        "an answer that came during the slate is applied after the card is shown",
        /showProblemCard\(\)\n\s*standInAfterSlate\(\)/.test(
          subOf(scene, "onDeadTimer"),
        ),
      ],
      [
        "the end of a stream that played asks the schedule only when it was not a stand-in piece",
        /else if act = "airNow"\n(\s*'[^\n]*\n)*\s*if not standInOnPieceEnd\(\)\n\s*airNow\(m\.air, false\)\n\s*end if/.test(
          subOf(scene, "onVideoState"),
        ),
      ],
      [
        "the run is cleared by a cancelled dead hold, a dropped lineup and a session's end",
        ["cancelDead", "dropLineup", "endSession"].every((n) =>
          /standInClear\(\)/.test(subOf(scene, n)),
        ),
      ],
      [
        "a piece is played from the dead block's slot, its visit is dropped at once (never reported) and it has no transport",
        /what = PlaybackWhat\("play", piece\.id, positionMs, cover\.blockStartMs, cover\.blockEndMs, cover\.blockEndMs\)\n\s*playItem\(session, what, sittingNowMs\(\)\)\n(\s*'[^\n]*\n)*\s*m\.reportVisit = invalid\n\s*dropTransport\(\)/.test(
          subOf(glue, "standInPlay"),
        ),
      ],
      [
        "an answer is read only from the event of the scene's own task, never from the field",
        /isSameNode\(m\.task\)/.test(subOf(glue, "onStandInResult")) &&
          !/m\.task\.standInResult/.test(glue),
      ],
      [
        "the tick settles a run whose block is over, reads the task state with the grace after the scene's own lineup start on the steady clock, and sends only when StandInRunSendStep says so; the wait is Roku's one constant and the timer is armed with every ask",
        /StandInRunBlockOver\(cover, nowMs\)\.kind = "done"\n\s*standInCarryOut\(\{ kind: "done" \}\)\n\s*return/.test(
          subOf(glue, "standInOnTick"),
        ) &&
          /steadyMs = piNowMs\(\)\n\s*taskState = m\.task\.state\n\s*if m\.lineupRunAtMs <> invalid\n\s*if steadyMs - m\.lineupRunAtMs < StandInSentGraceMs\(\)\n\s*taskState = "run"/.test(
            subOf(glue, "standInOnTick"),
          ) &&
          /sendStep = StandInRunSendStep\(cover, taskState, steadyMs\)\n\s*if sendStep = "send"\n\s*StandInRunMarkSent\(cover, steadyMs\)\n\s*m\.task\.standInRequest = StandInRunRequest\(cover\)\n\s*m\.task\.control = "RUN"/.test(
            subOf(glue, "standInOnTick"),
          ) &&
          /StandInGiveUpMs\(\) \/ 1000#/.test(subOf(glue, "standInArm")) &&
          /standInArm\(\)\n\s*standInOnTick\(\)/.test(
            subOf(glue, "standInBegin"),
          ),
      ],
      [
        "a lineup start skipped behind a stand-in request is owed: startLineupTask sets the flag, records its own start, and the run leaving asking (answer, ident, done, clear) rebuilds at once",
        /if standInBusy\(\)\n\s*m\.rebuildWanted = true\n\s*return/.test(
          subOf(scene, "startLineupTask"),
        ) &&
          /m\.lineupRunAtMs = piNowMs\(\)\n\s*m\.task\.control = "RUN"/.test(
            subOf(scene, "startLineupTask"),
          ) &&
          /if m\.rebuildWanted <> true or standInBusy\(\)\n\s*return\n\s*end if\n\s*m\.rebuildWanted = false\n\s*rebuildModel\(0#\)/.test(
            subOf(glue, "standInRelease"),
          ) &&
          /standInRelease\(\)/.test(subOf(glue, "standInClear")) &&
          ["ident", "done", "play"].every((k) =>
            new RegExp(
              `action\\.kind = "${k}"[\\s\\S]*?standInRelease\\(\\)`,
            ).test(subOf(glue, "standInCarryOut")),
          ) &&
          /^\s*standInDrop\(\)/m.test(subOf(scene, "newAttempt")),
      ],
      [
        "an answer for another channel clears the run, and a piece with no session to play on ends it",
        /standInClear\(\)\n\s*return/.test(subOf(glue, "standInApply")) &&
          /if session = invalid\n(\s*'[^\n]*\n)*\s*standInClear\(\)\n\s*return/.test(
            subOf(glue, "standInPlay"),
          ),
      ],
      [
        "an answer is held only when it fits the run's own request (a stale one never overwrites a held one)",
        /answer = event\.getData\(\)\n\s*if not StandInRunAnswerFits\(cover, answer\)\n\s*JfDebugTrace\("standin:stale", invalid, answerIdOf\(answer\)\)\n\s*return\n\s*end if[\s\S]*?if m\.deadPlan <> invalid\n\s*cover\.held = answer/.test(
          subOf(glue, "onStandInResult"),
        ),
      ],
      [
        "the tick applies a held answer once the slate is over or was cancelled, and sends no request while one is held",
        /if cover\.held <> invalid and m\.deadPlan = invalid\n\s*standInAfterSlate\(\)\n\s*return/.test(
          subOf(glue, "standInOnTick"),
        ),
      ],
      [
        "no lineup run is started over a stand-in request with the task: startLineupTask returns first and rebuildModel skips it",
        /^sub startLineupTask\(\)\n(\s*'[^\n]*\n)*\s*if standInBusy\(\)\n\s*m\.rebuildWanted = true\n\s*return\n\s*end if/m.test(
          scene,
        ) &&
          /if m\.task\.state <> "run" and not standInBusy\(\)/.test(
            subOf(scene, "rebuildModel"),
          ),
      ],
      [
        "a stand-in piece that finished without ever playing is a failed piece, from holdFinished",
        /sub holdFinished\(\)\n\s*stopStream\(\)\n(\s*'[^\n]*\n)*\s*if standInOnDead\(sittingNowMs\(\)\)\n\s*return\n\s*end if/.test(
          scene,
        ),
      ],
      [
        "the end of a run with no picture shows a card, not a black screen",
        /else if action\.kind = "done"\n\s*standInStopTimers\(\)\n(\s*'[^\n]*\n)*\s*if not m\.hasStream\n\s*showChannelRest\("Next programme soon"\)/.test(
          subOf(glue, "standInCarryOut"),
        ),
      ],
      [
        "the scene has the one-second tick",
        /<Timer id="standInTick" repeat="true" duration="1" \/>/.test(xml),
      ],
      [
        "only a session's own lineup asks, through StandInRunWanted",
        /StandInRunWanted\(m\.mode, activeSession\(\) <> invalid, m\.air\.blockEndMs, nowMs\)/.test(
          subOf(glue, "standInBegin"),
        ),
      ],
      [
        "the glue prints nothing, holds no token or address and reads no global",
        !/\bprint\b|token|baseUrl|address|m\.global/i.test(code(glue)),
      ],
    ];
    for (const [name, ok] of checks)
      record(name, ok === true, ok ? "" : "not found");
  } catch (e) {
    record("stand-in scene hooks", false, e.message);
  }
});

// Channel marks, the package listing (hotfix): platform/MarkAssets.bs, headless over file system doubles that have only GetDirectoryListing (the method a Streaming Stick has; ListDir does not exist there).
jellyfinSection(
  "4zj mark assets",
  "mark assets",
  ["ui/ChannelMarks", "platform/MarkAssets"],
  "markassets.test.brs",
  10,
);

// 259. The library kept between launches: app/SnapshotCache.bs (the text), app/SnapshotCacheKept.bs and platform/SnapshotCacheFile.bs (the file, over a stand-in io), and JfSnapBuild.
jellyfinSection(
  "4zk kept library",
  "kept library",
  [
    "core/StrictJson",
    "core/StrictJsonBytes",
    "core/CanonicalId",
    "core/U64",
    "core/Primitives",
    "core/U64Decimal",
    "core/Seeds",
    "core/Epochs",
    "core/NameFold",
    "core/StudioFold2",
    "core/Rating",
    "core/RulesVocabulary",
    "core/RulesFields",
    "core/RulesSources",
    "core/RulesFilters",
    "core/RulesTiming",
    "core/RulesOrdering",
    "core/StudioFold2Gate",
    "core/RulesDecode",
    "core/RulesReader",
    "core/RuleSnapshot",
    "core/NameMatch",
    "core/SourceMatcher",
    "core/ItemFilters",
    "core/CeilingCheck",
    "core/KotlinText",
    "core/RatingFacts",
    "core/RatingMap",
    "core/RatingTablesData",
    "core/BoardRatings",
    "core/CountryRatingTables",
    "core/NoiseTidy",
    "core/ExplicitLabels",
    "core/AnimatedFamilySignal",
    "core/KidHold",
    "core/KidBumpList",
    "core/GrownUpHold",
    "core/PoolPolicy",
    "core/PoolEvaluator",
    "core/GroupCollections",
    "core/EpochPool",
    "core/LibraryDefaults",
    "jellyfin/JfAddress",
    "jellyfin/JfAuth",
    "jellyfin/JfErrors",
    "jellyfin/JfDevice",
    "jellyfin/JfRequests",
    "core/CivilDate",
    "jellyfin/JfWire",
    "jellyfin/JfItemsWire",
    "jellyfin/JfTransportParse",
    "jellyfin/JfTransportPlan",
    "jellyfin/JfDebugSignIn",
    "jellyfin/JfSession",
    "jellyfin/JfSnapshotFetch",
    "app/SnapshotCache",
    "app/SnapshotCacheKept",
    "platform/SnapshotCacheFile",
    "platform/RegistryBudget",
    "core/StarterCatalog",
    "core/CatalogData",
    "app/LineupKept",
  ],
  "snapshotcache.test.brs",
  60,
);

// 261. The stand-by screens in Fire's words: ui/StanScreens.bs, pure.
jellyfinSection(
  "4zl stan screens",
  "stan screens",
  ["ui/WelcomeCopy", "ui/StanScreens", "ui/StanHostCopy", "ui/LibraryPicker"],
  "stanscreens.test.brs",
  42,
);

// 337. The library pick's Stan is wired to the cheer and the screen's mode (the scene is not run headlessly).
section("4zl3 library pick stan", () => {
  const scene = fs.readFileSync(
    path.join(root, "src", "components", "LibraryPickerScene.bs"),
    "utf-8",
  );
  record(
    "the library pick cheers on the first pick only, and the change screen has no Stan",
    /m\.stan\.visible = m\.top\.mode <> LibraryPickerModeChange\(\)/.test(
      scene,
    ) &&
      /m\.cheering = m\.stan\.visible and route\.route <> LibraryPickerRouteLoading\(\)/.test(
        scene,
      ) &&
      /StanLibrariesCue\(m\.pk\.phase, m\.cheering\)/.test(scene),
    "the cheer or the change screen's Stan is no longer wired",
  );
});

// The setup screens' headless runs (4zl): `files` cuts what it needs and names the scripts for brs; the test's DONE line must show no failure and pass `enough`.
function runSetupBrs(label, files, enough) {
  try {
    const out = execFileSync(
      path.join(root, "node_modules", ".bin", "brs"),
      files(path.join(root, "out", ".roku-deploy-staging")),
      { cwd: root, encoding: "utf-8" },
    );
    const done = /DONE\s+(\d+) checks,\s+(\d+) failed/.exec(out);
    const ok = done !== null && done[2] === "0" && enough(Number(done[1]));
    record(label, ok, ok ? "" : out.trim().slice(0, 2000));
  } catch (e) {
    record(label, false, `${e.stdout ?? ""}${e.message}`.slice(0, 2000));
  }
}

function writeCut(name, text) {
  const cut = path.join(root, "out", "tests", name);
  fs.mkdirSync(path.dirname(cut), { recursive: true });
  fs.writeFileSync(cut, text);
  return cut;
}

// 337. The library pick's cheer, run: the start of it cut from show(), with onCheerDone and drawStan, from the compiled scene.
section("4zl8 library cheer", () => {
  runSetupBrs(
    "library cheer",
    (staging) => {
      const scene = fs.readFileSync(
        path.join(staging, "components", "LibraryPickerScene.brs"),
        "utf-8",
      );
      const start = scene.match(
        /^ *m\.cheer\.control = "stop"\r?\n[\s\S]*?^ *render\(\)$/m,
      )[0];
      const subs = ["onCheerDone", "drawStan"].map(
        (name) =>
          scene.match(
            new RegExp(`^sub ${name}\\(\\)[\\s\\S]*?^end sub$`, "m"),
          )[0],
      );
      if (
        !/m\.cheer\.observeField\("fire", "onCheerDone"\)/.test(scene) ||
        !/^sub render\(\)[\s\S]*?^ *drawStan\(\)/m.test(scene)
      )
        throw new Error("the cheer's timer or render's drawStan is not wired");
      return [
        path.join(staging, "source", "ui", "LibraryPicker.brs"),
        writeCut(
          "librarycheer.scene.brs",
          [`sub startCheer(route)\n${start}\nend sub`, ...subs].join("\n"),
        ),
        path.join(root, "tests", "librarycheer.test.brs"),
      ];
    },
    (ran) => ran === 6,
  );
});

// 262. The library pick's step marker, run: render cut from the compiled scene.
section("4zl9 library pick step", () => {
  runSetupBrs(
    "library pick step",
    (staging) => {
      const scene = fs.readFileSync(
        path.join(staging, "components", "LibraryPickerScene.brs"),
        "utf-8",
      );
      if (
        !/m\.stepMarker\.text = LibraryPickerStepMarker\(\)/.test(scene) ||
        !/m\.stepMarker = m\.top\.findNode\("step"\)/.test(scene)
      )
        throw new Error("the step marker's label or words are not wired");
      return [
        // The scene's own library scripts, so the model can run.
        ...[
          ...fs
            .readFileSync(
              path.join(root, "src", "components", "LibraryPickerScene.xml"),
              "utf-8",
            )
            .matchAll(/pkg:\/source\/([\w/]+)\.bs/g),
        ].map((m) => path.join(staging, "source", `${m[1]}.brs`)),
        writeCut(
          "librarystep.scene.brs",
          ["render\\(\\)", "spin\\("]
            .map(
              (name) =>
                scene.match(
                  new RegExp(`^sub ${name}[\\s\\S]*?^end sub$`, "m"),
                )[0],
            )
            .join("\n"),
        ),
        path.join(root, "tests", "librarystep.test.brs"),
      ];
    },
    (ran) => ran === 11,
  );
});

// 262b. Change server, run: MainScene opens the server screen and Back returns, cut from the compiled scenes.
section("4zl12 change server", () => {
  runSetupBrs(
    "change server",
    (staging) => {
      const cut = (file, names) => {
        const source = fs.readFileSync(
          path.join(staging, "components", file),
          "utf-8",
        );
        return names.map(
          (name) =>
            source.match(
              new RegExp(
                `^(sub|function) ${name}\\([\\s\\S]*?^end (sub|function)$`,
                "m",
              ),
            )[0],
        );
      };
      const read = (file) =>
        fs.readFileSync(path.join(root, "src", "components", file), "utf-8");
      if (
        !/m\.changeServer\.observeField\("buttonSelected", "onChangeServer"\)/.test(
          read("LiveScene.bs"),
        ) ||
        !/observeField\("changeServerRequested", "onChangeServerRequested"\)/.test(
          read("MainScene.bs"),
        )
      )
        throw new Error("Change server is no longer observed");
      return [
        writeCut(
          "changeserver.scene.brs",
          [
            ...cut("MainScene.brs", ["onChangeServerRequested", "onKeyEvent"]),
            ...cut("SignInScene.brs", [
              "changeServer",
              "typedAddress",
              "sessionBaseUrl",
            ]),
          ].join("\n\n"),
        ),
        path.join(root, "tests", "changeserver.test.brs"),
      ];
    },
    (ran) => ran === 8,
  );
});

// 388. Switch user ends the hidden library pick, so the next one raises its own dialog beacon: cut from the compiled MainScene.
section("4zl15 switch user", () => {
  runSetupBrs(
    "switch user",
    (staging) => {
      const source = fs.readFileSync(
        path.join(staging, "components", "MainScene.brs"),
        "utf-8",
      );
      const cut = ["showSignedIn", "onSignedInExit", "hidePicker"].map(
        (name) =>
          source.match(
            new RegExp(
              `^(sub|function) ${name}\\([\\s\\S]*?^end (sub|function)$`,
              "m",
            ),
          )[0],
      );
      return [
        writeCut("switchuser.scene.brs", cut.join("\n\n")),
        path.join(staging, "source", "app", "DialogBeacon.brs"),
        path.join(root, "tests", "switchuser.test.brs"),
      ];
    },
    (ran) => ran === 5,
  );
});

// 395. Test gaps: a role's Font node, the two task shells and MainScene's beacons, each run.
section("4zl16 font node", () => {
  runSetupBrs(
    "font node",
    (staging) => [
      path.join(staging, "source", "ui", "BrandFonts.brs"),
      path.join(staging, "source", "platform", "FontNode.brs"),
      path.join(root, "tests", "fontnode.test.brs"),
    ],
    (ran) => ran === 2,
  );
});

section("4zl17 task shells", () => {
  runSetupBrs(
    "task shells",
    (staging) => {
      // Both scripts have an init, so one program takes them without it.
      const cut = ["JellyfinTask", "ReportTask"].map((name) =>
        fs
          .readFileSync(
            path.join(staging, "components", `${name}.brs`),
            "utf-8",
          )
          .replace(/^sub init\(\)[\s\S]*?^end sub$/m, ""),
      );
      return [
        writeCut("tasks.scripts.brs", cut.join("\n")),
        path.join(root, "tests", "tasks.test.brs"),
      ];
    },
    (ran) => ran === 8,
  );
});

section("4zl18 main scene beacons", () => {
  runSetupBrs(
    "main scene beacons",
    (staging) => {
      const source = fs.readFileSync(
        path.join(staging, "components", "MainScene.brs"),
        "utf-8",
      );
      const cut = ["onAsking", "endDialogBeacon", "onLiveRendered"].map(
        (name) =>
          source.match(
            new RegExp(
              `^(sub|function) ${name}\\([\\s\\S]*?^end (sub|function)$`,
              "m",
            ),
          )[0],
      );
      return [
        writeCut("mainbeacons.scene.brs", cut.join("\n\n")),
        path.join(staging, "source", "app", "DialogBeacon.brs"),
        path.join(root, "tests", "mainbeacons.test.brs"),
      ];
    },
    (ran) => ran === 5,
  );
});

// 262c. The first sync's cheer, run: cut from the compiled LiveScene.
section("4zl13 first sync cheer", () => {
  runSetupBrs(
    "first sync cheer",
    (staging) => {
      const scene = fs.readFileSync(
        path.join(staging, "components", "LiveScene.brs"),
        "utf-8",
      );
      if (
        !/armRefresh\(\)\s+if m\.firstSync = true then\s+showCheer\(\)/.test(
          scene,
        )
      )
        throw new Error("the first lineup on air no longer cheers");
      if (!/m\.firstSync = not FirstSyncDone\(sessionUserId\(\)\)/.test(scene))
        throw new Error("a first sync is no longer marked, so nothing cheers");
      return [
        path.join(staging, "source", "ui", "SyncScreen.brs"),
        path.join(staging, "source", "ui", "StanHostCopy.brs"),
        path.join(staging, "source", "ui", "WelcomeCopy.brs"),
        writeCut(
          "cheer.scene.brs",
          ["showCheer", "endCheer", "cheerKey"]
            .map(
              (name) =>
                scene.match(
                  new RegExp(
                    `^(sub|function) ${name}\\([\\s\\S]*?^end (sub|function)$`,
                    "m",
                  ),
                )[0],
            )
            .join("\n\n"),
        ),
        path.join(root, "tests", "firstsynccheer.test.brs"),
      ];
    },
    (ran) => ran === 7,
  );
});

// 261. The opening at launch, run: the compiled component script with its nodes and the clock stood in for.
section("4zl14 opening", () => {
  runSetupBrs(
    "opening",
    (staging) => [
      path.join(staging, "components", "StanArtOpening.brs"),
      path.join(root, "tests", "stanopening.test.brs"),
    ],
    (ran) => ran === 10,
  );
});

// 262. Fire's "Can't connect to your server" screen, run: cut from the compiled LiveScene.
section("4zl11 server unreachable", () => {
  runSetupBrs(
    "server unreachable",
    (staging) => {
      const scene = fs.readFileSync(
        path.join(staging, "components", "LiveScene.brs"),
        "utf-8",
      );
      if (
        !/if m\.loadState = "failed" then\s+showUnreachable\(result\.reason\)/.test(
          scene,
        )
      )
        throw new Error("a failed library listing no longer says why");
      return [
        path.join(staging, "source", "ui", "ServerFoundCopy.brs"),
        path.join(staging, "source", "ui", "StanHostCopy.brs"),
        path.join(staging, "source", "ui", "WelcomeCopy.brs"),
        writeCut(
          "unreachable.scene.brs",
          [
            "showUnreachable",
            "hideSyncScreen",
            "unreachableArrow",
            "showFailReason",
          ]
            .map(
              (name) =>
                scene.match(
                  new RegExp(
                    `^(sub|function) ${name}\\([\\s\\S]*?^end (sub|function)$`,
                    "m",
                  ),
                )[0],
            )
            .join("\n\n"),
        ),
        path.join(root, "tests", "unreachable.test.brs"),
      ];
    },
    (ran) => ran === 12,
  );
});

// 361. The snow on a channel change, run: it shows for Fire's least time, then goes when the picture is ready.
section("4zl19 snow least time", () => {
  runSetupBrs(
    "snow least time",
    (staging) => [
      path.join(staging, "components", "SnowArt.brs"),
      path.join(root, "tests", "snowart.test.brs"),
    ],
    (ran) => ran === 9,
  );
});

// 269. The guide panel's fetch for the rested programme, run: the subs cut from the compiled GuideOverlay and LiveScene, which cannot run headlessly as a whole.
section("4zl20 guide panel fetch", () => {
  runSetupBrs(
    "guide panel fetch",
    (staging) => {
      const cut = (file, names) => {
        const text = fs.readFileSync(
          path.join(staging, "components", file),
          "utf-8",
        );
        return names.map(
          (name) =>
            text.match(
              new RegExp(`^sub ${name}\\([\\s\\S]*?^end sub$`, "m"),
            )[0],
        );
      };
      const subs = [
        ...cut("GuideOverlay.brs", ["askAboutRested", "onLogoReady"]),
        ...cut("PanelLogo.brs", ["onSource", "onLoadStatus"]),
        ...cut("LiveScene.brs", [
          "onGuideRested",
          "stopGuideDetails",
          "onGuideDetails",
          "sendGuideDetails",
        ]),
      ];
      return [
        path.join(staging, "source", "ui", "InfoPanel.brs"),
        path.join(staging, "source", "ui", "LogoModel.brs"),
        writeCut(
          "guidefetch.subs.brs",
          subs
            .join("\n")
            .replace(
              'CreateObject("roSGNode", "ItemDetailsTask")',
              "fakeTask()",
            ) + "\n",
        ),
        path.join(root, "tests", "guidefetch.test.brs"),
      ];
    },
    (ran) => ran === 15,
  );
});

// 261. StanArt's sign-off and clock, run: the compiled component script with its nodes stood in for.
section("4zl10 stand-by clock", () => {
  runSetupBrs(
    "stand-by clock",
    (staging) => [
      path.join(staging, "source", "ui", "StanScreens.brs"),
      path.join(staging, "source", "ui", "StanHostCopy.brs"),
      path.join(staging, "components", "StanArt.brs"),
      path.join(root, "tests", "stanart.test.brs"),
    ],
    (ran) => ran === 51,
  );
  // The spark and puff pictures are the size the channel places them by: a PNG's width and height are its bytes 16 to 23.
  const art = fs.readFileSync(
    path.join(root, "src", "components", "StanArt.bs"),
    "utf8",
  );
  for (const [name, side] of [
    ["spark", "StanSparkSide"],
    ["puff", "StanPuffSide"],
  ]) {
    const want = Number(
      art.match(
        new RegExp(`function ${side}\\(\\) as integer\\s+return (\\d+)`),
      )[1],
    );
    const png = fs.readFileSync(
      path.join(root, "src", "images", "stan", `${name}.png`),
    );
    if (png.readUInt32BE(16) !== want || png.readUInt32BE(20) !== want)
      throw new Error(`${name}.png is not ${want} square`);
  }
});

// 357. The flag-to-screen choice of an empty signed-in lineup, run: cut from the compiled LiveScene, which cannot run headlessly as a whole.
section("4zl4 empty lineup screen", () => {
  runSetupBrs(
    "empty lineup screen",
    (staging) => {
      const choice = fs
        .readFileSync(
          path.join(staging, "components", "LiveScene.brs"),
          "utf-8",
        )
        .match(
          /^ *tooSmall = false\n[\s\S]*?showRestStan\("noChannels"[^\n]*\n *end if$/m,
        )[0];
      return [
        path.join(staging, "source", "ui", "StanScreens.brs"),
        writeCut(
          "emptylineup.choice.brs",
          `sub chooseEmptyScreen(result)\n${choice}\nend sub\n`,
        ),
        path.join(root, "tests", "emptylineup.test.brs"),
      ];
    },
    (ran) => ran === 5,
  );
});

// 337. The library pick's rows, run: the collections sentence gets two lines' height.
section("4zl5 library row", () => {
  runSetupBrs(
    "library row",
    (staging) => [
      path.join(staging, "components", "LibraryRow.brs"),
      path.join(staging, "source", "ui", "LibraryPickerCopy.brs"),
      path.join(root, "tests", "libraryrow.test.brs"),
    ],
    (ran) => ran >= 3,
  );
});

// 261. Stan's pictures on the setup screens are in the package (the moods StanHostModel names are tested above).
section("4zl2 setup stan art", () => {
  record(
    "setup Stan art is in the package",
    [
      "stan-awake.png",
      "stan-tuning.png",
      "stan-content.png",
      "stan-lost.png",
      "stan-asleep.png",
      "stan-blink.png",
      "stan-z.png",
      "stan-awake-talk.png",
      "stan-content-talk.png",
      "stan-cheer.png",
      "stan-cheer-talk.png",
      "stan-cheer-wave0.png",
      "stan-cheer-wave1.png",
      "stan-lost-shrug0.png",
      "stan-lost-shrug1.png",
      "stan-tuning-aerial0.png",
      "stan-tuning-aerial1.png",
      "stan-tuning-aerial2.png",
      "stan-tuning-aerial3.png",
      "stan-lost-talk.png",
      "stan-lost-eyes0.png",
      "stan-lost-eyes1.png",
      "stan-lost-eyes2.png",
      "stan-lost-eyes3.png",
      "stan-lost-eyes4.png",
      "bubble.9.png",
      "bubble-tail.png",
    ].every((file) =>
      fs.existsSync(path.join(root, "src", "images", "art", file)),
    ),
  );
});

// 337. The setup screens hide their Stan with themselves, so his doze timer stops: pinned, since their init cannot run headlessly.
section("4zl7 setup stan hides", () => {
  const ok = ["SignInScene", "SignedInScene", "LibraryPickerScene"].every(
    (name) => {
      const scene = fs.readFileSync(
        path.join(root, "src", "components", `${name}.bs`),
        "utf-8",
      );
      return (
        /m\.top\.observeFieldScoped\("visible", "onSceneShown"\)/.test(scene) &&
        /sub onSceneShown\(\)\r?\n *m\.stan\.visible = m\.top\.visible/.test(
          scene,
        )
      );
    },
  );
  const host = fs.readFileSync(
    path.join(root, "src", "components", "StanArtHost.bs"),
    "utf-8",
  );
  record(
    "a hidden setup screen hides its Stan",
    ok && /m\.top\.observeFieldScoped\("visible", "onShown"\)/.test(host),
    ok ? "" : "a scene no longer hides Stan with itself",
  );
});

// 337. StanArtHost's doze and wake rules, run: the compiled component script with its nodes stood in for.
section("4zl6 stan host wake", () => {
  runSetupBrs(
    "stan host wake",
    (staging) => [
      path.join(staging, "source", "ui", "StanHostCopy.brs"),
      path.join(staging, "source", "ui", "WelcomeCopy.brs"),
      path.join(staging, "components", "StanArtHost.brs"),
      path.join(root, "tests", "stanarthost.test.brs"),
    ],
    (ran) => ran === 61,
  );
});

// 262. The Quick Connect screen's words (Fire's quick_connect_*): ui/QuickConnectCopy.bs, pure.
jellyfinSection(
  "4zm2 quick connect copy",
  "quick connect copy",
  ["ui/QuickConnectCopy"],
  "quickconnectcopy.test.brs",
  5,
);

// 262. The Signed-in screen's words (Fire's signed_in_*): ui/SignedInCopy.bs, pure.
jellyfinSection(
  "4zm signed in copy",
  "signed in copy",
  ["ui/SignedInCopy"],
  "signedincopy.test.brs",
  11,
);

// 262. The server-found screen's words (Fire's server_connected_*): ui/ServerFoundCopy.bs, pure.
jellyfinSection(
  "4zn server found copy",
  "server found copy",
  ["ui/ServerFoundCopy"],
  "serverfoundcopy.test.brs",
  75,
);

// 6f-1. The last channel (Roku item 6): app/LastChannel.bs, pure: the previous channel's memory, its target in the lineup and the key. Wired by LiveScene.
jellyfinSection(
  "4zd last channel",
  "last channel",
  ["app/LastChannel"],
  "lastchannel.test.brs",
  24,
);

// 6e-1. The kept paused place (Roku item 6): playback/PausedPlace.bs, pure: the record, its versioned bounded text and its fail-closed validation. Unwired.
jellyfinSection(
  "4ze paused place",
  "paused place",
  [
    "core/U64",
    "core/Primitives",
    "playback/TransportMath",
    "playback/PausedPlace",
  ],
  "pausedplace.test.brs",
  174,
);

// 7w. Instant Resume (#259), pinned in the source: SceneGraph does not run headless, so a device run covers the behaviour.
section("7w instant resume", () => {
  const read = (...parts) =>
    fs.readFileSync(path.join(root, "src", ...parts), "utf-8");
  const manifest = read("manifest");
  record(
    "the manifest asks for Instant Resume, with the state kept in memory",
    /^sdk_instant_resume=1$/m.test(manifest) &&
      /^run_as_process=1$/m.test(manifest),
    "src/manifest",
  );
  const xml = read("components", "MainScene.xml");
  const main = read("components", "MainScene.bs");
  record(
    "MainScene hands suspend and resume to the live scene and signals AppResumeComplete",
    xml.includes('<customization suspendhandler="customSuspend" />') &&
      xml.includes('<customization resumehandler="customResume" />') &&
      main.includes('m.live.callFunc("suspendApp")') &&
      main.includes('m.live.callFunc("resumeApp")') &&
      main.includes('m.top.signalBeacon("AppResumeComplete")'),
    "components/MainScene",
  );
  const live = read("components", "LiveScene.bs");
  const body = (name) =>
    new RegExp(`^sub ${name}\\(\\)([\\s\\S]*?)^end sub`, "m").exec(live)?.[1] ??
    "";
  const suspend = body("suspendApp");
  const resume = body("resumeApp");
  record(
    "suspending stops the picture, its reports and the refresh, and keeps the library and lineup",
    suspend.includes("leaveStream()") &&
      suspend.includes("stopRefresh()") &&
      body("leaveStream").includes("stopStream()") &&
      !/dropLineup|newAttempt|endSession|\.snapshot/.test(suspend + resume),
    "suspendApp",
  );
  record(
    "resuming tunes what is on now and rebuilds, without loading the library",
    resume.includes("emitTuned()") &&
      resume.includes("rebuildModel(0#)") &&
      !/beginLibrary|startLibraryLoad|beginSnapshot/.test(resume),
    "resumeApp",
  );
  record(
    "a fresh kept library is not walked at launch, and an unchanged refresh returns before any rebuild",
    live.includes("m.refreshAtOnce = stale") &&
      /if SyncRefreshSame\(m\.airedDigest, result\.value\.contentDigest\)[\s\S]*?return\s+end if[\s\S]*?startTrial\(/.test(
        live,
      ),
    "LiveScene",
  );
  // Back before the library loads (#259): the key is held, and over the cold-start record the guide opens on the record's hours.
  record(
    "Back is held with no guide, the record draws one, Channels waits for the library, and the idle lock reaches the record",
    live.includes('else if rest = "hold" and m.model = invalid') &&
      body("startKeptTune").includes(
        "m.modelFull = GuideBuildModel(lineup, clockNowMs(), GuideWindowSpanMs())",
      ) &&
      /^sub openChannels\([^\n]*\n(?:(?!^end sub)[\s\S])*?if m\.keptTune then return/m.test(
        live,
      ) &&
      body("onFamilyTimer").includes("applyFamily()") &&
      !body("onFamilyTimer").includes("m.keptTune"),
    "LiveScene",
  );
});

// 7x. The cold-start record in the registry (#259): app/KeptTune.bs and platform/KeptTuneStore.bs, over the stand-in lineup.
jellyfinSection(
  "7x kept tune",
  "cold-start record",
  [
    "ui/GuideModel",
    "ui/ChannelMarks",
    "ui/DemoLineup",
    "platform/RegistryBudget",
    "app/KeptTune",
    "platform/KeptTuneStore",
  ],
  "kepttune.test.brs",
  14,
);

// 4zf. The event that ends the channel (main.bs): app/ExitRequest.bs, pure.
jellyfinSection(
  "4zf exit request",
  "exit request",
  ["app/ExitRequest"],
  "exitrequest.test.brs",
  7,
);

// 4zf2. The welcome screen's words (#262): ui/WelcomeCopy.bs, pure.
jellyfinSection(
  "4zf2 welcome copy",
  "welcome copy",
  ["ui/WelcomeCopy"],
  "welcomecopy.test.brs",
  9,
);

// 4zf3. The per-device viewer settings (#300, #264): platform/ViewerPrefs.bs over a stand-in section.
jellyfinSection(
  "4zf3 viewer settings",
  "viewer settings",
  ["platform/RegistryBudget", "platform/ViewerPrefs"],
  "viewerprefs.test.brs",
  25,
);

// 4zf3b. BrandColor run for real (#300).
jellyfinSection(
  "4zf3b brand colours",
  "brand colours",
  ["ui/BrandColors"],
  "brandcolors.test.brs",
  4,
);

// 4zf3c. Fire's redesign "The set": its palette and type roles.
jellyfinSection(
  "4zf3c set look",
  "set look",
  ["ui/SetColors", "ui/SetFonts"],
  "setlook.test.brs",
  6,
);

// 4zf3d. What the set's shared components work out.
jellyfinSection(
  "4zf3d set parts",
  "set parts",
  ["ui/SetParts"],
  "setparts.test.brs",
  4,
);

// 4zf4. The seasons of catalog 12 (#256): core/Season.bs, pure; not wired until the catalog has seasonal recipes.
jellyfinSection(
  "4zf4 seasons",
  "seasons",
  [
    "core/LineupDefaults",
    "core/Timeline",
    "core/Season",
    "core/CivilDate",
    "jellyfin/JfWire",
  ],
  "season.test.brs",
  39,
);

// 4zf6. The curation's fit score (#256): core/FitScore.bs, pure; not wired until the planner is.
jellyfinSection(
  "4zf6 fit score",
  "fitscore",
  ["core/Timeline", "core/FitScore"],
  "fitscore.test.brs",
  35,
);

// 4zf5. The curation's titles and adult rating signal (#256): core/Titles.bs; not wired until the planner is.
section("4zf5 titles", () => {
  try {
    const staging = path.join(root, "out", ".roku-deploy-staging", "source");
    const files = [
      ...[
        "StrictJson",
        "StrictJsonBytes",
        "CanonicalId",
        "U64",
        "Primitives",
        "U64Decimal",
        "Seeds",
        "Epochs",
        "NameFold",
        "StudioFold2",
        "Rating",
        "RulesVocabulary",
        "RulesFields",
        "RulesSources",
        "RulesFilters",
        "RulesTiming",
        "RulesOrdering",
        "StudioFold2Gate",
        "RulesDecode",
        "SpreadDayEnd",
        "RulesReader",
        "RuleSnapshot",
        "NameMatch",
      ],
      ...holdCoreFiles,
      "Theme",
      "CurationTables",
      "Titles",
    ].map((f) => path.join(staging, "core", `${f}.brs`));
    const out = execFileSync(
      path.join(root, "node_modules", ".bin", "brs"),
      [
        ...files,
        path.join(root, "tests", "pool.helpers.brs"),
        path.join(root, "tests", "titles.test.brs"),
      ],
      { cwd: root, encoding: "utf-8", maxBuffer: 64 * 1024 * 1024 },
    );
    const done = /DONE\s+(\d+) checks,\s+(\d+) failed/.exec(out);
    const ran = done !== null ? Number(done[1]) : 0;
    const ok =
      done !== null &&
      Number(done[2]) === 0 &&
      ran >= 68 &&
      !out.includes("FAIL");
    record("titles", ok, ok ? "" : `ran ${ran}: ${out.trim().slice(0, 4000)}`);
  } catch (e) {
    record("titles", false, `${e.stdout ?? ""}${e.message}`.slice(0, 2000));
  }
});

// 4zf7. The curation (#256): core/Curation.bs and CurationLanes.bs; not wired until the planner is.
section("4zf7 curation", () => {
  try {
    const staging = path.join(root, "out", ".roku-deploy-staging", "source");
    const names = [
      ...[
        "StrictJson",
        "StrictJsonBytes",
        "CanonicalId",
        "U64",
        "Primitives",
        "U64Decimal",
        "Seeds",
        "Epochs",
        "NameFold",
        "StudioFold2",
        "Rating",
        "RulesVocabulary",
        "RulesFields",
        "RulesSources",
        "RulesFilters",
        "RulesTiming",
        "RulesOrdering",
        "StudioFold2Gate",
        "RulesDecode",
        "SpreadDayEnd",
        "RulesReader",
        "RuleSnapshot",
        "NameMatch",
      ],
      ...holdCoreFiles,
      "Theme",
      "CurationTables",
      "Titles",
      "Timeline",
      "EpochPool",
      "SchedSettings",
      "SourceMatcher",
      "Orderings",
      "Recipe",
      "FitScore",
      "CurationDefaults",
      "CurationLanes",
      "Curation",
    ];
    const files = [...new Set(names)].map((f) =>
      path.join(staging, "core", `${f}.brs`),
    );
    const out = execFileSync(
      path.join(root, "node_modules", ".bin", "brs"),
      [
        ...files,
        path.join(root, "tests", "pool.helpers.brs"),
        path.join(root, "tests", "curation.helpers.brs"),
        path.join(root, "tests", "curation.test.brs"),
      ],
      { cwd: root, encoding: "utf-8", maxBuffer: 64 * 1024 * 1024 },
    );
    const done = /DONE\s+(\d+) checks,\s+(\d+) failed/.exec(out);
    const ran = done !== null ? Number(done[1]) : 0;
    const ok =
      done !== null &&
      Number(done[2]) === 0 &&
      ran >= 115 &&
      !out.includes("FAIL");
    record(
      "curation",
      ok,
      ok ? "" : `ran ${ran}: ${out.trim().slice(0, 4000)}`,
    );
  } catch (e) {
    record("curation", false, `${e.stdout ?? ""}${e.message}`.slice(0, 2000));
  }
});

// 4zf9. The planner's first choice (#256): core/PlannerSelection.bs; not wired until the catalog moves to 32.
section("4zf9 planner first choice", () => {
  try {
    const staging = path.join(root, "out", ".roku-deploy-staging", "source");
    const names = [
      ...lineupCoreFiles,
      "Season",
      "ChannelBounds",
      "Titles",
      "Timeline",
      "FitScore",
      "CurationTables",
      "CurationDefaults",
      "CurationLanes",
      "Curation",
      "CurationSelection",
      "PlannerSelection",
      "LineupPlanner",
    ];
    const files = [...new Set(names)].map((f) =>
      path.join(staging, "core", `${f}.brs`),
    );
    const out = execFileSync(
      path.join(root, "node_modules", ".bin", "brs"),
      [
        ...files,
        path.join(staging, "core", "CivilDate.brs"),
        path.join(staging, "jellyfin", "JfWire.brs"),
        path.join(root, "tests", "pool.helpers.brs"),
        path.join(root, "tests", "curation.helpers.brs"),
        path.join(root, "tests", "planner.test.brs"),
      ],
      { cwd: root, encoding: "utf-8", maxBuffer: 64 * 1024 * 1024 },
    );
    const done = /DONE\s+(\d+) checks,\s+(\d+) failed/.exec(out);
    const ran = done !== null ? Number(done[1]) : 0;
    const ok =
      done !== null &&
      Number(done[2]) === 0 &&
      ran >= 56 &&
      !out.includes("FAIL");
    record(
      "planner first choice",
      ok,
      ok ? "" : `ran ${ran}: ${out.trim().slice(0, 4000)}`,
    );
  } catch (e) {
    record(
      "planner first choice",
      false,
      `${e.stdout ?? ""}${e.message}`.slice(0, 2000),
    );
  }
});

// 4zf8. The curation's selection (#256): core/CurationSelection.bs; not wired until the planner is.
section("4zf8 selection", () => {
  try {
    const staging = path.join(root, "out", ".roku-deploy-staging", "source");
    const names = [
      ...[
        "StrictJson",
        "StrictJsonBytes",
        "CanonicalId",
        "U64",
        "Primitives",
        "U64Decimal",
        "Seeds",
        "Epochs",
        "NameFold",
        "StudioFold2",
        "Rating",
        "RulesVocabulary",
        "RulesFields",
        "RulesSources",
        "RulesFilters",
        "RulesTiming",
        "RulesOrdering",
        "StudioFold2Gate",
        "RulesDecode",
        "SpreadDayEnd",
        "RulesReader",
        "RuleSnapshot",
        "NameMatch",
      ],
      ...holdCoreFiles,
      "Theme",
      "CurationTables",
      "Titles",
      "Timeline",
      "EpochPool",
      "SchedSettings",
      "SourceMatcher",
      "Orderings",
      "Recipe",
      "FitScore",
      "CurationDefaults",
      "CurationLanes",
      "Curation",
      "CurationSelection",
    ];
    const files = [...new Set(names)].map((f) =>
      path.join(staging, "core", `${f}.brs`),
    );
    const out = execFileSync(
      path.join(root, "node_modules", ".bin", "brs"),
      [
        ...files,
        path.join(root, "tests", "pool.helpers.brs"),
        path.join(root, "tests", "curation.helpers.brs"),
        path.join(root, "tests", "selection.test.brs"),
      ],
      { cwd: root, encoding: "utf-8", maxBuffer: 64 * 1024 * 1024 },
    );
    const done = /DONE\s+(\d+) checks,\s+(\d+) failed/.exec(out);
    const ran = done !== null ? Number(done[1]) : 0;
    const ok =
      done !== null &&
      Number(done[2]) === 0 &&
      ran >= 96 &&
      !out.includes("FAIL");
    record(
      "selection",
      ok,
      ok ? "" : `ran ${ran}: ${out.trim().slice(0, 4000)}`,
    );
  } catch (e) {
    record("selection", false, `${e.stdout ?? ""}${e.message}`.slice(0, 2000));
  }
});

// 4zg. The program info on the live screen (Roku item 6, 6f-2b part 1): ui/InfoPanel.bs, pure, over the guide model's own details. The panel and the scene wiring are part 2.
jellyfinSection(
  "4zg info panel",
  "info panel",
  [
    "ui/ChannelMarks",
    "ui/GuideModel",
    "ui/InfoPanel",
    "playback/TransportMath",
    "playback/LiveTransport",
  ],
  "infopanel.test.brs",
  92,
);

jellyfinSection(
  "9r playback reporting watch ledger",
  "playback reporting watch ledger",
  ["playback/WatchLedger"],
  "watchledger.test.brs",
  31,
);

jellyfinSection(
  "9s playback reporting worker",
  "playback reporting worker",
  ["playback/WatchLedger", "playback/ReportWorker"],
  "reportworker.test.brs",
  42,
);

jellyfinSection(
  "9t playback reporting pause and lifecycle",
  "playback reporting pause and lifecycle",
  ["playback/WatchLedger", "playback/ReportWorker"],
  "reportworkerpaused.test.brs",
  45,
);

jellyfinSection(
  "9u playback reporting visit",
  "playback reporting visit",
  ["playback/ReportVisit"],
  "reportvisit.test.brs",
  9,
);

jellyfinSection(
  "9v pause and seek arithmetic",
  "pause and seek arithmetic",
  ["playback/TransportMath"],
  "transportmath.test.brs",
  47,
);

jellyfinSection(
  "9w pause and seek on a live channel",
  "pause and seek on a live channel",
  ["playback/TransportMath", "playback/LiveTransport"],
  "livetransport.test.brs",
  80,
);

jellyfinSection(
  "7a jellyfin address",
  "jellyfin address",
  ["jellyfin/JfAddress"],
  "jfaddress.test.brs",
  250,
);

jellyfinSection(
  "7b jellyfin auth header",
  "jellyfin auth header",
  ["jellyfin/JfAddress", "jellyfin/JfAuth"],
  "jfauth.test.brs",
  100,
);

jellyfinSection(
  "7c jellyfin errors",
  "jellyfin errors",
  ["jellyfin/JfAddress", "jellyfin/JfErrors"],
  "jferrors.test.brs",
  90,
);

jellyfinSection(
  "7d jellyfin requests and stream urls",
  "jellyfin requests and stream urls",
  [
    "core/StrictJson",
    "core/CanonicalId",
    "core/NameFold",
    "core/StudioFold2",
    "jellyfin/JfAddress",
    "jellyfin/JfAuth",
    "jellyfin/JfErrors",
    "jellyfin/JfDevice",
    "jellyfin/JfRequests",
    "core/CivilDate",
    "jellyfin/JfWire",
    "jellyfin/JfItemsWire",
  ],
  "jfrequests.test.brs",
  314,
);

jellyfinSection(
  "7d2 jellyfin playback reporting calls",
  "jellyfin playback reporting calls",
  [
    "core/StrictJson",
    "core/CanonicalId",
    "core/NameFold",
    "core/StudioFold2",
    "jellyfin/JfAddress",
    "jellyfin/JfAuth",
    "jellyfin/JfErrors",
    "jellyfin/JfDevice",
    "jellyfin/JfRequests",
    "core/CivilDate",
    "jellyfin/JfWire",
    "jellyfin/JfItemsWire",
    "jellyfin/JfReportWire",
    "jellyfin/JfTransportPlan",
    "jellyfin/JfDebugSignIn",
    "jellyfin/JfTransportParse",
  ],
  "jfreport.test.brs",
  33,
);

jellyfinSection(
  "7e jellyfin sign-in, probe and library parsers",
  "jellyfin sign-in, probe and library parsers",
  [
    "core/StrictJson",
    "core/CanonicalId",
    "core/NameFold",
    "core/StudioFold2",
    "core/RulesVocabulary",
    "core/LibraryDefaults",
    "jellyfin/JfAddress",
    "jellyfin/JfAuth",
    "jellyfin/JfErrors",
    "jellyfin/JfDevice",
    "jellyfin/JfRequests",
    "core/CivilDate",
    "jellyfin/JfWire",
    "jellyfin/JfItemsWire",
  ],
  "jfwire.test.brs",
  100,
);

jellyfinSection(
  "7f jellyfin item, series and playback parsers",
  "jellyfin item, series and playback parsers",
  [
    "core/StrictJson",
    "core/CanonicalId",
    "core/NameFold",
    "core/StudioFold2",
    "jellyfin/JfAddress",
    "jellyfin/JfAuth",
    "jellyfin/JfErrors",
    "jellyfin/JfDevice",
    "jellyfin/JfRequests",
    "core/CivilDate",
    "jellyfin/JfWire",
    "jellyfin/JfItemsWire",
  ],
  "jfitems.test.brs",
  334,
);

jellyfinSection(
  "7g jellyfin answers into the pool",
  "jellyfin answers into the pool",
  [
    "core/StrictJson",
    "core/StrictJsonBytes",
    "core/CanonicalId",
    "core/U64",
    "core/Primitives",
    "core/U64Decimal",
    "core/Seeds",
    "core/Epochs",
    "core/NameFold",
    "core/StudioFold2",
    "core/Rating",
    "core/RulesVocabulary",
    "core/RulesFields",
    "core/RulesSources",
    "core/RulesFilters",
    "core/RulesTiming",
    "core/RulesOrdering",
    "core/StudioFold2Gate",
    "core/RulesDecode",
    "core/RulesReader",
    "core/RuleSnapshot",
    "core/NameMatch",
    "core/SourceMatcher",
    "core/ItemFilters",
    "core/CeilingCheck",
    "core/KotlinText",
    "core/RatingFacts",
    "core/RatingMap",
    "core/RatingTablesData",
    "core/BoardRatings",
    "core/CountryRatingTables",
    "core/NoiseTidy",
    "core/ExplicitLabels",
    "core/AnimatedFamilySignal",
    "core/KidHold",
    "core/KidBumpList",
    "core/GrownUpHold",
    "core/PoolPolicy",
    "core/PoolEvaluator",
    "core/GroupCollections",
    "core/EpochPool",
    "jellyfin/JfAddress",
    "jellyfin/JfAuth",
    "jellyfin/JfErrors",
    "jellyfin/JfDevice",
    "jellyfin/JfRequests",
    "core/CivilDate",
    "jellyfin/JfWire",
    "jellyfin/JfItemsWire",
  ],
  "jfsnapshot.test.brs",
  25,
);

jellyfinSection(
  "7h jellyfin transport plan",
  "jellyfin transport plan",
  [
    "core/StrictJson",
    "core/CanonicalId",
    "core/NameFold",
    "core/StudioFold2",
    "jellyfin/JfAddress",
    "jellyfin/JfAuth",
    "jellyfin/JfErrors",
    "jellyfin/JfDevice",
    "jellyfin/JfRequests",
    "core/CivilDate",
    "jellyfin/JfWire",
    "jellyfin/JfItemsWire",
    "jellyfin/JfReportWire",
    "jellyfin/JfTransportPlan",
    "jellyfin/JfTransportParse",
    "jellyfin/JfDebugSignIn",
  ],
  "jftransport.test.brs",
  100,
);

// The reason a stick gives for a failed transfer must reach JfTransportFailureOf, or the plain-http fallback (#72) is silently off.
section("7h2 transport failure reason", () => {
  const task = fs.readFileSync(
    path.join(root, "src", "source", "platform", "TaskTransfer.bs"),
    "utf-8",
  );
  record(
    "a failed transfer is classified with its reason",
    task.includes("JfTransportFailureOf(code, event.getFailureReason())"),
  );
});

// The test stubs `choose`, so the line that hands the details to the dialog is pinned here.
section("7i2 sign-in details line", () => {
  const scene = fs.readFileSync(
    path.join(root, "src", "components", "SignInScene.bs"),
    "utf-8",
  );
  record(
    "a failed sign-in's details line reaches the dialog",
    scene.includes("dialog.message = withNotice(message, details)"),
  );
});

jellyfinSection(
  "7i jellyfin session and sign-in",
  "jellyfin session and sign-in",
  [
    "core/StrictJson",
    "core/CanonicalId",
    "core/NameFold",
    "core/StudioFold2",
    "jellyfin/JfAddress",
    "jellyfin/JfAuth",
    "jellyfin/JfErrors",
    "jellyfin/JfDevice",
    "jellyfin/JfRequests",
    "core/CivilDate",
    "jellyfin/JfWire",
    "jellyfin/JfItemsWire",
    "jellyfin/JfTransportPlan",
    "jellyfin/JfDebugSignIn",
    "jellyfin/JfSession",
    "jellyfin/JfSignIn",
    "platform/RegistryBudget",
    "platform/SessionStore",
  ],
  "jfsession.test.brs",
  95,
);

jellyfinSection(
  "7m jellyfin quick connect flow",
  "jellyfin quick connect flow",
  [
    "core/StrictJson",
    "core/CanonicalId",
    "core/NameFold",
    "core/StudioFold2",
    "jellyfin/JfAddress",
    "jellyfin/JfAuth",
    "jellyfin/JfErrors",
    "jellyfin/JfDevice",
    "jellyfin/JfRequests",
    "core/CivilDate",
    "jellyfin/JfWire",
    "jellyfin/JfQuickConnectFlow",
  ],
  "jfquickconnect.test.brs",
  75,
);

jellyfinSection(
  "7j jellyfin debug sign-in",
  "jellyfin debug sign-in",
  [
    "core/StrictJson",
    "core/CanonicalId",
    "core/NameFold",
    "core/StudioFold2",
    "jellyfin/JfAddress",
    "jellyfin/JfAuth",
    "jellyfin/JfErrors",
    "jellyfin/JfDevice",
    "jellyfin/JfRequests",
    "core/CivilDate",
    "jellyfin/JfWire",
    "jellyfin/JfItemsWire",
    "jellyfin/JfTransportPlan",
    "jellyfin/JfDebugSignIn",
  ],
  "jfdebugsignin.test.brs",
  40,
);

jellyfinSection(
  "7l jellyfin snapshot fetch",
  "jellyfin snapshot fetch",
  [
    "core/StrictJson",
    "core/StrictJsonBytes",
    "core/CanonicalId",
    "core/U64",
    "core/Primitives",
    "core/U64Decimal",
    "core/Seeds",
    "core/Epochs",
    "core/NameFold",
    "core/StudioFold2",
    "core/Rating",
    "core/RulesVocabulary",
    "core/RulesFields",
    "core/RulesSources",
    "core/RulesFilters",
    "core/RulesTiming",
    "core/RulesOrdering",
    "core/StudioFold2Gate",
    "core/RulesDecode",
    "core/RulesReader",
    "core/RuleSnapshot",
    "core/NameMatch",
    "core/SourceMatcher",
    "core/ItemFilters",
    "core/CeilingCheck",
    "core/KotlinText",
    "core/RatingFacts",
    "core/RatingMap",
    "core/RatingTablesData",
    "core/BoardRatings",
    "core/CountryRatingTables",
    "core/NoiseTidy",
    "core/ExplicitLabels",
    "core/AnimatedFamilySignal",
    "core/KidHold",
    "core/KidBumpList",
    "core/GrownUpHold",
    "core/PoolPolicy",
    "core/PoolEvaluator",
    "core/GroupCollections",
    "core/EpochPool",
    "core/LibraryDefaults",
    "app/SnapshotCache",
    "app/SnapshotDelta",
    "jellyfin/JfAddress",
    "jellyfin/JfAuth",
    "jellyfin/JfErrors",
    "jellyfin/JfDevice",
    "jellyfin/JfRequests",
    "core/CivilDate",
    "jellyfin/JfWire",
    "jellyfin/JfItemsWire",
    "jellyfin/JfTransportParse",
    "jellyfin/JfTransportPlan",
    "jellyfin/JfDebugSignIn",
    "jellyfin/JfSession",
    "jellyfin/JfSnapshotFetch",
    "playback/PlaybackUrl",
  ],
  "jfsnapshotfetch.test.brs",
  25,
);

// 7h3. Roku blocks publishing a channel that calls InitClientCertificates from 1 April 2027 (#159).
section("7h3 no client certificates", () => {
  const calls = fs
    .readdirSync(path.join(root, "src"), { recursive: true })
    .filter((name) => /\.(bs|brs|xml)$/.test(name))
    .filter((name) =>
      /initClientCertificates/i.test(
        fs.readFileSync(path.join(root, "src", name), "utf-8"),
      ),
    );
  record("no client certificates", calls.length === 0, calls.join(", "));
});

// The debug-only sign-in allowance (docs/debug-signin.md) is one compile-time switch, off in the committed manifest, and named by
// `#if` in the two components that use it and nowhere else.
section("7k debug sign-in is off by default", () => {
  const manifest = fs.readFileSync(path.join(root, "src", "manifest"), "utf-8");
  const lines = manifest
    .split(/\r?\n/)
    .filter((l) => l.startsWith("bs_const="));
  record(
    "the committed manifest sets SB_DEBUG_SIGNIN false",
    lines.length === 1 && lines[0].trim() === "bs_const=SB_DEBUG_SIGNIN=false",
    lines.join(" | "),
  );
  const bsconfigText = fs.readFileSync(
    path.join(root, "bsconfig.json"),
    "utf-8",
  );
  const bsconfig = JSON.parse(bsconfigText);
  record(
    "bsconfig.json has no manifest or bs_const override",
    !("manifest" in bsconfig) && !/bs_const/.test(bsconfigText),
    "bsconfig.json overrides the manifest",
  );
  const users = [];
  const walk = (dir) => {
    for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
      const full = path.join(dir, entry.name);
      if (entry.isDirectory()) walk(full);
      else if (/\.(bs|brs|xml)$/.test(entry.name))
        if (
          /^\s*#\s*(if|elseif|else\s+if|const)\b.*SB_DEBUG_SIGNIN/m.test(
            fs.readFileSync(full, "utf-8"),
          )
        )
          users.push(path.relative(path.join(root, "src"), full));
    }
  };
  walk(path.join(root, "src"));
  const allowed = [
    "components/SignInScene.bs",
    "source/jellyfin/JfDebug.bs",
    "source/main.bs",
    "source/jellyfin/JfTransportPlan.bs",
  ].sort();
  const found = users
    .filter((f) => f.endsWith(".bs") || f.endsWith(".brs"))
    .sort();
  record(
    "only JfTransportPlan.bs, SignInScene.bs, JfDebug.bs and main.bs use SB_DEBUG_SIGNIN in a #if, #elseif or #const",
    JSON.stringify(found) === JSON.stringify(allowed),
    found.join(", "),
  );
  // The pool policy is never defaulted in production (kid-hold-6, Vega #215): PoolEvaluate (the rules-format `open` reference, for the vectors
  // and tests), PoolPolicyOpen and an "open" string literal are named by no file of src/ (.bs, .brs and component XML) except where they are
  // defined, so no channel can run under the reading where Approved ranks with G, and a caller that forgot a policy cannot get it. Comments
  // are removed outside string literals only (an apostrophe inside a string is not a comment).
  const stripComments = (text) => {
    let out = "";
    let inString = false;
    for (let i = 0; i < text.length; i++) {
      const c = text[i];
      if (inString) {
        out += c;
        if (c === '"') inString = false;
        if (c === "\n") inString = false;
      } else if (c === '"') {
        inString = true;
        out += c;
      } else if (c === "'") {
        while (i < text.length && text[i] !== "\n") i++;
        out += "\n";
      } else out += c;
    }
    return out.replace(/^\s*rem\b.*$/gim, "");
  };
  // Any LAN device can send launch arguments by ECP (issue 144): only a debug build may read the demo ones. Launch arguments reach
  // Main() alone, so main.bs names them nowhere outside its one #if, and no other file reads them off an `args`.
  const names = "(streamUrl|streamFormat|startOffsetMs|syntheticLibrary)";
  const mainCode = stripComments(
    fs.readFileSync(path.join(root, "src", "source", "main.bs"), "utf-8"),
  );
  const blocks = [
    ...mainCode.matchAll(
      /^[ \t]*#if SB_DEBUG_SIGNIN[ \t]*$[\s\S]*?^[ \t]*#end if/gm,
    ),
  ].map((m) => m[0]);
  const release = blocks.reduce(
    (text, block) => text.replace(block, ""),
    mainCode,
  );
  const otherReaders = [];
  const argsScan = (dir) => {
    for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
      const full = path.join(dir, entry.name);
      if (entry.isDirectory()) argsScan(full);
      else if (/\.(bs|brs|xml)$/.test(entry.name) && entry.name !== "main.bs")
        if (
          new RegExp(`\\bargs\\s*(\\.|\\[\\s*")\\s*${names}\\b`, "i").test(
            stripComments(fs.readFileSync(full, "utf-8")),
          )
        )
          otherReaders.push(path.relative(path.join(root, "src"), full));
    }
  };
  argsScan(path.join(root, "src", "source"));
  argsScan(path.join(root, "src", "components"));
  record(
    "the demo launch arguments are read only inside main.bs's #if SB_DEBUG_SIGNIN, and DeepLinkFrom(args) is outside it",
    blocks.length === 1 &&
      !/#\s*(else|if\b[\s\S]*#\s*if\b)/i.test(blocks[0]) &&
      new RegExp(`args\\.${names}`, "i").test(blocks[0]) &&
      !new RegExp(names, "i").test(release) &&
      /DeepLinkFrom\(args\)/.test(release) &&
      otherReaders.length === 0,
    `a demo launch argument is readable in a release build, or the deep link is not: ${otherReaders.join(", ")}`,
  );
  const policyUsers = [];
  const policyScan = (dir) => {
    for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
      const full = path.join(dir, entry.name);
      if (entry.isDirectory()) policyScan(full);
      else if (/\.(bs|brs|xml)$/.test(entry.name)) {
        const raw = fs.readFileSync(full, "utf-8");
        const text = /\.xml$/.test(entry.name) ? raw : stripComments(raw);
        const literal = /\.xml$/.test(entry.name) ? /(?!)/ : /"open"/i;
        if (
          /\bPoolEvaluate\s*\(|\bPoolPolicyOpen\b/.test(text) ||
          literal.test(text)
        )
          policyUsers.push(path.relative(path.join(root, "src"), full));
      }
    }
  };
  policyScan(path.join(root, "src"));
  record(
    "no source but PoolEvaluator.bs and PoolPolicy.bs names the open policy or PoolEvaluate",
    JSON.stringify(policyUsers.sort()) ===
      JSON.stringify([
        "source/core/PoolEvaluator.bs",
        "source/core/PoolPolicy.bs",
      ]),
    policyUsers.join(", "),
  );
  // A file that calls another must not be loaded without it: RatingFacts.bs calls RatingMap.bs (RatingMapLevelOf, in RatingFactsOf) and KidHold.bs calls
  // KidBumpList.bs (KidBumpListLists, in KidHoldTierOf), or a rating's level, or a tier, would be a runtime error (or, in a list that omits it, silently
  // untested). Every component XML and every file list of this runner that names the one also names the other.
  const missingNeeded = [];
  // The names are built from pieces so that this array is not itself counted as a file list of the scan below.
  const needed = [
    ["Rating" + "Facts", "Rating" + "Map"],
    ["Kid" + "Hold", "Kid" + "BumpList"],
  ];
  const xmlDir = path.join(root, "src", "components");
  for (const name of fs.readdirSync(xmlDir)) {
    if (!name.endsWith(".xml")) continue;
    const text = fs.readFileSync(path.join(xmlDir, name), "utf-8");
    for (const [caller, callee] of needed)
      if (
        new RegExp(`core/${caller}\\.bs`).test(text) &&
        !new RegExp(`core/${callee}\\.bs`).test(text)
      )
        missingNeeded.push(`components/${name} lacks ${callee}`);
  }
  const runnerText = fs.readFileSync(__filename, "utf-8");
  const listsFound = needed.map(() => 0);
  for (const m of runnerText.matchAll(/\[([^\[\]]*?)\]/gs)) {
    needed.forEach(([caller, callee], k) => {
      if (!new RegExp(`"(?:core/)?${caller}"`).test(m[1])) return;
      listsFound[k]++;
      if (!new RegExp(`"(?:core/)?${callee}"`).test(m[1]))
        missingNeeded.push(
          `a file list near line ${runnerText.slice(0, m.index).split("\n").length} lacks ${callee}`,
        );
    });
  }
  record(
    "everything that loads RatingFacts or KidHold also loads RatingMap or KidBumpList (component XML and runner file lists)",
    missingNeeded.length === 0 && listsFound[0] >= 4 && listsFound[1] >= 3,
    missingNeeded.join(", ") ||
      `only ${listsFound.join(" and ")} runner lists name them`,
  );
  // The bump list matches by code point: a BrightScript `=` on text folds case on a device (the interpreter's does not, so no headless test can see it), so
  // KidBumpList.bs compares keys and ids with RulesStrEq only, never with `=` or `<>` on a provider id.
  const bumpText = stripComments(
    fs.readFileSync(
      path.join(root, "src", "source", "core", "KidBumpList.bs"),
      "utf-8",
    ),
  );
  record(
    "KidBumpList.bs compares provider ids with RulesStrEq, never with = or <>",
    /RulesStrEq\(have\[j\], wanted\[i\]\)/.test(bumpText) &&
      /RulesStrEq\(have\[j \+ 1\], wanted\[i \+ 1\]\)/.test(bumpText) &&
      !/(have|wanted)\[[^\]]*\]\s*(=|<>)\s*(have|wanted)\[/.test(bumpText),
    "a provider id is compared with a folding operator",
  );
  // The provider id cleaners compare keys by code point too: PoolProviderIdsOf (RuleSnapshot.bs) and JfProviderIdsOfEntries (JfItemsWire.bs) use RulesStrEq and
  // JfSame, never `=` or `<>` on a key (a device's `=` folds case, the interpreter's does not), and JfProviderIdsOf reads the object by its keys(), not by looking a
  // fixed key up (an associative-array lookup folds case on a device only).
  const functionText = (file, name) => {
    const text = stripComments(
      fs.readFileSync(path.join(root, "src", "source", file), "utf-8"),
    );
    const at = text.indexOf(`function ${name}(`);
    const end = text.indexOf("end function", at);
    return at < 0 || end < 0 ? "" : text.slice(at, end);
  };
  const poolIds = functionText("core/RuleSnapshot.bs", "PoolProviderIdsOf");
  const jfEntries = functionText(
    "jellyfin/JfItemsWire.bs",
    "JfProviderIdsOfEntries",
  );
  const jfIds = functionText("jellyfin/JfItemsWire.bs", "JfProviderIdsOf");
  const folding =
    /\b(key|engine|entries\[[^\]]*\])\s*(=|<>)\s*(key|engine|entries|ids)\b/;
  record(
    "source tripwire: the provider id cleaners compare keys with RulesStrEq or JfSame and read the object by keys() (the mixed-case tests carry the real assurance)",
    poolIds.length > 0 &&
      jfEntries.length > 0 &&
      jfIds.length > 0 &&
      /RulesStrEq\(key, engine\)/.test(poolIds) &&
      /JfSame\(JfLowerAscii\(entries\[i\]\), engine\)/.test(jfEntries) &&
      !folding.test(poolIds) &&
      !folding.test(jfEntries) &&
      /ids\.keys\(\)/.test(jfIds) &&
      !/doesExist|lookup\(/.test(jfIds),
    "a provider id key is compared with a folding operator or looked up by name",
  );
  // Roku persists the session and the viewer's channel choices only: no file or registry write of src/ mentions a series or a provider id, so no stored form
  // carries (or could keep stale) the ids the bump list reads. A source that writes and also names one fails here, and whoever adds a cache decides its key.
  const writers = [];
  const writerScan = (dir) => {
    for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
      const full = path.join(dir, entry.name);
      if (entry.isDirectory()) writerScan(full);
      else if (/\.(bs|brs)$/.test(entry.name)) {
        const text = stripComments(fs.readFileSync(full, "utf-8"));
        if (
          /roRegistrySection|WriteAsciiFile|\.Write\s*\(|\.Flush\s*\(/i.test(
            text,
          ) &&
          /providerIds|ProviderIds/.test(text)
        )
          writers.push(path.relative(path.join(root, "src"), full));
      }
    }
  };
  writerScan(path.join(root, "src"));
  record(
    "no source that writes the registry or a file names provider ids",
    writers.length === 0,
    writers.join(", "),
  );
  // The ceiling's Approved reading is a decision of the policy, never a literal: every call of PoolPassesCeiling in src/ passes its fourth argument
  // from PoolPolicyApprovedIsUnrated(...) or a variable, so no call site can fix Approved at rank 0 (or at unrated) by writing true or false.
  const ceilingCalls = [];
  const ceilingScan = (dir) => {
    for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
      const full = path.join(dir, entry.name);
      if (entry.isDirectory()) ceilingScan(full);
      else if (/\.(bs|brs)$/.test(entry.name)) {
        const text = stripComments(fs.readFileSync(full, "utf-8"));
        for (const m of text.matchAll(/\bPoolPassesCeiling\s*\(/g)) {
          // The definition says `as boolean`; a call's arguments are read up to the matching parenthesis.
          let depth = 1;
          let i = m.index + m[0].length;
          const args = [];
          let current = "";
          let quoted = false;
          for (; i < text.length && depth > 0; i++) {
            const c = text[i];
            if (c === '"') quoted = !quoted;
            if (!quoted && c === "(") depth++;
            if (!quoted && c === ")") depth--;
            if (depth === 0) break;
            if (!quoted && depth === 1 && c === ",") {
              args.push(current.trim());
              current = "";
            } else current += c;
          }
          args.push(current.trim());
          if (/\bas\s+\w+/i.test(args[args.length - 1])) continue;
          ceilingCalls.push({
            file: path.relative(path.join(root, "src"), full),
            args,
          });
        }
      }
    }
  };
  ceilingScan(path.join(root, "src"));
  const badCalls = ceilingCalls.filter(
    (c) => c.args.length !== 4 || /^(true|false)$/i.test(c.args[3]),
  );
  record(
    "every PoolPassesCeiling call in src/ passes the Approved reading from the policy, never a literal",
    ceilingCalls.length >= 2 && badCalls.length === 0,
    badCalls.map((c) => `${c.file}(${c.args.join(", ")})`).join("; ") ||
      `only ${ceilingCalls.length} calls found`,
  );
  // The sign-in preset (debug-preset.json) is read in one place, SignInScene.bs's debugPreset(), inside its #if SB_DEBUG_SIGNIN block,
  // and packaged by scripts/build.js only for a debug build; no other source names it.
  const presetUsers = [];
  const presetScan = (dir) => {
    for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
      const full = path.join(dir, entry.name);
      if (entry.isDirectory()) presetScan(full);
      else if (fs.readFileSync(full, "utf-8").includes("debug-preset"))
        presetUsers.push(path.relative(path.join(root, "src"), full));
    }
  };
  presetScan(path.join(root, "src"));
  const sceneText = fs.readFileSync(
    path.join(root, "src", "components", "SignInScene.bs"),
    "utf-8",
  );
  const presetBlock =
    /#if SB_DEBUG_SIGNIN\s*\n([\s\S]*?)#end if/.exec(
      sceneText.slice(sceneText.indexOf("function debugPreset(")),
    ) || [];
  record(
    "only SignInScene.bs reads debug-preset.json, inside its #if SB_DEBUG_SIGNIN block",
    JSON.stringify(presetUsers) ===
      JSON.stringify(["components/SignInScene.bs"]) &&
      presetBlock.length > 1 &&
      presetBlock[1].includes('ReadAsciiFile("pkg:/debug-preset.json")') &&
      sceneText.split('ReadAsciiFile("pkg:/debug-preset.json")').length === 2,
    presetUsers.join(", "),
  );
  // JfDebug.bs may use the constant for one thing only: its #if block holds a single `print line` (the trace of fixed words and
  // numbers), so it can never reach the sign-in allowance.
  const debugText = fs.readFileSync(
    path.join(root, "src", "source", "jellyfin", "JfDebug.bs"),
    "utf-8",
  );
  const debugBlocks = [
    ...debugText.matchAll(/#if SB_DEBUG_SIGNIN\s*\n([\s\S]*?)#end if/g),
  ].map((m) => m[1].trim());
  // The three exit-evidence subs (JfDebugKey, JfDebugGuideAction, JfDebugUpdateFinish): their blocks are an ALLOWLIST of lines (a string literal or fixed-word assignment, a call of the pure JfDebugKeyWord or JfDebugKeyReason, a boolean branch, or one JfDebugTrace call
  // whose stage is a literal plus JfDebugWord of a plain name and whose failure is invalid or { reason: JfDebugWord(<name>) }), with a second-layer deny list; no #else or #elseif anywhere in the file (code there would run in a release build).
  const traceBlockLine = (line) =>
    /^[a-z][A-Za-z]* = "[A-Za-z]*"$/.test(line) ||
    /^[a-z][A-Za-z]* = JfDebugKeyWord\([a-z][A-Za-z]*\)$/.test(line) ||
    /^[a-z][A-Za-z]* = JfDebugKeyReason\([a-z][A-Za-z]*, [a-z][A-Za-z]*, [a-z][A-Za-z]*\)$/.test(
      line,
    ) ||
    /^(if|else if) [a-z][A-Za-z]*$/.test(line) ||
    line === "else" ||
    line === "end if" ||
    /^JfDebugTrace\("[a-z]+:[a-z]+:" \+ JfDebugWord\([a-z][A-Za-z]*\), (invalid|\{ reason: JfDebugWord\([a-z][A-Za-z]*\) \}), 0\)$/.test(
      line,
    );
  const traceBlockDeny =
    /\bprint\b|session|token|password|baseUrl|address|url|host|global|lookup|\bm\.|JfDebugSignIn|ReadAsciiFile|CreateObject|username/i;
  const debugCode = debugText.replace(/^\s*'.*$/gm, "");
  const traceSubs = ["JfDebugKey", "JfDebugGuideAction", "JfDebugUpdateFinish"];
  const traceSubBlocks = traceSubs.map((name) => {
    const at = debugCode.search(new RegExp(`^sub ${name}\\(`, "m"));
    const text = debugCode.slice(at, debugCode.indexOf("\nend sub", at));
    return [...text.matchAll(/#if SB_DEBUG_SIGNIN\s*\n([\s\S]*?)#end if/g)].map(
      (m) => m[1],
    );
  });
  const traceBlockLines = traceSubBlocks.flat().flatMap((block) =>
    block
      .split("\n")
      .map((l) => l.trim())
      .filter((l) => l !== ""),
  );
  // The BODIES of the three stand-in type-word functions (they sit outside any #if and build the printed text): every code line is one of a fixed allowlist (fixed-word assignments, type(...) of the
  // request key or table field, count(), the for each over the literal key list, a call of JfDebugTypeName, a return of a fixed word or of the built word), under the same deny list.
  const wordLine = (line) =>
    [
      /^function JfDebug(PartTypeWord\(request as object\)|TypeName\(value as dynamic\)|TableTypeWord\(table as dynamic\)) as string$/,
      /^end (function|if|for)$/,
      /^word = ""$/,
      /^word = word \+ "[IFDX]"$/,
      /^for each key in \["blockStartHi", "blockStartLo", "lengthHi", "lengthLo"\]$/,
      /^kind = type\((request\[key\]|value)\)$/,
      /^(if|else if) kind = "[A-Za-z]+"( or kind = "[A-Za-z]+")*$/,
      /^else$/,
      /^if value = invalid$/,
      /^return "[A-Za-z]+"$/,
      /^return word$/,
      /^(created|deleted) = "none"$/,
      /^if type\(table\) = "roAssociativeArray"$/,
      /^if type\(table\.(created|deleted)\) = "roArray"$/,
      /^if table\.(created|deleted)\.count\(\) > 0$/,
      /^(created|deleted) = JfDebugTypeName\(table\.(created|deleted)\[0\]\)$/,
      /^return "created" \+ created \+ "deleted" \+ deleted$/,
    ].some((re) => re.test(line));
  const wordBodies = ["PartTypeWord", "TypeName", "TableTypeWord"].map(
    (name) => {
      const at = debugCode.search(
        new RegExp(`^function JfDebug${name}\\(`, "m"),
      );
      return at < 0
        ? ""
        : debugCode.slice(at, debugCode.indexOf("\nend function", at) + 13);
    },
  );
  const wordLines = wordBodies.flatMap((b) =>
    b
      .split("\n")
      .map((l) => l.trim())
      .filter((l) => l !== ""),
  );
  record(
    "JfDebug.bs stand-in type-word functions hold only allowlisted lines (fixed words, type(), count(), no print, session, token, address, url, host, global, lookup, m., file or object)",
    wordBodies.every((b) => b !== "") &&
      wordLines.length > 20 &&
      wordLines.every((l) => wordLine(l) && !traceBlockDeny.test(l)),
    JSON.stringify(
      wordLines.filter((l) => !wordLine(l) || traceBlockDeny.test(l)),
    ),
  );
  record(
    "JfDebug.bs uses SB_DEBUG_SIGNIN only around the one print of its trace line, the three exit-evidence subs the stand-in type traces (JfDebugStandInTypes, pinned to exact lines) and JfDebugOn (return true), whose blocks are an allowlist of fixed-word lines (no print, session, token, address, url, host, global, lookup, m., file or object), with no #else or #elseif",
    debugBlocks.length === 6 &&
      // The sixth is JfDebugOn: a debug build answers true, and nothing else.
      debugBlocks[5] === "return true" &&
      debugBlocks[0].trim() === "print JfDebugLine(stage, failure, code)" &&
      // The fifth block is JfDebugStandInTypes (stand-in debug types), pinned to exactly these lines: two traces of fixed-word type letters and type names, no request or table contents.
      debugBlocks[4]
        .split("\n")
        .map((l) => l.trim())
        .join("\n") ===
        [
          'JfDebugTrace("standin:task:parttype", { reason: JfDebugPartTypeWord(request) }, invalid)',
          "if table <> invalid",
          'JfDebugTrace("standin:task:tabletype", { reason: JfDebugTableTypeWord(table) }, invalid)',
          "end if",
        ].join("\n") &&
      traceSubBlocks.every((blocks) => blocks.length === 1) &&
      traceBlockLines.length > 3 &&
      traceBlockLines.every(
        (l) => traceBlockLine(l) && !traceBlockDeny.test(l),
      ) &&
      !/#else|#elseif/i.test(debugCode),
    JSON.stringify(
      traceBlockLines.filter(
        (l) => !traceBlockLine(l) || traceBlockDeny.test(l),
      ),
    ),
  );
  // The debug profile is built in one place only: the one call of JfDebugSignInProfile( outside its own file is inside the
  // `#if SB_DEBUG_SIGNIN` block of JfTransportPlan.bs, so no other path can ask for it.
  const callSites = [];
  const scan = (dir) => {
    for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
      const full = path.join(dir, entry.name);
      if (entry.isDirectory()) scan(full);
      else if (/\.(bs|brs|xml)$/.test(entry.name)) {
        const lines = fs.readFileSync(full, "utf-8").split(/\r?\n/);
        let inside = false;
        lines.forEach((line, i) => {
          if (/^\s*#\s*if\s+SB_DEBUG_SIGNIN\b/.test(line)) inside = true;
          else if (/^\s*#\s*(end\s*if|endif)\b/.test(line)) inside = false;
          else if (/^\s*#\s*(else|elseif|else\s+if)\b/.test(line))
            inside = false;
          const code = line.replace(/'.*$/, "");
          if (
            /JfDebugSignInProfile\s*\(/.test(code) &&
            !/^\s*(function|sub)\s/i.test(code)
          )
            callSites.push({
              file: path.relative(path.join(root, "src"), full),
              line: i + 1,
              inside,
            });
        });
      }
    }
  };
  scan(path.join(root, "src"));
  record(
    "the only call site of JfDebugSignInProfile( is inside the #if SB_DEBUG_SIGNIN block in JfTransportPlan.bs",
    callSites.length === 1 &&
      callSites[0].file ===
        path.join("source", "jellyfin", "JfTransportPlan.bs") &&
      callSites[0].inside === true,
    JSON.stringify(callSites),
  );
});
// 7s. SignInScene's password gate, run headlessly: the compiled scene script with its device edges (dialogs, tasks, app info, the build's
// transport profile) taken out, so tests/signinpassword.test.brs can stand in for them and drive the steps in either profile.
section("7s sign-in password gate", () => {
  try {
    const staging = path.join(root, "out", ".roku-deploy-staging");
    const cut = (rel, names, as) => {
      let text = fs.readFileSync(path.join(staging, rel), "utf-8");
      for (const name of names) {
        const found = new RegExp(
          `^(sub|function) ${name}\\([\\s\\S]*?^end \\1$`,
          "m",
        );
        if (!found.test(text)) throw new Error(`${rel} has no ${name}`);
        text = text.replace(found, "");
      }
      const out = path.join(root, "out", "tests", as);
      fs.mkdirSync(path.dirname(out), { recursive: true });
      fs.writeFileSync(out, text);
      return out;
    };
    const xml = fs.readFileSync(
      path.join(root, "src", "components", "SignInScene.xml"),
      "utf-8",
    );
    const files = [...xml.matchAll(/pkg:\/source\/([\w/]+)\.bs/g)].map((m) =>
      m[1] === "jellyfin/JfTransportPlan"
        ? cut(
            `source/${m[1]}.brs`,
            ["JfBuildTransportProfile"],
            "signin.plan.brs",
          )
        : path.join(staging, "source", `${m[1]}.brs`),
    );
    const scene = cut(
      "components/SignInScene.brs",
      ["startTask", "askText", "choose", "appIdentity"],
      "signin.scene.brs",
    );
    // The one node signOut makes cannot be made here.
    fs.writeFileSync(
      scene,
      fs
        .readFileSync(scene, "utf-8")
        .replace('CreateObject("roSGNode", "KeptClearTask")', "{}")
        // No registry under brs: the slot's clear is tested in tests/kepttune.test.brs.
        .replace("KeptTuneClear()", ""),
    );
    files.push(scene, path.join(root, "tests", "signinpassword.test.brs"));
    // SignedInScene's key handler alone, renamed so that it can sit beside SignInScene's.
    const signedInKey = path.join(root, "out", "tests", "signedin.key.brs");
    fs.writeFileSync(
      signedInKey,
      fs
        .readFileSync(
          path.join(staging, "components", "SignedInScene.brs"),
          "utf-8",
        )
        .match(/^function onKeyEvent\([\s\S]*?^end function$/m)[0]
        .replace("onKeyEvent", "signedInKey"),
    );
    files.push(signedInKey);
    const out = execFileSync(
      path.join(root, "node_modules", ".bin", "brs"),
      files,
      { cwd: root, encoding: "utf-8" },
    );
    const done = /DONE\s+(\d+) checks,\s+(\d+) failed/.exec(out);
    const ran = done !== null ? Number(done[1]) : 0;
    const ok =
      done !== null &&
      Number(done[2]) === 0 &&
      ran >= 16 &&
      !out.includes("FAIL");
    record(
      "sign-in password gate",
      ok,
      ok ? "" : `ran ${ran}: ${out.trim().slice(0, 2000)}`,
    );
  } catch (e) {
    record(
      "sign-in password gate",
      false,
      `${e.stdout ?? ""}${e.message}`.slice(0, 2000),
    );
  }
});

// 6. The UI's pure logic (src/source/ui), run headlessly: the stand-in lineup, then the guide model. SceneGraph components cannot run
// under brs, so only these pure files are tested here; the screens are checked on a device (docs/spikes/device-checklist.md).
// Each test file prints one FAIL line per failed check and a DONE line; a minimum count guards against a test that stops early.
function runUiTest(label, testFile, minimumChecks) {
  try {
    const staging = path.join(
      root,
      "out",
      ".roku-deploy-staging",
      "source",
      "ui",
    );
    const out = execFileSync(
      path.join(root, "node_modules", ".bin", "brs"),
      [
        path.join(staging, "GuideModel.brs"),
        path.join(staging, "ChannelMarks.brs"),
        path.join(staging, "ChannelPlays.brs"),
        path.join(staging, "DemoLineup.brs"),
        path.join(staging, "LogoModel.brs"),
        path.join(root, "tests", testFile),
      ],
      { cwd: root, encoding: "utf-8" },
    );
    const done = /DONE\s+(\d+) checks,\s+(\d+) failed/.exec(out);
    const ran = done !== null ? Number(done[1]) : 0;
    const ok =
      done !== null &&
      Number(done[2]) === 0 &&
      ran >= minimumChecks &&
      !out.includes("FAIL");
    record(label, ok, ok ? "" : `ran ${ran}: ${out.trim().slice(0, 2000)}`);
  } catch (e) {
    record(label, false, `${e.stdout ?? ""}${e.message}`.slice(0, 2000));
  }
}

section("6 demo lineup", () => {
  runUiTest("demo lineup", "demolineup.test.brs", 300);
});

section("6b guide model", () => {
  runUiTest("guide model", "guidemodel.test.brs", 478);
  // The scene and the guide overlay can't run headless: pin the two places `holds` passes through them.
  const scenePart = (name) =>
    fs.readFileSync(path.join(root, "src", "components", name), "utf-8");
  record(
    "the Up next banner goes over a break and a trouble card, holds until the programme, and goes with a new stream",
    /showChannelOffAir\(\)\s+end if\s+showUpNextBanner\(\)/.test(
      scenePart("LiveScene.bs"),
    ) &&
      /showChannelTrouble\(\)\s+showUpNextBanner\(\)/.test(
        scenePart("LiveScene.bs"),
      ) &&
      /if m\.banner\.info\.label = GuideUpNextLabel\(\) then m\.banner\.visible = false/.test(
        scenePart("LiveScene.bs"),
      ) &&
      /m\.flag\.text = GuideUpNextLabel\(\)\) and info\.doesExist\("holdMs"\)/.test(
        scenePart("ChannelBanner.bs"),
      ),
    "the Up next banner is not shown, not held or not removed",
  );
  record(
    "what a channel holds reaches the About sheet and the guide's channel box",
    /built\.channels\.push\(\{[^}]*holds: channel\.lookup\("holds"\)/.test(
      scenePart("LiveScene.bs"),
    ) &&
      /ChannelHoldingsText\(boxRow\.lookup\("holds"\)\)/.test(
        scenePart("GuideOverlay.bs"),
      ),
    "holds is dropped on the way to a screen",
  );
  record(
    "gone libraries stop the picture until a walk reads them again, and a new load forgets them",
    /gone = SyncLibrariesAfter\(m\.librariesGone, result\)\s+if gone <> m\.librariesGone\s+m\.librariesGone = gone\s+airNow\(invalid, true\)\s+end if/.test(
      scenePart("LiveScene.bs"),
    ) &&
      /if m\.librariesGone\s+bannerTuneOver\(\)\s+stopStream\(\)\s+m\.blockTimer\.control = "stop"\s+m\.air = invalid\s+showRestStan\("noLibraries"[^\n]*\n\s+return/.test(
        scenePart("LiveScene.bs"),
      ) &&
      /resetSyncNow\(\)\s+m\.librariesGone = false\s+dropLineup\(\)/.test(
        scenePart("LiveScene.bs"),
      ),
    "the picture does not stop, stay stopped or come back with the libraries",
  );
  record(
    "with no libraries the guide draws its line over an empty model, not the old grid",
    /if m\.top\.noLibraries then return GuideBuildModel\(\{ channels: \[\], items: \{\} \}/.test(
      scenePart("GuideOverlay.bs"),
    ) &&
      !/Guide(StateOpen|StateRefresh|StateReturned|StateKey)\(m\.top\.model/.test(
        scenePart("GuideOverlay.bs"),
      ) &&
      /m\.guide\.noLibraries = m\.librariesGone/.test(
        scenePart("LiveScene.bs"),
      ) &&
      scenePart("GuideOverlay.bs").includes("GuideNoLibrariesText()") &&
      fs
        .readFileSync(
          path.join(root, "src", "source", "ui", "GuideModel.bs"),
          "utf-8",
        )
        .includes(
          "None of this TV's libraries are available. Choose them in Settings, Libraries.",
        ),
    "the guide still shows programmes it cannot play",
  );
  record(
    "a watched channel that leaves the lineup plays its show out, then holds NOW ON before the neighbour",
    /m\.channel = previous\s+lost = false/.test(scenePart("LiveScene.bs")) &&
      /nowMs = realMs \+ m\.driftMs\s+if departStep\(nowMs\) then return/.test(
        scenePart("LiveScene.bs"),
      ) &&
      /armBlockTimer\(nowMs, nowMs \+ GuideDepartHoldMs\(\)\)/.test(
        scenePart("LiveScene.bs"),
      ) &&
      /m\.channel = invalid\s+m\.departed = invalid/.test(
        scenePart("LiveScene.bs"),
      ),
    "the channel switches at once, or the card is skipped or never leaves",
  );
  // GuideBandOf repeats three of Recipe.bs's ranges (the guide's components do not load it): they must stay the same.
  const read = (...parts) =>
    fs.readFileSync(path.join(root, "src", "source", ...parts), "utf-8");
  const recipe = read("core", "Recipe.bs");
  const guide = read("ui", "ChannelMarks.bs");
  const same = ["kids", "family", "teen"].every((band) => {
    const [, first, last] = new RegExp(
      `"${band}"\\)\\s+return \\{ first: (\\d+), last: (\\d+) \\}`,
    ).exec(recipe);
    return (
      guide.includes(`n <= ${last} then return`) &&
      guide.includes(`"${first}-${last}"`)
    );
  });
  record(
    "the guide's band ranges are RecipeBandNumbers'",
    same,
    "GuideBandOf differs from Recipe.bs",
  );
});

// 6c. The Jellyfin playback content and the "what to play now" decisions (src/source/playback/). It uses StrictId from the core and
// GuideWhatsOn from the UI model, so those files are loaded with it.
section("6c playback", () => {
  try {
    const staging = path.join(root, "out", ".roku-deploy-staging", "source");
    const out = execFileSync(
      path.join(root, "node_modules", ".bin", "brs"),
      [
        path.join(staging, "core", "CanonicalId.brs"),
        path.join(staging, "ui", "ChannelMarks.brs"),
        path.join(staging, "ui", "GuideModel.brs"),
        path.join(staging, "ui", "ChannelPlays.brs"),
        path.join(staging, "playback", "PlaybackUrl.brs"),
        path.join(staging, "playback", "PlaybackOnAir.brs"),
        path.join(root, "tests", "playback.test.brs"),
      ],
      { cwd: root, encoding: "utf-8" },
    );
    const done = /DONE\s+(\d+) checks,\s+(\d+) failed/.exec(out);
    const ran = done !== null ? Number(done[1]) : 0;
    const ok =
      done !== null &&
      Number(done[2]) === 0 &&
      ran >= 347 &&
      !out.includes("FAIL");
    record(
      "playback",
      ok,
      ok ? "" : `ran ${ran}: ${out.trim().slice(0, 2000)}`,
    );
  } catch (e) {
    record("playback", false, `${e.stdout ?? ""}${e.message}`.slice(0, 2000));
  }
});

// 6d. Which task results the live scene may act on (src/source/app/ResultGate.bs): stale revision, wrong mode or load state, a sign-out.
section("6d result gate", () => {
  try {
    const staging = path.join(root, "out", ".roku-deploy-staging", "source");
    const out = execFileSync(
      path.join(root, "node_modules", ".bin", "brs"),
      [
        path.join(staging, "app", "ResultGate.brs"),
        path.join(root, "tests", "resultgate.test.brs"),
      ],
      { cwd: root, encoding: "utf-8" },
    );
    const done = /DONE\s+(\d+) checks,\s+(\d+) failed/.exec(out);
    const ran = done !== null ? Number(done[1]) : 0;
    const ok =
      done !== null &&
      Number(done[2]) === 0 &&
      ran >= 25 &&
      !out.includes("FAIL");
    record(
      "result gate",
      ok,
      ok ? "" : `ran ${ran}: ${out.trim().slice(0, 2000)}`,
    );
  } catch (e) {
    record(
      "result gate",
      false,
      `${e.stdout ?? ""}${e.message}`.slice(0, 2000),
    );
  }
});

section("6v first channel", () => {
  runSetupBrs(
    "first channel",
    (staging) => [
      path.join(staging, "source", "core", "Rating.brs"),
      path.join(staging, "source", "app", "FirstChannel.brs"),
      path.join(staging, "source", "core", "CanonicalId.brs"),
      path.join(staging, "source", "platform", "AccountKey.brs"),
      path.join(staging, "source", "platform", "RegistryBudget.brs"),
      path.join(staging, "source", "platform", "LastChannelStore.brs"),
      path.join(staging, "source", "ui", "GuideModel.brs"),
      path.join(root, "tests", "firstchannel.test.brs"),
    ],
    (ran) => ran === 20,
  );
});

// 6w. A held Up or Down on live TV: the pure state (ui/HeldKey.bs) and, as source pins, the scene's use of it.
section("6w held key", () => {
  runSetupBrs(
    "held key",
    (staging) => {
      const source = fs.readFileSync(
        path.join(staging, "components", "LiveScene.brs"),
        "utf-8",
      );
      const subs = ["onSettled", "startHold", "onHeld", "endHold"].map(
        (name) =>
          source.match(
            new RegExp(`^sub ${name}\\([\\s\\S]*?^end sub$`, "m"),
          )[0],
      );
      return [
        path.join(staging, "source", "ui", "HeldKey.brs"),
        writeCut("heldkey.subs.brs", subs.join("\n") + "\n"),
        path.join(root, "tests", "heldkey.test.brs"),
      ];
    },
    (ran) => ran === 16,
  );
  const scene = fs.readFileSync(
    path.join(root, "src", "components", "LiveScene.bs"),
    "utf-8",
  );
  record(
    "held key: Up and Down hold, a press or the release ends it, and nothing tunes while it is down",
    /HeldKeyAction\(m\.held, key, press\)\s+if held = "swallow" then return true\s+if held = "release" or held = "end" then endHold\(\)\s+if held = "release" then return true/.test(
      scene,
    ) &&
      /flip\(key\)\s+if m\.channel <> invalid then startHold\(key\)/.test(
        scene,
      ) &&
      /if HeldKeySettled\(m\.held\) then emitTuned\(\)/.test(scene) &&
      /not m\.top\.isInFocusChain\(\)\s+endHold\(\)/.test(scene),
  );
  runSetupBrs(
    "held key in the guide",
    (staging) => {
      const source = fs.readFileSync(
        path.join(staging, "components", "GuideOverlay.brs"),
        "utf-8",
      );
      const subs = ["gridArrow", "startHold", "onHeld", "endHold"].map(
        (name) =>
          source.match(
            new RegExp(
              `^(sub|function) ${name}\\([\\s\\S]*?^end (sub|function)$`,
              "m",
            ),
          )[0],
      );
      return [
        path.join(staging, "source", "ui", "HeldKey.brs"),
        writeCut("heldguide.subs.brs", subs.join("\n") + "\n"),
        path.join(root, "tests", "heldguide.test.brs"),
      ];
    },
    (ran) => ran === 8,
  );
  const guide = fs.readFileSync(
    path.join(root, "src", "components", "GuideOverlay.bs"),
    "utf-8",
  );
  record(
    "held key: a grid arrow holds in the guide, waits at the last row, and ends with the guide",
    /if handled and gridArrow\(key\) then startHold\(key\)/.test(guide) &&
      /not m\.heldAtEnd and GuideStepWraps\(/.test(guide) &&
      /stopReset\(\)\s+endHold\(\)/.test(guide),
  );
  runSetupBrs(
    "held key in Channels",
    (staging) => {
      const source = fs.readFileSync(
        path.join(staging, "components", "ChannelsOverlay.brs"),
        "utf-8",
      );
      const subs = ["onKeyEvent", "sendKey", "onHeld", "endHold"].map(
        (name) =>
          source.match(
            new RegExp(
              `^(sub|function) ${name}\\([\\s\\S]*?^end (sub|function)$`,
              "m",
            ),
          )[0],
      );
      return [
        path.join(staging, "source", "ui", "HeldKey.brs"),
        writeCut("heldchannels.subs.brs", subs.join("\n") + "\n"),
        path.join(root, "tests", "heldchannels.test.brs"),
      ];
    },
    (ran) => ran === 9,
  );
  const channels = fs.readFileSync(
    path.join(root, "src", "components", "ChannelsOverlay.bs"),
    "utf-8",
  );
  record(
    "held key: Up and Down hold in Channels, wait for the last view, and end with the screen",
    /if key = "up" or key = "down"\s+m\.held\.key = key/.test(channels) &&
      /if not m\.awaiting then sendKey\(m\.held\.key\)/.test(channels) &&
      /if task = invalid then endHold\(\)/.test(channels),
  );
});

// 6k. Deep links: which launch args or input messages ask for a channel, and which one (source/app/DeepLink.bs), headless.
section("6k deep link", () => {
  try {
    const staging = path.join(root, "out", ".roku-deploy-staging", "source");
    const out = execFileSync(
      path.join(root, "node_modules", ".bin", "brs"),
      [
        path.join(staging, "app", "DeepLink.brs"),
        path.join(root, "tests", "deeplink.test.brs"),
      ],
      { cwd: root, encoding: "utf-8" },
    );
    const done = /DONE\s+(\d+) checks,\s+(\d+) failed/.exec(out);
    const ran = done !== null ? Number(done[1]) : 0;
    const ok =
      done !== null &&
      Number(done[2]) === 0 &&
      ran >= 30 &&
      !out.includes("FAIL");
    record(
      "deep link",
      ok,
      ok ? "" : `ran ${ran}: ${out.trim().slice(0, 2000)}`,
    );
  } catch (e) {
    record("deep link", false, `${e.stdout ?? ""}${e.message}`.slice(0, 2000));
  }
  // The wiring that SceneGraph cannot run here: the manifest key Roku needs for a link while the channel runs, and main.bs taking both
  // the launch args and the roInputEvent through DeepLinkFrom (comments stripped).
  const manifestText = fs.readFileSync(
    path.join(root, "src", "manifest"),
    "utf-8",
  );
  const mainText = fs
    .readFileSync(path.join(root, "src", "source", "main.bs"), "utf-8")
    .replace(/^\s*'.*$/gm, "");
  record(
    "manifest sets supports_input_launch=1",
    /^supports_input_launch=1\s*$/m.test(manifestText),
    "supports_input_launch=1 is missing from src/manifest",
  );
  record(
    "main.bs sends launch args and roInputEvent through DeepLinkFrom",
    /DeepLinkFrom\(args\)/.test(mainText) &&
      /kind = "roInputEvent"/.test(mainText) &&
      /DeepLinkFrom\(msg\.getInfo\(\)\)/.test(mainText) &&
      /CreateObject\("roInput"\)/.test(mainText) &&
      /input\.setMessagePort\(port\)/.test(mainText) &&
      (mainText.match(/scene\.deepLink = link/g) || []).length === 2,
    "main.bs does not parse both the launch args and the input event with DeepLinkFrom, on the message port, into scene.deepLink",
  );
  // #261: the opening is for a launch with no deep link; `link` is read only after the launch args are parsed.
  record(
    "main.bs plays the opening only on a launch with no deep link",
    /link = invalid\s+if type\(args\) = "roAssociativeArray"[\s\S]*link = DeepLinkFrom\(args\)[\s\S]*if link = invalid\s+scene\.createChild\("StanArtOpening"\)\.play = true\s+end if\s+while true/.test(
      mainText,
    ) && (mainText.match(/StanArtOpening/g) || []).length === 1,
    "main.bs adds StanArtOpening on a deep-link launch, before the launch args are read, or more than once",
  );
  // LiveScene's side, anchored to the routines: a link never outlives its session, never tunes under a dialog or to the channel already
  // on, and tunes after the settle timer (a flood of input events costs one stream start).
  const liveText = fs
    .readFileSync(path.join(root, "src", "components", "LiveScene.bs"), "utf-8")
    .replace(/^\s*'.*$/gm, "");
  const liveBody = (name) => {
    const at = liveText.search(new RegExp(`^sub ${name}\\(`, "m"));
    return at < 0 ? "" : liveText.slice(at, liveText.indexOf("\nend sub", at));
  };
  const onLink = liveBody("onDeepLink");
  const endSessionText = liveBody("endSession");
  const onLineupText = liveBody("onLineup");
  const clearAt = endSessionText.indexOf("m.pendingLink = invalid");
  record(
    "LiveScene: a pending deep link is cleared at sign-out (before the signed-in early return), needs a session, and is taken once by the first lineup",
    clearAt >= 0 &&
      clearAt < endSessionText.indexOf('if m.mode = "session"') &&
      /activeSession\(\) = invalid/.test(onLink) &&
      /DeepLinkFind\(m\.order, m\.pendingLink\)/.test(onLineupText) &&
      /m\.pendingLink = invalid[\s\S]*previous = invalid and linked <> invalid/.test(
        onLineupText,
      ),
    "onDeepLink, endSession or onLineup no longer keep a link to its session and its first tune",
  );
  record(
    "LiveScene: a deep link tunes after the settle timer, not for the channel already on, and restarts the lineup after closing Channels",
    /found\.id = m\.channel\.id/.test(onLink) &&
      /m\.settleTimer\.control = "start"/.test(onLink) &&
      !/emitTuned\(\)/.test(onLink) &&
      /m\.task\.state <> "run"/.test(onLink) &&
      !/getScene\(\)\.dialog/.test(onLink),
    "onDeepLink no longer debounces, skips the current channel or restarts the lineup",
  );
  const mainSceneText = fs
    .readFileSync(path.join(root, "src", "components", "MainScene.bs"), "utf-8")
    .replace(/^\s*'.*$/gm, "");
  const mainBody = (name) => {
    const at = mainSceneText.search(new RegExp(`^sub ${name}\\(`, "m"));
    return at < 0
      ? ""
      : mainSceneText.slice(at, mainSceneText.indexOf("\nend sub", at));
  };
  const linkGate = mainBody("onDeepLink");
  record(
    "MainScene drops a deep link while its Sign out dialog is up, tracks that dialog on every close path, and ends it when it leaves the live scene",
    /m\.signOutDialog <> invalid[\s\S]*return[\s\S]*m\.live\.deepLink = m\.top\.deepLink/.test(
      linkGate,
    ) &&
      /observeFieldScoped\("wasClosed", "onSignOutClosed"\)/.test(
        mainBody("askSignOut"),
      ) &&
      /askSignOut\(\)/.test(mainBody("onSignOutRequested")) &&
      /unobserveFieldScoped\("wasClosed"\)/.test(
        mainBody("releaseSignOutDialog"),
      ) &&
      /m\.signOutDialog = invalid/.test(mainBody("releaseSignOutDialog")) &&
      /releaseSignOutDialog\(\)[\s\S]*m\.signOutDialog = dialog[\s\S]*m\.top\.dialog = dialog/.test(
        mainBody("askSignOut"),
      ) &&
      /releaseSignOutDialog\(\)[\s\S]*dialog\.close = true/.test(
        mainBody("showSignIn"),
      ) &&
      /releaseSignOutDialog\(\)/.test(mainBody("onSignOutClosed")) &&
      // an event that is not from the question that is up is ignored (a forced sign-out released it, or it was replaced)
      /isSameNode\(dialog\)[\s\S]*return[\s\S]*releaseSignOutDialog\(\)/.test(
        mainBody("onSignOutChoice"),
      ) &&
      /isSameNode\(m\.signOutDialog\)[\s\S]*return[\s\S]*releaseSignOutDialog\(\)/.test(
        mainBody("onSignOutClosed"),
      ) &&
      // the gate heals itself: a question that is no longer the scene's dialog is let go, not held forever
      /m\.top\.dialog\.isSameNode\(m\.signOutDialog\)[\s\S]*return[\s\S]*releaseSignOutDialog\(\)[\s\S]*m\.live\.deepLink/.test(
        linkGate,
      ) &&
      /releaseSignOutDialog\(\)/.test(mainBody("onSignOutChoice")) &&
      /id="deepLink"[^>]*onChange="onDeepLink"/.test(
        fs.readFileSync(
          path.join(root, "src", "components", "MainScene.xml"),
          "utf-8",
        ),
      ),
    "MainScene's deepLink is not its own field gated on m.signOutDialog, or the dialog's close is not observed",
  );
});

// 6p. The Subtitles chip (slice 1 of docs/design/subtitles-chip.md): the language folding and names and the chip's text, headless; then source checks for the
// wiring (the scene records what playItem offered, only an explicit OK shows the row, a stopped stream clears it, the banner hides the row when empty).
section("6p subtitle chip", () => {
  try {
    const staging = path.join(root, "out", ".roku-deploy-staging", "source");
    const out = execFileSync(
      path.join(root, "node_modules", ".bin", "brs"),
      [
        path.join(staging, "core", "CanonicalId.brs"),
        path.join(staging, "jellyfin", "JfAddress.brs"),
        path.join(staging, "jellyfin", "JfErrors.brs"),
        path.join(staging, "jellyfin", "JfAuth.brs"),
        path.join(staging, "jellyfin", "JfDevice.brs"),
        path.join(staging, "jellyfin", "JfRequests.brs"),
        path.join(staging, "playback", "PlaybackUrl.brs"),
        path.join(staging, "playback", "PlaybackSubtitles.brs"),
        path.join(staging, "playback", "LanguageCodes.brs"),
        path.join(staging, "ui", "SubtitleChip.brs"),
        path.join(root, "tests", "subtitlechip.test.brs"),
      ],
      { cwd: root, encoding: "utf-8" },
    );
    const done = /DONE\s+(\d+) checks,\s+(\d+) failed/.exec(out);
    const ran = done !== null ? Number(done[1]) : 0;
    const ok =
      done !== null &&
      Number(done[2]) === 0 &&
      ran >= 44 &&
      !out.includes("FAIL");
    record(
      "language folding and the chip text",
      ok,
      ok ? "" : `ran ${ran}: ${out.trim().slice(0, 2000)}`,
    );
  } catch (e) {
    record(
      "language folding and the chip text",
      false,
      `${e.stdout ?? ""}${e.message}`.slice(0, 2000),
    );
  }
  const comp = (name) =>
    fs.readFileSync(path.join(root, "src", "components", name), "utf-8");
  const strip = (text) => text.replace(/^\s*'.*$/gm, "");
  const live = strip(comp("LiveScene.bs"));
  const body = (src, name) => {
    const at = src.search(new RegExp(`^(sub|function) ${name}\\(`, "m"));
    if (at < 0) return "";
    const end = src.indexOf("\nend ", at);
    return src.slice(at, end < 0 ? src.length : end);
  };
  const keys = body(live, "handleKey");
  const row = body(live, "showBannerRow");
  record(
    "only an explicit OK shows the actions row; the other banner shows do not",
    /else if key = "OK"\s+(?:'[^\n]*\s+)*if not tuneUnderWay\(\) then showBannerRow\(true, invalid\)/.test(
      keys,
    ) &&
      /showBannerRow\(false, invalid\)/.test(body(live, "showBanner")) &&
      !/showBannerRow\(true/.test(live.replace(keys, "")) &&
      /if withRow\s+(?:'[^\n]*\s+)*info\.joinedText = ""/.test(row) &&
      /if placeJoined <> invalid then info\.joinedText = placeJoined/.test(
        row,
      ) &&
      /m\.placeJoined = ""/.test(body(live, "launchPlace")) &&
      /m\.pauseOnPlay = true\s+(?:'[^\n]*\s+)*m\.placeJoined = GuideJoinedText\(place\.mediaMs\)/.test(
        body(live, "restoreAt"),
      ) &&
      /if withRow or placeJoined <> invalid\s+if m\.transport <> invalid and m\.air <> invalid\s+if m\.transport\.mode = "behind" and m\.air\.channelId = m\.channel\.id\s+info = GuideKeptBlockBanner\([^\n]*m\.transport\.block, /.test(
        row,
      ) &&
      /emitTuned\(\)[\s\S]*showBannerRow\(false, m\.placeJoined\)\s+m\.placeJoined = invalid/.test(
        live,
      ) &&
      row.indexOf('info.actionsText = ""') >= 0 &&
      row.indexOf('info.actionsText = ""') <
        row.indexOf("m.banner.info = info") &&
      row.indexOf("SubtitleChipText(m.offeredSubtitle)") <
        row.indexOf("m.banner.info = info"),
    "OK does not show the row, another path shows it, or the row text is not in `info` before the banner is shown",
  );
  record(
    "a tune banner says Tuning in until the picture plays, or until there will be none",
    /if m\.deadPlan\.channelId = m\.channel\.id then tuning = false\s+end if\s+if tuning\s+info\.label = GuideTuningInLabel\(\)/.test(
      row,
    ) &&
      /showVideo\(\)\s+bannerPictureUp\(\)/.test(body(live, "onVideoState")) &&
      /return info\.label = GuideTuningInLabel\(\)/.test(
        body(live, "tuneUnderWay"),
      ) &&
      /if pictureIsPassed\(\) then return[\s\S]*bannerTuneOver\(\)/.test(
        body(live, "bannerPictureUp"),
      ) &&
      /bannerTuneOver\(\)/.test(body(live, "playDead")) &&
      /bannerTuneOver\(\)/.test(body(live, "showRestCard")) &&
      /if kind <> "trouble" then m\.banner\.visible = false/.test(
        body(live, "showRestStan"),
      ) &&
      /state = "paused"[^\n]*\s+showVideo\(\)\s+bannerPictureUp\(\)/.test(
        body(live, "onVideoState"),
      ) &&
      /info\.holdMs = GuideFlipSettleMs\(\) \+ PlaybackColdStallLimitMs\(\)/.test(
        row,
      ) &&
      /holdMs = info\.holdMs/.test(strip(comp("ChannelBanner.bs"))) &&
      /bannerTuneOver\(\)\s+stopStream\(\)\s+if what\.action = "hold"/.test(
        live,
      ),
    "the banner can say Tuning in with no picture coming, or never turns to Now",
  );
  const tracks = body(live, "piTracksFor");
  record(
    "the chip reads what piTracksFor offered (unknown on a miss, none, the one track) and a stopped stream clears it",
    /m\.offeredSubtitle = SubtitleChipNone\(\)/.test(tracks) &&
      /m\.offeredSubtitle = SubtitleChipUnknown\(\)/.test(tracks) &&
      /m\.offeredSubtitle = SubtitleChipTrack\(all\[0\]\)/.test(tracks) &&
      /m\.offeredSubtitle = invalid/.test(body(live, "stopStream")) &&
      /m\.offeredSubtitle = invalid/.test(body(live, "flipTo")) &&
      /m\.offeredSubtitle = invalid/.test(body(live, "onStreamChanged")) &&
      /m\.offeredSubtitle = invalid/.test(body(live, "onDeepLink")),
    "piTracksFor does not record what it offered, or stopStream, a flip or a handed-in stream leaves the chip's value",
  );
  const banner = strip(comp("ChannelBanner.bs"));
  const bannerXml = comp("ChannelBanner.xml");
  const liveXml = comp("LiveScene.xml");
  record(
    "the banner shows the row only for non-empty text, takes no focus, and the scene includes the chip scripts",
    /m\.chip\.visible = actions <> ""/.test(banner) &&
      /info\.lookup\("actionsText"\)/.test(banner) &&
      !/setFocus|focusable/i.test(banner) &&
      /LanguageCodes\.bs/.test(liveXml) &&
      /SubtitleChip\.bs/.test(liveXml),
    "ChannelBanner does not hide an empty row, takes focus, or LiveScene.xml lacks a chip script",
  );
});

// 6m. Which streams of a source become SubtitleTracks entries, in what order, and what an entry holds (source/playback/PlaybackSubtitles.bs; the URL is JfSubtitleUrl's), headless.
section("6m playback subtitles", () => {
  try {
    const staging = path.join(root, "out", ".roku-deploy-staging", "source");
    const out = execFileSync(
      path.join(root, "node_modules", ".bin", "brs"),
      [
        path.join(staging, "core", "CanonicalId.brs"),
        path.join(staging, "jellyfin", "JfAddress.brs"),
        path.join(staging, "jellyfin", "JfErrors.brs"),
        path.join(staging, "jellyfin", "JfAuth.brs"),
        path.join(staging, "jellyfin", "JfDevice.brs"),
        path.join(staging, "jellyfin", "JfRequests.brs"),
        path.join(staging, "playback", "PlaybackUrl.brs"),
        path.join(staging, "playback", "PlaybackSubtitles.brs"),
        path.join(root, "tests", "playbacksubtitles.test.brs"),
      ],
      { cwd: root, encoding: "utf-8" },
    );
    const done = /DONE\s+(\d+) checks,\s+(\d+) failed/.exec(out);
    const ran = done !== null ? Number(done[1]) : 0;
    const ok =
      done !== null &&
      Number(done[2]) === 0 &&
      ran >= 65 &&
      !out.includes("FAIL");
    record(
      "playback subtitles",
      ok,
      ok ? "" : `ran ${ran}: ${out.trim().slice(0, 2000)}`,
    );
  } catch (e) {
    record(
      "playback subtitles",
      false,
      `${e.stdout ?? ""}${e.message}`.slice(0, 2000),
    );
  }
});

// 6n. What the captions slice keeps of a PlaybackInfo answer, how it is cached and when a fetch may start (source/playback/PlaybackInfo{Reduce,Cache,Sched}.bs), headless.
section("6n playback info", () => {
  try {
    const staging = path.join(root, "out", ".roku-deploy-staging", "source");
    const out = execFileSync(
      path.join(root, "node_modules", ".bin", "brs"),
      [
        path.join(staging, "core", "CanonicalId.brs"),
        path.join(staging, "jellyfin", "JfAddress.brs"),
        path.join(staging, "jellyfin", "JfErrors.brs"),
        path.join(staging, "jellyfin", "JfAuth.brs"),
        path.join(staging, "jellyfin", "JfDevice.brs"),
        path.join(staging, "jellyfin", "JfRequests.brs"),
        path.join(staging, "playback", "PlaybackUrl.brs"),
        path.join(staging, "playback", "PlaybackSubtitles.brs"),
        path.join(staging, "playback", "PlaybackInfoReduce.brs"),
        path.join(staging, "playback", "PlaybackInfoCache.brs"),
        path.join(staging, "playback", "PlaybackInfoSched.brs"),
        path.join(root, "tests", "playbackinfo.test.brs"),
      ],
      { cwd: root, encoding: "utf-8" },
    );
    const done = /DONE\s+(\d+) checks,\s+(\d+) failed/.exec(out);
    const ran = done !== null ? Number(done[1]) : 0;
    const ok =
      done !== null &&
      Number(done[2]) === 0 &&
      ran >= 128 &&
      !out.includes("FAIL");
    record(
      "playback info",
      ok,
      ok ? "" : `ran ${ran}: ${out.trim().slice(0, 2000)}`,
    );
  } catch (e) {
    record(
      "playback info",
      false,
      `${e.stdout ?? ""}${e.message}`.slice(0, 2000),
    );
  }
});

// 6o. The captions slice's PlaybackInfo wiring (components/LiveScene.bs, PlaybackInfoTask.*, source/platform/TaskSession.bs). SceneGraph does not run headless, so these are
// source checks, each anchored to its routine's body (full-line comments stripped): the gate before a store, "notsent" never stored, SessionExpired to the
// session check, the teardown at the top of endSession and in dropLineup, one node kept as the slot holder, one track, the master URL untouched, the task
// reading the stored session itself and checking it and `cancel` before it sends, no token on a field; and the device findings' rules (#136, #137): tracks
// are set once, before play, nothing prints the content, and the only content header is Authorization.
section("6o playback info wiring", () => {
  const read = (...parts) =>
    fs.readFileSync(path.join(root, "src", "components", ...parts), "utf-8");
  const strip = (text) => text.replace(/^\s*'.*$/gm, "");
  const live = strip(read("LiveScene.bs"));
  const task = strip(read("PlaybackInfoTask.bs"));
  const taskXml = read("PlaybackInfoTask.xml");
  const liveXml = read("LiveScene.xml");
  const body = (src, name) => {
    const at = src.search(new RegExp(`^(sub|function) ${name}\\(`, "m"));
    if (at < 0) return "";
    const end = src.indexOf("\nend ", at);
    return src.slice(at, end < 0 ? src.length : end);
  };
  const endSession = body(live, "endSession");
  const firstMode = endSession.indexOf('if m.mode = "session"');
  record(
    "endSession clears the cache and tears the fetch down before its mode branches; dropLineup tears it down too",
    endSession.indexOf("PlaybackCacheClear(m.piCache)") >= 0 &&
      endSession.indexOf("PlaybackCacheClear(m.piCache)") < firstMode &&
      endSession.indexOf("stopPlaybackInfo()") >= 0 &&
      endSession.indexOf("stopPlaybackInfo()") < firstMode &&
      /stopPlaybackInfo\(\)/.test(body(live, "dropLineup")),
    "endSession or dropLineup no longer clears the cache and stops the fetch first",
  );
  const stop = body(live, "stopPlaybackInfo");
  record(
    "a teardown cancels and unobserves the node but KEEPS it as the slot holder, drops the pending item and stops the Timer",
    /unobserveField\("result"\)/.test(stop) &&
      /unobserveField\("state"\)/.test(stop) &&
      /\.cancel = true/.test(stop) &&
      /PlaybackSchedDrop\(m\.piSched\)/.test(stop) &&
      /m\.piTimer\.control = "stop"/.test(stop) &&
      !/m\.piNode = invalid/.test(stop) &&
      /\.state <> "stop"/.test(body(live, "piSlotBusy")),
    "stopPlaybackInfo does not cancel, unobserve, drop and stop, or lets go of the held node",
  );
  const platform = (...parts) =>
    strip(fs.readFileSync(path.join(root, "src", "source", ...parts), "utf-8"));
  const session = platform("platform", "TaskSession.bs");
  const reportSend = body(
    platform("playback", "ReportServer.bs"),
    "ReportServerSend",
  );
  const still = body(session, "taskSessionStill");
  record(
    "the in-memory signed-in check runs before the stored read in taskSessionStill and before the send in ReportServerSend",
    /function TaskSceneSignedIn\(/.test(session) &&
      still.indexOf("TaskSceneSignedIn(") >= 0 &&
      still.indexOf("TaskSceneSignedIn(") <
        still.indexOf("taskStoredSession()") &&
      reportSend.indexOf("TaskSceneSignedIn(") >= 0 &&
      reportSend.indexOf("TaskSceneSignedIn(") <
        reportSend.indexOf("JfRunCall("),
    "taskSessionStill or ReportServerSend lost the in-memory signed-in check before reading the store or sending",
  );
  const uris = taskXml.match(/<script [^>]*uri="[^"]+"/g) || [];
  record(
    "neither component lists a script twice (a duplicate may not compile on a device)",
    new Set(uris).size === uris.length &&
      (() => {
        const l = liveXml.match(/<script [^>]*uri="[^"]+"/g) || [];
        return new Set(l).size === l.length;
      })(),
    "PlaybackInfoTask.xml or LiveScene.xml includes a script more than once",
  );
  const start = body(live, "piStart");
  record(
    "one PlaybackInfoTask node per start, stamped with the item and the fingerprint the scheduler answered with",
    (start.match(/CreateObject\("roSGNode", "PlaybackInfoTask"\)/g) || [])
      .length === 1 &&
      /fingerprint: decision\.fingerprint/.test(start) &&
      /itemId: decision\.itemId/.test(start) &&
      /m\.piNode = node/.test(start) &&
      start.indexOf('m.piNode.unobserveField("result")') >= 0 &&
      start.indexOf('m.piNode.unobserveField("state")') >= 0 &&
      start.indexOf("m.piNode.unobserveField") <
        start.indexOf("m.piNode = node"),
    "piStart does not record the item and fingerprint it asked under, or makes more than one node",
  );
  const result = body(live, "onPiResult");
  const accept = body(live, "piAccept");
  record(
    "an answer is gated (the current node, session mode, an active session, the same sign-in) before it is accepted",
    result.indexOf("isSameNode(m.piNode)") >= 0 &&
      result.indexOf("isSameNode(m.piNode)") < result.indexOf("piAccept(") &&
      /m\.mode = "session"/.test(result) &&
      /activeSession\(\) <> invalid/.test(result) &&
      result.indexOf("ResultGateSameSignIn(") >= 0 &&
      result.indexOf("ResultGateSameSignIn(") < result.indexOf("piAccept(") &&
      /attemptFingerprint: asked\.fingerprint/.test(result),
    "onPiResult does not gate the answer on the node, the mode, the session and the same sign-in before piAccept",
  );
  record(
    "a not-sent result is never stored, SessionExpired goes to the session check (never a sign-out), the rest is stored under the recorded item and fingerprint",
    accept.indexOf('"notsent"') >= 0 &&
      accept.indexOf('"notsent"') < accept.indexOf("PlaybackCacheStore(") &&
      accept.indexOf("startSessionCheck()") >= 0 &&
      accept.indexOf("startSessionCheck()") <
        accept.indexOf("PlaybackCacheStore(") &&
      !/startSessionCheck\(\)\s*\n\s*return/.test(accept) &&
      /PlaybackCacheStore\(m\.piCache, asked\.fingerprint, piNowMs\(\), asked\.itemId, result\)/.test(
        accept,
      ) &&
      !/sessionExpired/.test(accept) &&
      !/sessionExpired = true/.test(result),
    "piAccept stores a not-sent result, signs out on a 401, or stores under something other than the recorded item and fingerprint",
  );
  record(
    "a node that ends, with or without a result, is followed by a pump; a wait or a busy slot arms the Timer",
    /piPump\(\)/.test(body(live, "onPiState")) &&
      /piArm\(/.test(body(live, "piPump")) &&
      /"busy"/.test(body(live, "piPump")) &&
      /piPump\(\)/.test(body(live, "onPiTimer")),
    "the pump is not run when the node ends, or a wait or busy answer does not arm the Timer",
  );
  record(
    "the fetch starts only in session mode with a ready lineup, and a flip's landing wants the item on air after the quiet period",
    /m\.mode <> "session" or m\.lineup = invalid/.test(body(live, "piWant")) &&
      /piWantOnAir\(false\)/.test(body(live, "flipTo")) &&
      /piWant\(itemId, true\)/.test(body(live, "piTracksFor")),
    "piWant is not limited to session mode with a lineup, flip does not want the item on air, or a miss does not queue the fetch",
  );
  const play = body(live, "playItem");
  const tracksFor = body(live, "piTracksFor");
  record(
    "playItem leaves the master URL as it was (mediaSourceId stays the item id) and adds at most one SubtitleTracks entry, from the cache only",
    /mediaSourceId: what\.itemId/.test(play) &&
      /piTracksFor\(session, what\.itemId\)/.test(play) &&
      /fields\.SubtitleTracks = tracks/.test(play) &&
      /tracks\.count\(\) > 0/.test(play) &&
      /return \[all\[0\]\]/.test(tracksFor) &&
      /PlaybackSubtitleAddress\(session\.baseUrl\)/.test(tracksFor),
    "playItem changed the master input, or the tracks are not one entry from the cache",
  );
  // Every .bs under src/components and src/source, full-line comments stripped: SubtitleTracks (BrightScript names are case-insensitive) is named once.
  const walk = (dir) =>
    fs.readdirSync(dir, { withFileTypes: true }).flatMap((entry) => {
      const full = path.join(dir, entry.name);
      if (entry.isDirectory()) return walk(full);
      return entry.name.endsWith(".bs") ? [full] : [];
    });
  const trackNames = ["components", "source"]
    .flatMap((dir) => walk(path.join(root, "src", dir)))
    .map((file) =>
      strip(fs.readFileSync(file, "utf-8")).match(
        /(?<![A-Za-z])subtitletracks/gi,
      ),
    )
    .flat()
    .filter(Boolean);
  const printsInLive = live
    .split("\n")
    .filter((line) => /(^|:|\bthen)\s*(print\b|\?)/i.test(line));
  // Best effort, a second layer: JfDebugTrace itself prints only a stage word, a sanitised reason and a number, so it cannot echo a URL or a header whatever it is
  // passed. A one-line scan for the obvious cases (a rename, an alias or an argument spread over lines would pass); it guards against a careless edit.
  record(
    "tracks are set before play and only there: SubtitleTracks is named once in src, in playItem, set before the content's one update() and before the content reaches the player, and nothing in the scene prints",
    trackNames.length === 1 &&
      (play.match(/\.update\(/gi) || []).length === 1 &&
      play.indexOf("fields.SubtitleTracks = tracks") >= 0 &&
      play.indexOf("fields.SubtitleTracks = tracks") <
        play.indexOf("content.update(fields, true)") &&
      play.indexOf("content.update(fields, true)") <
        play.indexOf("m.video.content = content") &&
      printsInLive.length === 0 &&
      !/JfDebugTrace\([^\n]*\b(fields|content|tracks|TrackName|token|result\.value\.(url|httpHeaders))\b/i.test(
        live.replace(/"[^"\n]*"/g, '""'),
      ),
    "SubtitleTracks is named outside playItem, set after the content reaches the player (the platform fetches nothing for tracks added to a playing content), updated a second time, or the scene prints or traces the content, the fields or the track list (they hold the sidecar URL and the Authorization header)",
  );
  const urlSrc = strip(
    fs.readFileSync(
      path.join(root, "src", "source", "playback", "PlaybackUrl.bs"),
      "utf-8",
    ),
  );
  record(
    "the content's HttpHeaders is exactly one Authorization entry (a custom header survives a cross-origin redirect, so the token goes only in Authorization)",
    /httpHeaders: \["Authorization: " \+ authorization\]/.test(urlSrc) &&
      (urlSrc.match(/httpHeaders:/gi) || []).length === 1 &&
      (live.match(/httpheaders/gi) || []).length === 2 &&
      /HttpHeaders: result\.value\.httpHeaders/.test(play),
    "PlaybackContent's httpHeaders is not exactly one Authorization entry, or the scene puts anything else on the content's HttpHeaders (it must copy result.value.httpHeaders and name HttpHeaders only in that one assignment)",
  );
  // The info panel's details task (a new authenticated path), modelled on PlaybackInfoTask: reads the stored session read-only, checks the session and cancel just before it sends, a 3 s wait, only the reduced answer on its result, no token on a field, no print.
  record(
    "ItemDetailsTask reads the stored session read-only, checks it and cancel just before it sends, asks with the 20 s wait of ItemDetailsTimeoutMs, puts only the reduced answer on its result and holds no token",
    (() => {
      const strip2 = (text) =>
        text
          .split("\n")
          .filter((line) => !line.trim().startsWith("'"))
          .join("\n");
      const t = strip2(
        fs.readFileSync(
          path.join(root, "src", "components", "ItemDetailsTask.bs"),
          "utf-8",
        ),
      );
      const x = fs
        .readFileSync(
          path.join(root, "src", "components", "ItemDetailsTask.xml"),
          "utf-8",
        )
        .replace(/<!--[\s\S]*?-->/g, "");
      return (
        /taskStoredSession\(\)/.test(t) &&
        /m\.top\.cancel or session = invalid/.test(t) &&
        t.indexOf("taskSessionStill(session)") < t.indexOf("JfRunCall(") &&
        /m\.top\.cancel or not taskSessionStill\(session\)/.test(t) &&
        /request\.timeoutMs = ItemDetailsTimeoutMs\(\)/.test(t) &&
        /answer = JfRunCall\(request, session, "itemDetails", \{ asked: itemId \}\)\s+reduced = ItemDetailsReduce\(itemId, answer\)\s+if m\.top\.cancel or not taskSessionStill\(session\)\s+m\.top\.result = itemDetailsNotSent\(itemId\)\s+return\s+end if\s+m\.top\.result = reduced/.test(
          t,
        ) &&
        (t.match(/m\.top\.\w+ =/g) || []).every((u) =>
          /m\.top\.(result|functionName) =/.test(u),
        ) &&
        !/print |JfDebug|setField|addFields|update\(/.test(t) &&
        !/token/i.test(x) &&
        /<field id="itemId" type="string" \/>/.test(x) &&
        /<field id="cancel" type="boolean" value="false" \/>/.test(x) &&
        /<field id="result" type="assocarray" \/>/.test(x) &&
        (x.match(/<field /g) || []).length === 3
      );
    })(),
    "ItemDetailsTask does not read the store read-only, check the session and cancel before sending, bound its wait, return only the reduced answer, or it puts a token, a print or a trace on a field",
  );
  record(
    "the task reads the stored session itself (read-only), checks it and cancel just before it sends, asks with a 3 s wait and puts only the reduced answer on its result",
    /taskStoredSession\(\)/.test(task) &&
      /m\.top\.cancel or session = invalid/.test(task) &&
      /taskSessionStill\(session\)/.test(task) &&
      task.indexOf("taskSessionStill(session)") < task.indexOf("JfRunCall(") &&
      /m\.top\.cancel or not taskSessionStill\(session\)/.test(task) &&
      /request\.timeoutMs = 3000/.test(task) &&
      /PlaybackInfoReduce\(itemId, JfRunCall\(/.test(task) &&
      /"NotSent"/.test(task) &&
      !/storedSession\(\)/.test(task) &&
      !/token/i.test(taskXml.replace(/<!--[\s\S]*?-->/g, "")) &&
      /<field id="itemId"/.test(taskXml) &&
      !/print /.test(task),
    "PlaybackInfoTask does not read the store read-only, check the session and cancel before sending, bound its wait, return only the reduced answer, or it puts a token on a field",
  );
  record(
    "LiveScene's component XML has the PlaybackInfo scripts and the timer",
    !/PlaybackInfoReduce\.bs/.test(liveXml) &&
      /PlaybackInfoCache\.bs/.test(liveXml) &&
      /PlaybackInfoSched\.bs/.test(liveXml) &&
      /PlaybackSubtitles\.bs/.test(liveXml) &&
      /id="piTimer"/.test(liveXml),
    "LiveScene.xml lacks a PlaybackInfo script or the piTimer",
  );
});

// 6e. Boxed values, run headlessly. On a Roku a value read out of an array or an associative array is boxed (type() says
// "roInvalid", "roInt", "roString"), where this interpreter says "Invalid", "Integer", "String" for the same unboxed value. The
// interpreter can make boxed values (box(), CreateObject), so the paths that crashed on a device run here with them.
section("6e boxed values", () => {
  try {
    const staging = path.join(root, "out", ".roku-deploy-staging", "source");
    const files = [
      ...[
        "StrictJson",
        "Rating",
        "RulesVocabulary",
        "NameFold",
        "StudioFold2",
        ...holdCoreFiles,
      ].map((name) => path.join(staging, "core", `${name}.brs`)),
      path.join(staging, "ui", "ChannelMarks.brs"),
      path.join(staging, "ui", "GuideModel.brs"),
      path.join(staging, "ui", "ChannelPlays.brs"),
      path.join(staging, "ui", "DemoLineup.brs"),
    ];
    const out = execFileSync(
      path.join(root, "node_modules", ".bin", "brs"),
      [...files, path.join(root, "tests", "boxed.test.brs")],
      { cwd: root, encoding: "utf-8" },
    );
    const done = /DONE\s+(\d+) checks,\s+(\d+) failed/.exec(out);
    const ran = done !== null ? Number(done[1]) : 0;
    const ok =
      done !== null &&
      Number(done[2]) === 0 &&
      ran >= 32 &&
      !out.includes("FAIL");
    record(
      "boxed values",
      ok,
      ok ? "" : `ran ${ran}: ${out.trim().slice(0, 2000)}`,
    );
  } catch (e) {
    record(
      "boxed values",
      false,
      `${e.stdout ?? ""}${e.message}`.slice(0, 2000),
    );
  }
});

// 6f. The boxed-type guard (node only, nothing is run). type() says "roInt" for a boxed 5 and "Integer" for an unboxed one (and
// "roInvalid"/"Invalid", "roString"/"String", ...): on a device the same value is either, depending on where it was read from, and
// the headless interpreter always gives the unboxed name, so a test of one name alone passes here and is wrong there. In
// src/**/*.bs (comments excepted):
//   - "Invalid" and "roInvalid" are never written as type names: compare with `x = invalid` / `x <> invalid`, true for both;
//   - any other intrinsic type name ("Integer"/"roInt", "Float"/"roFloat", "Double"/"roDouble", "LongInteger"/"roLongInteger",
//     "Boolean"/"roBoolean", "String"/"roString", "Function"/"roFunction") that is tested must be written with its other
//     spelling on the same line, as in `type(x) = "String" or type(x) = "roString"`;
//   - type() takes one argument (the two-argument form is not used here).
// A literal counts as a test when the line calls type() or the literal is next to = or <> or is an argument of a *StrEq call.
const intrinsicTypeNames = [
  // A boxed Integer is "roInteger" on a Streaming Stick (OS 15.3.4, device probe 2026-11-12); "roInt" is kept as well.
  ["Integer", "roInt", "roInteger"],
  ["Float", "roFloat"],
  ["Double", "roDouble"],
  ["LongInteger", "roLongInteger"],
  ["Boolean", "roBoolean"],
  ["String", "roString"],
  ["Function", "roFunction"],
];

// The problems with one line of BrightScript (comment already removed), as strings.
function boxedTypeProblems(line) {
  const problems = [];
  const literals = [...line.matchAll(/"((?:[^"]|"")*)"/g)].map((m) => m[1]);
  if (literals.includes("Invalid") || literals.includes("roInvalid"))
    problems.push(
      'a type name "Invalid"/"roInvalid": compare with `= invalid` / `<> invalid`',
    );
  const isTest = (name) =>
    line.includes("type(") ||
    line.includes(`= "${name}"`) ||
    line.includes(`<> "${name}"`) ||
    line.includes(`"${name}" =`) ||
    line.includes(`"${name}" <>`) ||
    new RegExp(`StrEq\\([^)]*"${name}"`).test(line);
  for (const names of intrinsicTypeNames) {
    const tested = names.filter((n) => literals.includes(n) && isTest(n));
    if (tested.length === 0) continue;
    for (const n of names)
      if (!literals.includes(n)) problems.push(`"${tested[0]}" without "${n}"`);
  }
  if (/\btype\([^()]*,/.test(line)) problems.push("type() with two arguments");
  return problems;
}

section("6f boxed type names", () => {
  // The rule itself: lines it must refuse and lines it must accept.
  const refused = [
    'if type(x) = "Invalid"',
    'if type(x) <> "Invalid"',
    'if type(x) <> "roInvalid"',
    'return type(x) = "Integer"',
    'if type(x) = "roInt"',
    'if type(x) = "Integer" or type(x) = "roInt"',
    'if type(x) = "String" or type(y) = "roString" and type(z) = "Float"',
    'if kind = "Boolean"',
    'if RatingStrEq(t, "String")',
    'if type(x, 3) = "roAssociativeArray"',
  ];
  const accepted = [
    'if type(x) = "String" or type(x) = "roString"',
    'if t = "Integer" or t = "roInt" or t = "roInteger" or t = "LongInteger" or t = "roLongInteger"',
    'if type(x) = "roAssociativeArray"',
    "if x <> invalid",
    'name = "Invalid is the word here"',
    'info = { kind: "String" }',
  ];
  const bad = refused.filter((l) => boxedTypeProblems(l).length === 0);
  const wrong = accepted.filter((l) => boxedTypeProblems(l).length !== 0);
  record(
    "boxed type guard: the rule refuses what it should and accepts what it should",
    bad.length === 0 && wrong.length === 0,
    `not refused: ${JSON.stringify(bad)}; wrongly refused: ${JSON.stringify(wrong)}`,
  );

  const files = [];
  const walk = (dir) => {
    for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
      const full = path.join(dir, entry.name);
      if (entry.isDirectory()) walk(full);
      else if (entry.name.endsWith(".bs")) files.push(full);
    }
  };
  walk(path.join(root, "src"));
  const found = [];
  for (const file of files) {
    fs.readFileSync(file, "utf-8")
      .split("\n")
      .forEach((raw, i) => {
        // Drop a comment (an apostrophe outside text) before looking at the line.
        let line = "";
        let inText = false;
        for (const ch of raw) {
          if (ch === '"') inText = !inText;
          if (!inText && ch === "'") break;
          line += ch;
        }
        for (const problem of boxedTypeProblems(line))
          found.push(`${path.relative(root, file)}:${i + 1}: ${problem}`);
      });
  }
  record(
    `boxed type guard: ${files.length} files under src/ have no unboxed-only or boxed-only type test`,
    files.length > 20 && found.length === 0,
    found.slice(0, 30).join("\n"),
  );
});

// 6g. Reserved names (node only). A Roku refuses to compile a file that uses `box` or `pos` (and the other words below) as a
// variable, loop variable or parameter; brs accepts them, so the headless suite cannot show it (device sweep 2026-11-13).
const reservedNames = [
  "box",
  "pos",
  "tab",
  "run",
  "eval",
  "type",
  "stop",
  "goto",
  "dim",
  "rem",
  "let",
  "line_num",
  "objfun",
  "getglobalaa",
  "createobject",
  "next",
  "step",
  "exit",
];

// The reserved word one line of BrightScript (comment already removed) uses as a name, or "".
function reservedNameUse(line) {
  const code = line.replace(/"(?:[^"]|"")*"/g, '""');
  for (const r of reservedNames) {
    if (
      new RegExp(`^\\s*${r}\\s*=(?!=)`, "i").test(code) ||
      new RegExp(`\\bfor\\s+(each\\s+)?${r}\\b`, "i").test(code) ||
      new RegExp(
        `\\b(function|sub)\\s*\\w*\\s*\\([^)]*\\b${r}\\s+as\\b`,
        "i",
      ).test(code)
    )
      return r;
  }
  return "";
}

section("6g reserved names", () => {
  const refused = [
    "for each box in boxes",
    "for pos = 1 to 3",
    "    box = {}",
    "function f(a as string, pos as integer) as string",
    "sub(type as string)",
  ];
  const accepted = [
    "for each entry in boxes",
    "boxes = []",
    "x = pos(1)",
    'name = "box"',
    "if box.id = 1",
    "m.box = 1",
  ];
  const bad = refused.filter((l) => reservedNameUse(l) === "");
  const wrong = accepted.filter((l) => reservedNameUse(l) !== "");
  record(
    "reserved name guard: the rule refuses what it should and accepts what it should",
    bad.length === 0 && wrong.length === 0,
    `not refused: ${JSON.stringify(bad)}; wrongly refused: ${JSON.stringify(wrong)}`,
  );

  const files = [];
  const walk = (dir) => {
    for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
      const full = path.join(dir, entry.name);
      if (entry.isDirectory()) walk(full);
      else if (/\.(bs|brs)$/.test(entry.name)) files.push(full);
    }
  };
  walk(path.join(root, "src"));
  walk(path.join(root, "tests"));
  const found = [];
  for (const file of files) {
    fs.readFileSync(file, "utf-8")
      .split("\n")
      .forEach((raw, i) => {
        let line = "";
        let inText = false;
        for (const ch of raw) {
          if (ch === '"') inText = !inText;
          if (!inText && ch === "'") break;
          line += ch;
        }
        const r = reservedNameUse(line);
        if (r)
          found.push(
            `${path.relative(root, file)}:${i + 1}: "${r}" used as a name`,
          );
      });
  }
  record(
    `reserved name guard: ${files.length} files under src/ and tests/ use no reserved word as a name`,
    files.length > 40 && found.length === 0,
    found.slice(0, 30).join("\n"),
  );

  // A Roku's roRegex is PCRE: `$` also matches before a final newline, so "^[a-z]+$" accepts "a" + chr(10) there (brs, which
  // uses JavaScript regex, does not). Patterns end with (?![\s\S]) instead, which means the true end in both.
  // \Z is the same in PCRE (and a literal Z in JavaScript); an m flag makes ^ match after any newline; s lets . match one.
  const regexProblems = (line) => {
    const problems = [];
    for (const m of line.matchAll(
      /CreateObject\("roRegex",\s*"((?:[^"]|"")*)",\s*"([^"]*)"/gi,
    )) {
      if (/(^|[^\\])\$/.test(m[1])) problems.push("a $ in the pattern");
      if (/\\Z/.test(m[1])) problems.push("a \\Z in the pattern");
      if (/[ms]/.test(m[2])) problems.push(`the flag "${m[2]}"`);
    }
    return problems;
  };
  const regexRefused = [
    'x = CreateObject("roRegex", "^[a-z]+$", "")',
    'x = CreateObject("roRegex", "(?:a$|b)", "")',
    'x = CreateObject("roRegex", "^a\\Z", "")',
    'x = CreateObject("roRegex", "^a(?![\\s\\S])", "m")',
    'x = CreateObject("roRegex", "^a(?![\\s\\S])", "is")',
  ];
  const regexAccepted = [
    'x = CreateObject("roRegex", "^[a-z]+(?![\\s\\S])", "")',
    'x = CreateObject("roRegex", "^a\\$b(?![\\s\\S])", "i")',
    'x = CreateObject("roRegex", "[^!-~]", "")',
  ];
  const regexBad = regexRefused.filter((l) => regexProblems(l).length === 0);
  const regexWrong = regexAccepted.filter((l) => regexProblems(l).length !== 0);
  record(
    "regex guard: the rule refuses what it should and accepts what it should",
    regexBad.length === 0 && regexWrong.length === 0,
    `not refused: ${JSON.stringify(regexBad)}; wrongly refused: ${JSON.stringify(regexWrong)}`,
  );
  const dollar = [];
  let patterns = 0;
  for (const file of files.filter((f) =>
    f.startsWith(path.join(root, "src")),
  )) {
    fs.readFileSync(file, "utf-8")
      .split("\n")
      .forEach((raw, i) => {
        if (/CreateObject\("roRegex"/i.test(raw)) patterns += 1;
        if (/\$"/.test(raw))
          dollar.push(
            `${path.relative(root, file)}:${i + 1}: a $ before a closing quote`,
          );
        for (const problem of regexProblems(raw))
          dollar.push(`${path.relative(root, file)}:${i + 1}: ${problem}`);
      });
  }
  record(
    `regex guard: none of the ${patterns} patterns under src/ uses $, \\Z or an m/s flag (each lets a newline through on a device)`,
    patterns > 20 && dollar.length === 0,
    dollar.slice(0, 30).join("\n"),
  );

  // On a Roku String(n, ch) returns "" from n = 32767 up (device probe 2026-11-14), so source code may call it only with a small
  // literal count. RulesWriter's indent (depth * 2, depth capped by StrictJsonMaxDepth) is the one computed count allowed.
  const stringCalls = [];
  for (const file of files.filter((f) =>
    f.startsWith(path.join(root, "src")),
  )) {
    fs.readFileSync(file, "utf-8")
      .split("\n")
      .forEach((raw, i) => {
        const code = raw.replace(/"(?:[^"]|"")*"/g, '""').replace(/'.*$/, "");
        for (const m of code.matchAll(/(?<![.\w])string\(\s*([^,]+),/gi)) {
          const count = m[1].trim();
          const small = /^[0-9]+$/.test(count) && Number(count) < 10000;
          const allowed =
            file.endsWith(path.join("core", "RulesWriter.bs")) &&
            count === "depth * 2";
          if (!small && !allowed)
            stringCalls.push(
              `${path.relative(root, file)}:${i + 1}: String(${count}, ...)`,
            );
        }
      });
  }
  record(
    'String() guard: source code calls String() only with a small literal count (a device returns "" from 32767 up)',
    stringCalls.length === 0,
    stringCalls.slice(0, 30).join("\n"),
  );
});

// Sharding. Set SB_SHARD_INDEX (0-based) and SB_SHARD_TOTAL to run only the sections assigned to that shard; with neither set,
// every section runs in the order above. SB_SHARD_PLAN=1 prints the assignment and checks it without compiling or running.
//
// The sideload's file list (scripts/deploy.js) names every top-level folder that bsconfig.json packages. It once left out fonts/, so a sideloaded channel had
// every custom-font label blank (issue #275): a Font node with a missing file draws nothing and logs nothing.
section("6u deploy file list", () => {
  const bsconfig = fs.readFileSync(path.join(root, "bsconfig.json"), "utf-8");
  const deploy = fs.readFileSync(
    path.join(root, "scripts", "deploy.js"),
    "utf-8",
  );
  const folders = [...bsconfig.matchAll(/"([a-z]+)\/\*\*\//g)].map((m) => m[1]);
  const missing = folders.filter((f) => !deploy.includes(`"${f}/**/`));
  record(
    "every folder bsconfig.json packages (source, components, images, fonts) is in the sideload's file list",
    folders.length >= 4 && missing.length === 0,
    `missing from scripts/deploy.js: ${missing.join(", ")}`,
  );
});

// sectionWeights is the fixed table the assignment is made from: the seconds each section took on a CI run of the four
// shards (node scripts/test-runner.js prints "section <name>: N s"; section 4q is the longest of its seven processes, which
// run side by side and print their time on their own line). Stale weights pile the slow sections on one shard and can run
// the job past its time limit. It must name every section above exactly once; a section missing from it, or in it but not
// above, fails the plan. Update it when a section is added or gets much slower. The assignment is greedy: heaviest section
// first onto the lightest shard so far, ties broken by the order of the table, so every shard computes the same plan.
// 6h. Log lines (node only, issue #71). The app logs nothing that could name a server, a person or a title: no URL, host, token,
// user or account name, title, file name, path or real item ID (CONVENTIONS.md; the reference's ADR-0016 logging rule), so a
// device log can be relayed as is. This is enforced at the source, as the reference does, and this section keeps it so:
// 1. the only `print` (or its `?` shorthand) in src/ is the one in JfDebug.bs, inside `#if SB_DEBUG_SIGNIN` (debug builds only);
// 2. every JfDebugTrace call names its stage with a literal word (optionally + JfDebugWord(...) or + kind, an internal constant);
//    its failure argument only ever reaches the console through JfDebugWord (letters and digits, at most 40);
// 3. its third argument (the number printed) is one of the expressions below, each reviewed. A new one fails here until it is
//    reviewed and added with the reason it is safe.
const logNumberReviewed = {
  invalid: "nothing printed",
  0: "a constant",
  "len(details.title)": "a title's length, not the title",
  "len(shown)":
    "the length of the Update library line as shown (a count), never its text",
  "act.code":
    "the Quick Connect code: owner decision 2026-11-14, debug builds only, ephemeral (one-minute lifetime)",
  traceHidden: "a count of hidden channels",
  traceChannels: "a count of channels",
  traceItems: "a count of snapshot items",
  "m.order.count()": "a count of channels in the order",
  "m.video.errorCode": "the Video node's numeric error code",
  "info.errcode": "the Video node's numeric error code",
  "info.drmerrcode": "the Video node's numeric DRM error code",
  "int(what.offsetMs / 1000#)": "a tune offset in seconds",
  "int(result.value.playStart)": "a start position in seconds",
  "made.value.channels.count()": "a count of channels",
  "sent.code": "an HTTP status",
  code: "roUrlTransfer's numeric response or failure code",
  "clock.TotalMilliseconds()":
    "the milliseconds a step took (roTimespan), a duration only",
  "m.standIn.requestId": "the stand-in request's own counter (1, 2, 3, ...)",
  "Int((m.air.blockEndMs - nowMs) / 60000#)":
    "whole minutes left in the dead block (a duration, not a time of day)",
  "Int((steadyMs - m.standInBeganMs) / 1000#)":
    "whole seconds since the stand-in run began (steady clock, a duration)",
  waited: "whole seconds a stand-in wait has lasted (a duration)",
  "Int((piNowMs() - m.standInBeganMs) / 1000#)":
    "whole seconds a stand-in run waited (a duration)",
  "answerIdOf(answer)": "a stand-in answer's request counter, or -1",
  answerCount: "how many items a stand-in answer holds",
  laid: "the whole second into a stand-in piece the viewer joins (an offset), or invalid",
  "m.standIn.pieces.count()": "how many stand-in pieces the lay holds",
  "m.standIn.failures": "how many stand-in pieces failed (0 to 2)",
  storeChannels:
    "how many channels the task's stand-in store holds, or invalid for none",
  heldChannels:
    "how many channels the task's stand-in store holds after a run, or invalid",
  xferMs: "the milliseconds one transfer took (roTimespan), a duration only",
  parseMs: "the milliseconds one JfParseAnswer took, a duration only",
  bytes: "the byte count of one answer body, a size only",
  itemCount: "how many records one parsed page holds (JfDebugPageCount)",
  walkMs: "the milliseconds the snapshot walk took, a duration only",
  stepMs: "the milliseconds one snapshot step took, a duration only",
  readMs: "the milliseconds reading the kept library took, a duration only",
  buildMs:
    "the milliseconds building a snapshot from the kept library took, a duration only",
  keptMs: "the milliseconds keeping the library took, a duration only",
  stepTotalMs: "the milliseconds the snapshot steps took in all, a duration",
  requestCount: "how many requests the snapshot walk sent",
  engineMs: "the milliseconds the lineup engine call took, a duration only",
  modelMs: "the milliseconds the guide model build took, a duration only",
  packMs: "the milliseconds packing the stand-in pools took, a duration",
  lapMs: "the milliseconds one lineup engine phase took, a duration only",
  lapCount: "how many candidates or channels a lineup engine phase handled",
  phaseMs: "the milliseconds one scene load phase took, a duration only",
  handoffMs: "the milliseconds the snapshot hand-off took, a duration only",
  lineupMs: "the milliseconds from a lineup request to its result, a duration",
  filesThere: "which kept cache files exist, a sum of bits (KeptFilesThere)",
  restoredBits:
    "which kept files were put back, a sum of bits (KeptFilesRestore)",
  fileBytes: "the size of the kept library file, a byte count only",
  idleSeconds: "seconds since a remote key, at a suspend: a duration only",
  memoryPercent: "the channel's share of its memory limit, a percentage only",
};
const logStageOk = (arg) =>
  /^"[a-z0-9:]+"( \+ (JfDebugWord\([A-Za-z0-9_.]+\)|kind))?$/.test(arg);
// The top-level arguments of the call starting at `open` (the index of its "("), or null when the parentheses do not close.
const logCallArgs = (text, open) => {
  const args = [];
  let depth = 0;
  let inText = false;
  let current = "";
  for (let i = open + 1; i < text.length; i++) {
    const ch = text[i];
    if (ch === '"') inText = !inText;
    if (!inText && (ch === "(" || ch === "{" || ch === "[")) depth++;
    if (!inText && (ch === ")" || ch === "}" || ch === "]")) {
      if (depth === 0) {
        args.push(current.trim());
        return args;
      }
      depth--;
    }
    if (!inText && ch === "," && depth === 0) {
      args.push(current.trim());
      current = "";
    } else current += ch;
  }
  return null;
};
// The problems of one line of code (comments already removed), as text; "" when none. `file` is relative to the repo root.
const logLineProblems = (file, code, previous) => {
  const problems = [];
  if (/^\s*(print\b|\?)/i.test(code)) {
    if (file !== "src/source/jellyfin/JfDebug.bs")
      problems.push("a print outside JfDebug.bs");
    else if (!/^\s*#if SB_DEBUG_SIGNIN\s*$/i.test(previous))
      problems.push("a print not directly inside #if SB_DEBUG_SIGNIN");
  }
  for (const m of code.matchAll(/\bJfDebugTrace\(/g)) {
    if (/\bfunction\s+JfDebugTrace\(/i.test(code)) continue;
    const args = logCallArgs(code, m.index + m[0].length - 1);
    if (args === null || args.length !== 3) {
      problems.push(
        "a JfDebugTrace call that is not three arguments on one line",
      );
      continue;
    }
    if (!logStageOk(args[0]))
      problems.push(
        `a JfDebugTrace stage that is not a literal word: ${args[0]}`,
      );
    if (!Object.prototype.hasOwnProperty.call(logNumberReviewed, args[2]))
      problems.push(`an unreviewed JfDebugTrace number: ${args[2]}`);
  }
  return problems.join("; ");
};
section("6h log lines", () => {
  const debugFile = "src/source/jellyfin/JfDebug.bs";
  const refused = [
    ["src/components/X.bs", '    print "url " + plan.url', ""],
    ["src/components/X.bs", "    ? session.token", ""],
    [debugFile, "        print line", "    line = 1"],
    ["src/components/X.bs", '    JfDebugTrace("play", invalid, item.name)', ""],
    [
      "src/components/X.bs",
      '    JfDebugTrace("play:" + item.name, invalid, 0)',
      "",
    ],
    ["src/components/X.bs", "    JfDebugTrace(stage, invalid, 0)", ""],
  ];
  const accepted = [
    [debugFile, "        print line", "    #if SB_DEBUG_SIGNIN"],
    [
      "src/components/X.bs",
      '    JfDebugTrace("video:" + JfDebugWord(state), invalid, m.video.errorCode)',
      "",
    ],
    [
      "src/components/X.bs",
      '    JfDebugTrace("parse:" + kind, parsed, sent.code)',
      "",
    ],
    [
      "src/components/X.bs",
      '    JfDebugTrace("lineup:reason", { reason: traceReason.replace(" ", "") }, invalid)',
      "",
    ],
    ["src/components/X.bs", '    m.status = "printing"', ""],
  ];
  const bad = refused.filter(([f, c, p]) => logLineProblems(f, c, p) === "");
  const wrong = accepted.filter(([f, c, p]) => logLineProblems(f, c, p) !== "");
  record(
    "log line guard: the rule refuses what it should and accepts what it should",
    bad.length === 0 && wrong.length === 0,
    `not refused: ${JSON.stringify(bad)}; wrongly refused: ${JSON.stringify(wrong)}`,
  );

  const files = [];
  const walk = (dir) => {
    for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
      const full = path.join(dir, entry.name);
      if (entry.isDirectory()) walk(full);
      else if (/\.(bs|brs)$/.test(entry.name)) files.push(full);
    }
  };
  walk(path.join(root, "src"));
  const found = [];
  let prints = 0;
  let traces = 0;
  for (const file of files) {
    const rel = path.relative(root, file).split(path.sep).join("/");
    let previous = "";
    fs.readFileSync(file, "utf-8")
      .split("\n")
      .forEach((raw, i) => {
        let code = "";
        let inText = false;
        for (const ch of raw) {
          if (ch === '"') inText = !inText;
          if (!inText && ch === "'") break;
          code += ch;
        }
        if (/^\s*(print\b|\?)/i.test(code)) prints++;
        if (
          /\bJfDebugTrace\(/.test(code) &&
          !/\bfunction\s+JfDebugTrace\(/i.test(code)
        )
          traces++;
        const r = logLineProblems(rel, code, previous);
        if (r) found.push(`${rel}:${i + 1}: ${r}`);
        if (code.trim() !== "") previous = code;
      });
  }
  record(
    `log line guard: ${files.length} files under src/, ${prints} print and ${traces} trace calls, nothing unreviewed`,
    files.length > 40 && prints === 1 && traces > 20 && found.length === 0,
    `${prints} prints; ${found.slice(0, 30).join("\n")}`,
  );
  // The phase timings (ms:*, n:*, bytes:*): each named site is a JfDebugTrace call (the guard above already holds the stage to lowercase letters, digits and colons, plus JfDebugWord(kind) or kind, and the number to a reviewed duration or count), so a debug build prints only these fixed words and numbers. A site that goes missing, or moves to a print, fails here.
  const phaseSites = {
    "src/source/platform/TaskTransfer.bs": [
      '"ms:xfer:" + JfDebugWord(kind)',
      '"bytes:" + JfDebugWord(kind)',
      '"ms:parse:" + JfDebugWord(kind)',
      '"n:items:" + JfDebugWord(kind)',
    ],
    "src/components/SnapshotTask.bs": [
      '"ms:snap:finish"',
      '"ms:snap:walk"',
      '"n:snap:requests"',
      '"ms:snap:steps"',
    ],
    "src/components/LiveScene.bs": [
      '"ms:scene:route"',
      '"ms:scene:snapshot"',
      '"ms:scene:handoff"',
      '"ms:scene:lineup"',
    ],
    "src/components/LineupTask.bs": [
      '"ms:task:engine"',
      '"ms:task:model"',
      '"ms:task:pack"',
    ],
    "src/source/app/LineupFromSnapshot.bs": [
      '"ms:lineup:catalog"',
      '"ms:lineup:candidates"',
      '"n:lineup:candidates"',
      '"ms:lineup:days"',
      '"n:lineup:days"',
      '"ms:lineup:items"',
    ],
  };
  const phaseMissing = [];
  for (const [rel, stages] of Object.entries(phaseSites)) {
    const text = fs.readFileSync(path.join(root, rel), "utf-8");
    for (const stage of stages)
      if (!text.includes(`JfDebugTrace(${stage}, invalid, `))
        phaseMissing.push(`${rel}: ${stage}`);
  }
  record(
    "phase timings: every ms:/n:/bytes: site calls JfDebugTrace (fixed words and numbers; no print, no text)",
    phaseMissing.length === 0,
    phaseMissing.join("; "),
  );
  // The three exit-evidence subs are trace SINKS: JfDebugWord lets 40 letters and digits through, so a call with a token or an id in it would print. Each has EXACTLY ONE call site in src/, with exact argument text, and no other mention of its name (a pointer, a second call).
  const sinks = [
    ["JfDebugKey", "JfDebugKey(key, handled, m.guideOpen, m.channelsOpen)"],
    ["JfDebugGuideAction", "JfDebugGuideAction(action.kind)"],
    ["JfDebugUpdateFinish", "JfDebugUpdateFinish(answer.kind, answer.failure)"],
  ];
  const sinkProblems = [];
  const stripped = files.map((file) => [
    path.relative(root, file).split(path.sep).join("/"),
    fs
      .readFileSync(file, "utf-8")
      .split("\n")
      .map((raw) => {
        let code = "";
        let inText = false;
        for (const ch of raw) {
          if (ch === '"') inText = !inText;
          if (!inText && ch === "'") break;
          code += ch;
        }
        return code;
      })
      .join("\n"),
  ]);
  for (const [name, exact] of sinks) {
    let mentions = 0;
    const calls = [];
    for (const [rel, text] of stripped) {
      mentions += (text.match(new RegExp(`\\b${name}\\b`, "gi")) || []).length;
      for (const line of text.split("\n")) {
        if (
          new RegExp(`\\b${name}\\b`, "i").test(line) &&
          !new RegExp(`^\\s*sub ${name}\\(`, "i").test(line)
        )
          calls.push(`${rel}: ${line.trim()}`);
      }
    }
    // The definition is one mention, the one call another.
    if (
      mentions !== 2 ||
      calls.length !== 1 ||
      !calls[0].startsWith("src/components/LiveScene.bs: ") ||
      calls[0].slice("src/components/LiveScene.bs: ".length) !== exact
    )
      sinkProblems.push(
        `${name}: ${mentions} mentions, calls ${JSON.stringify(calls)}`,
      );
  }
  record(
    "the exit-evidence trace sinks each have exactly one call site in src/, in LiveScene.bs, with exact argument text",
    sinkProblems.length === 0,
    sinkProblems.join("\n"),
  );
});

// Channel marks, slice B1: the bundled PNGs and their manifest (docs/channelmarks.md). Count, names, hashes, PNG structure (every chunk walked and its CRC read, no trailing data), the files listed as plain files, the staged package.
const MARKS_EXPECTED = 113;
const crcTable = (() => {
  const table = new Uint32Array(256);
  for (let n = 0; n < 256; n++) {
    let c = n;
    for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1;
    table[n] = c >>> 0;
  }
  return table;
})();
function crc32(buffer) {
  let c = 0xffffffff;
  for (const byte of buffer) c = crcTable[(c ^ byte) & 0xff] ^ (c >>> 8);
  return (c ^ 0xffffffff) >>> 0;
}
// What is wrong with one mark's bytes; [] when nothing. Never throws: a short or hostile file is a problem to report, not a crash of the run.
function markPngProblems(png) {
  const problems = [];
  const signature = Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]);
  const allowed = new Set(["IHDR", "PLTE", "tRNS", "IDAT", "IEND"]);
  if (png.length >= 16384) problems.push("16 KB or more");
  if (png.length < 33 || !png.subarray(0, 8).equals(signature)) {
    problems.push("not a PNG (too short or no signature)");
    return problems;
  }
  if (
    png.readUInt32BE(8) !== 13 ||
    png.subarray(12, 16).toString("latin1") !== "IHDR"
  ) {
    problems.push("the first chunk is not an IHDR of 13 bytes");
    return problems;
  }
  if (png.readUInt32BE(16) !== 128 || png.readUInt32BE(20) !== 72)
    problems.push("not 128x72");
  if (png[24] !== 8 || png[25] !== 6) problems.push("not 8-bit RGBA");
  if (png[26] !== 0 || png[27] !== 0 || png[28] !== 0)
    problems.push("compression, filter or interlace byte is not 0");
  let at = 8;
  let last = "";
  let lastLength = -1;
  while (at < png.length) {
    if (at + 12 > png.length) {
      problems.push("a chunk header is cut off");
      return problems;
    }
    const length = png.readUInt32BE(at);
    if (at + 12 + length > png.length) {
      problems.push("a chunk runs past the end of the file");
      return problems;
    }
    const type = png.subarray(at + 4, at + 8).toString("latin1");
    if (!allowed.has(type)) problems.push(`chunk ${type}`);
    const crc = png.readUInt32BE(at + 8 + length);
    if (crc32(png.subarray(at + 4, at + 8 + length)) !== crc)
      problems.push(`chunk ${type} has a bad CRC`);
    last = type;
    lastLength = length;
    at += 12 + length;
  }
  if (last !== "IEND" || lastLength !== 0)
    problems.push("the last chunk is not an empty IEND");
  return problems;
}
// The plain files of a folder (a directory or a symlink named like a file is a problem, not something to read).
function listPlainFiles(dir) {
  const files = [];
  const problems = [];
  if (!fs.existsSync(dir)) return { files, problems: ["folder missing"] };
  for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
    if (entry.isFile() && !entry.isSymbolicLink()) files.push(entry.name);
    else problems.push(`${entry.name}: not a plain file`);
  }
  return { files: files.sort(), problems };
}
section("6r channel marks assets", () => {
  const crypto = require("crypto");
  const dir = path.join(root, "src", "images", "channelmarks");
  const listed = listPlainFiles(dir);
  const names = listed.files;
  const manifest = new Map();
  for (const line of fs
    .readFileSync(path.join(root, "docs", "channelmarks.sha256"), "utf-8")
    .split("\n")) {
    const hit = /^([0-9a-f]{64}) {2}src\/images\/channelmarks\/(.+)$/.exec(
      line,
    );
    if (hit) manifest.set(hit[2], hit[1]);
    else if (line !== "") record("manifest line is well formed", false, line);
  }
  const pattern = /^sl_(\d{3})_([a-z0-9-]+)_64dp\.png$/;
  // Each mark has a colour render and a mono one (tinted in Light).
  const colour = names.filter((n) => !n.endsWith("_mono_64dp.png"));
  const monoMissing = colour.filter(
    (n) => !names.includes(n.replace("_64dp.png", "_mono_64dp.png")),
  );
  const parts = colour.map((n) => pattern.exec(n) || []);
  record(
    `there are ${MARKS_EXPECTED} marks, every name is sl_<NNN>_<key>_64dp.png with a _mono one beside it, no key and no number repeats and the folder holds plain files only`,
    colour.length === MARKS_EXPECTED &&
      names.length === 2 * MARKS_EXPECTED &&
      monoMissing.length === 0 &&
      listed.problems.length === 0 &&
      parts.every((p) => p[2] !== undefined) &&
      new Set(parts.map((p) => p[2])).size === MARKS_EXPECTED &&
      new Set(parts.map((p) => p[1])).size === MARKS_EXPECTED,
    `${names.length} files; ${listed.problems.join("; ")}`,
  );
  record(
    "the manifest lists exactly the files in the folder",
    manifest.size === names.length && names.every((n) => manifest.has(n)),
    `${manifest.size} listed`,
  );
  const problems = [];
  for (const name of names) {
    const png = fs.readFileSync(path.join(dir, name));
    if (
      crypto.createHash("sha256").update(png).digest("hex") !==
      manifest.get(name)
    )
      problems.push(`${name}: hash`);
    for (const problem of markPngProblems(png))
      problems.push(`${name}: ${problem}`);
  }
  record(
    "every mark matches its hash and is a well-formed 128x72 8-bit RGBA PNG under 16 KB: chunks walked, CRCs read, IHDR first, IEND last, no trailing data",
    problems.length === 0,
    problems.slice(0, 5).join("; "),
  );
  const staged = path.join(
    root,
    "out",
    ".roku-deploy-staging",
    "images",
    "channelmarks",
  );
  const stagedList = listPlainFiles(staged);
  const stagedProblems = [...stagedList.problems];
  if (stagedList.files.join("\n") !== names.join("\n"))
    stagedProblems.push("the staged names differ from the folder's");
  else
    for (const name of stagedList.files)
      if (
        crypto
          .createHash("sha256")
          .update(fs.readFileSync(path.join(staged, name)))
          .digest("hex") !== manifest.get(name)
      )
        stagedProblems.push(`${name}: staged hash`);
  record(
    "the staged package carries exactly the marks, byte for byte as the manifest says",
    stagedProblems.length === 0,
    stagedProblems.slice(0, 5).join("; ") + " (run npm run build first)",
  );
  // The checker itself, on hostile input: it reports, never throws.
  const good = fs.readFileSync(path.join(dir, names[0]));
  const crcBad = Buffer.from(good);
  crcBad[40] ^= 1;
  const cases = [
    ["a signature and nothing else", good.subarray(0, 8)],
    ["a short file with the signature", good.subarray(0, 20)],
    ["a file cut inside a chunk", good.subarray(0, good.length - 7)],
    ["trailing data after IEND", Buffer.concat([good, Buffer.from([1, 2, 3])])],
    ["a flipped byte (CRC)", crcBad],
    ["a file with no IEND", good.subarray(0, good.length - 12)],
  ];
  const missed = cases
    .filter(([, bytes]) => {
      try {
        return markPngProblems(bytes).length === 0;
      } catch {
        return true;
      }
    })
    .map(([label]) => label);
  record(
    "the PNG checker reports a short, cut, extended, corrupt or IEND-less file and never throws",
    missed.length === 0 && markPngProblems(good).length === 0,
    missed.join("; "),
  );
  const tmp = fs.mkdtempSync(path.join(require("os").tmpdir(), "marks-"));
  try {
    fs.mkdirSync(path.join(tmp, "dir.png"));
    fs.writeFileSync(path.join(tmp, "plain.png"), good);
    fs.symlinkSync(path.join(tmp, "plain.png"), path.join(tmp, "link.png"));
    const found = listPlainFiles(tmp);
    record(
      "a directory or a symlink named like a mark is reported, not read",
      found.files.join() === "plain.png" && found.problems.length === 2,
      JSON.stringify(found),
    );
  } finally {
    fs.rmSync(tmp, { recursive: true, force: true });
  }
});

// "The set" images (docs/set-art.md): exactly these files, each at the size it is drawn, and staged.
section("6x set art", () => {
  const wanted = {
    "slate-day.jpg": "1920x1080",
    "slate-night.jpg": "1920x1080",
    "slate-setup-night.jpg": "1920x1080",
    "key-cap.9.png": "38x38",
    "stan-bezel.png": "124x121",
    "tube-guide-day.png": "798x528",
    "tube-guide-night.png": "798x528",
    "wordmark-day.png": "235x60",
    "wordmark-footer-day.png": "157x40",
    "wordmark-footer-night.png": "157x40",
    "wordmark-night.png": "235x60",
    "wordmark-stacked-day.png": "272x160",
    "wordmark-stacked-night.png": "272x160",
  };
  // A PNG's size is in IHDR; a JPEG's is in its start-of-frame segment.
  const size = (b) => {
    if (b.subarray(1, 4).toString() === "PNG")
      return `${b.readUInt32BE(16)}x${b.readUInt32BE(20)}`;
    for (let at = 2; at + 9 < b.length; at += 2 + b.readUInt16BE(at + 2))
      if (b[at + 1] >= 0xc0 && b[at + 1] <= 0xc2)
        return `${b.readUInt16BE(at + 7)}x${b.readUInt16BE(at + 5)}`;
    return "unknown";
  };
  for (const [label, dir] of [
    ["src/images/set", path.join(root, "src", "images", "set")],
    [
      "the staged package",
      path.join(root, "out", ".roku-deploy-staging", "images", "set"),
    ],
  ]) {
    const listed = listPlainFiles(dir);
    const wrong = listed.files.filter(
      (n) => size(fs.readFileSync(path.join(dir, n))) !== wanted[n],
    );
    record(
      `${label} holds exactly the set's images, each at its size`,
      listed.problems.length === 0 &&
        wrong.length === 0 &&
        listed.files.join() === Object.keys(wanted).sort().join(),
      [...listed.problems, ...wrong].join("; ") + " (run npm run build first)",
    );
  }
});

// The manifest's icons and splash screens (the manifest reference; the issue cites certification 6.4 for the splash art and opaque,
// broadcast-safe colours, which is not checked against Roku's page): each attribute is a pkg: URI to a PNG of the size the reference
// gives that is in the STAGED package (out/.roku-deploy-staging, what bsconfig.json's "files" puts there), and opaque (no alpha
// channel, no tRNS chunk). A missing one keeps the app off devices after publication.
section("6i manifest art", () => {
  const wanted = {
    mm_icon_focus_fhd: [540, 405],
    mm_icon_focus_hd: [290, 218],
    splash_screen_fhd: [1920, 1080],
    splash_screen_hd: [1280, 720],
    splash_screen_sd: [720, 480],
  };
  const manifest = {};
  for (const line of fs
    .readFileSync(path.join(root, "src", "manifest"), "utf-8")
    .split("\n")) {
    const at = line.indexOf("=");
    if (at > 0 && !line.startsWith("#"))
      manifest[line.slice(0, at).trim()] = line.slice(at + 1).trim();
  }
  const staging = path.join(root, "out", ".roku-deploy-staging");
  const signature = Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]);
  for (const [key, [width, height]] of Object.entries(wanted)) {
    const uri = manifest[key] || "";
    const file = path.join(staging, uri.replace(/^pkg:\//, ""));
    let problem = "";
    if (uri === "") problem = "missing from the manifest";
    else if (!uri.startsWith("pkg:/")) problem = "not a pkg: URI";
    else if (!fs.existsSync(file)) problem = "file not in the staged package";
    else {
      const png = fs.readFileSync(file);
      const isPng =
        png.length > 33 &&
        png.subarray(0, 8).equals(signature) &&
        png.subarray(12, 16).toString() === "IHDR";
      if (!isPng) problem = "not a PNG";
      else if (
        png.readUInt32BE(16) !== width ||
        png.readUInt32BE(20) !== height
      )
        problem = `size is not ${width}x${height}`;
      else if (png[25] === 4 || png[25] === 6 || png.includes("tRNS"))
        problem = "has transparency";
    }
    record(
      `manifest ${key}: ${width}x${height} opaque PNG in the package`,
      problem === "",
      problem,
    );
  }
});

// Roku's static analysis flags a channel that never fires AppLaunchComplete (an error), and measures the launch to it. MainScene fires it
// once, from onLiveRendered, when LiveScene's `rendered` field goes true: a picture playing, or a card where the scene rests (a failure,
// an empty lineup, a station break, a slate or off air). These are source checks (SceneGraph does not run headless): each is anchored to
// the body of its routine, full-line comments are stripped, and a trailing comment holding a call does not count.
section("6j launch beacons", () => {
  const code = (file) =>
    fs
      .readFileSync(path.join(root, "src", "components", file), "utf-8")
      .replace(/^\s*'.*$/gm, "");
  const body = (src, name) => {
    const at = src.search(new RegExp(`^(sub|function) ${name}\\(`, "m"));
    if (at < 0) return "";
    const end = src.indexOf("\nend ", at);
    return src.slice(at, end < 0 ? src.length : end);
  };
  const main = code("MainScene.bs");
  const live = code("LiveScene.bs");
  const lives = body(live, "onVideoState");
  const playing = lives.slice(lives.indexOf('state = "playing"'));
  const rendered = /m\.top\.rendered = true/;
  record(
    "MainScene signals AppLaunchComplete once, from onLiveRendered, behind m.launchSignalled",
    /not m\.launchSignalled/.test(body(main, "onLiveRendered")) &&
      // the order is the point: close any open dialog pair, latch, then signal, so Complete can never follow Launch
      /endDialogBeacon\(\)[\s\S]*m\.launchSignalled = true[\s\S]*signalBeacon\("AppLaunchComplete"\)/.test(
        body(main, "onLiveRendered"),
      ) &&
      (main.match(/signalBeacon\("AppLaunchComplete"\)/g) || []).length === 1 &&
      !/'[^"\n]*signalBeacon/.test(main) &&
      /observeField\("rendered", "onLiveRendered"\)/.test(main),
    "AppLaunchComplete is not signalled once, behind m.launchSignalled, from onLiveRendered",
  );
  record(
    "LiveScene is rendered when a picture plays",
    rendered.test(playing.slice(0, playing.indexOf("else if", 10))),
    'no rendered in the "playing" branch of onVideoState',
  );
  record(
    "LiveScene is rendered at a rest card",
    rendered.test(body(live, "showRestCard")),
    "showRestCard does not set rendered",
  );
  const airNow = body(live, "airNow");
  record(
    "LiveScene is rendered at the tail of airNow (hold, break and off air), not in a wait",
    // after the last `end if`, so outside every branch; and not before the block timer is armed (the "One moment" start gap)
    rendered.test(airNow.slice(airNow.lastIndexOf("end if"))) &&
      !rendered.test(
        airNow.slice(
          0,
          airNow.indexOf("armBlockTimer(nowMs, what.nextChangeMs)"),
        ),
      ),
    "airNow does not set rendered after its branches, or sets it in the start-gap wait",
  );
  const restSites = [
    'showRestStan("noChannels", invalid, "OK to try again", "StationBreak", "Your library could not be turned into channels',
    'showRestStan("noChannels", invalid, "OK to try again", "StationBreak", "Your library does not have enough',
    'showRestStan("tooSmall", invalid, "", "StationBreak", "Your library is too small',
    'showRestCard("StationBreak", "Nothing is on right now")',
    "showRestCard(model.headline, model.line)",
    'showRestCard("Playback problem", "Error "',
    'showRestStan("trouble", invalid, "", "Playback problem", "This programme',
  ];
  record(
    "LiveScene shows its resting cards with showRestCard",
    restSites.every((site) => live.includes(site)),
    `a resting card is not shown with showRestCard: ${restSites.filter((site) => !live.includes(site)).join(" | ")}`,
  );
  record(
    "LiveScene sets rendered nowhere else: not in showCard, and exactly five places (showRestCard and showRestStan are two of them)",
    !rendered.test(body(live, "showCard")) &&
      rendered.test(body(live, "showRestStan")) &&
      !rendered.test(body(live, "showStan")) &&
      (live.match(/m\.top\.rendered = true/g) || []).length === 5,
    "rendered is set in showCard (the Loading cards) or the number of places changed",
  );
  record(
    "LiveScene is rendered at the no-stream stand-in card, not at One moment",
    /activeSession\(\) = invalid[\s\S]*m\.top\.rendered = true/.test(
      body(live, "showChannelCard"),
    ),
    "showChannelCard's no-session card does not set rendered",
  );
  const signIn = code("SignInScene.bs");
  const snapTask = code("SnapshotTask.bs");
  record(
    "#259 device run: the kept library is written BEFORE the result is set, and sign-out clears it on a Task (roFileSystem is not made on the render thread)",
    snapTask.indexOf("SnapshotCacheFileWrite(") > 0 &&
      snapTask.indexOf("SnapshotCacheFileWrite(") <
        snapTask.indexOf("m.top.result = JfOk(current.snapshot)") &&
      !/SnapshotCacheDeviceIo\(/.test(signIn) &&
      /CreateObject\("roSGNode", "KeptClearTask"\)/.test(
        body(signIn, "forgetSession"),
      ) &&
      /SnapshotCacheFileClear\(SnapshotCacheDeviceIo\(\)\)/.test(
        code("KeptClearTask.bs"),
      ),
    "the write comes after the result, or SignInScene touches the file system on the render thread",
  );
  record(
    "#366: a full walk and a kept-library hit each mark the first sync done, before the result is set",
    /FirstSyncMark\(session\.userId\)\s+m\.top\.result = JfOk\(current\.snapshot\)/.test(
      snapTask,
    ) &&
      /FirstSyncMark\(userId\)\s+m\.top\.result = JfOk\(built\.value\)/.test(
        snapTask,
      ),
    "SnapshotTask does not mark the flag, or marks it after the result (the scene stops the task then)",
  );
  record(
    "#262: MainScene sends an expired session to SignInScene.sessionExpired",
    /m\.signin\.callFunc\("sessionExpired"\)/.test(
      body(main, "onSessionExpired"),
    ),
    "MainScene does not call sessionExpired",
  );
  record(
    "MainScene brackets the sign-in with one dialog pair, only before AppLaunchComplete",
    (main.match(/signalBeacon\("AppDialogInitiate"\)/g) || []).length === 1 &&
      (main.match(/signalBeacon\("AppDialogComplete"\)/g) || []).length === 1 &&
      /^\s*if m\.launchSignalled\s*\n\s*return/m.test(body(main, "onAsking")) &&
      /not m\.dialogOpen[\s\S]*signalBeacon\("AppDialogInitiate"\)/.test(
        body(main, "onAsking"),
      ) &&
      /signalBeacon\("AppDialogComplete"\)/.test(
        body(main, "endDialogBeacon"),
      ) &&
      /endDialogBeacon\(\)/.test(body(main, "showLive")) &&
      /signin\.observeField\("asking", "onAsking"\)/.test(main) &&
      /picker\.observeField\("asking", "onAsking"\)/.test(main) &&
      /DialogBeaconStep\(/.test(body(main, "onAsking")),
    "the dialog pair is not signalled once each, behind m.launchSignalled and m.dialogOpen, with showLive closing it",
  );
  record(
    "SignInScene revokes a sign-in it does not keep (a failed session or a failed store write), at the call's origin",
    /stored = SessionStoreWrite\(/.test(body(signIn, "onAuthenticated")) &&
      /if JfRevokeNeeded\(made, stored\)[\s\S]*revokeLateSignIn\(result, origin\)/.test(
        body(signIn, "onAuthenticated"),
      ) &&
      /onAuthenticated\(result, node\.origin\)/.test(signIn),
    "onAuthenticated does not revoke at the origin on every failure after a successful answer",
  );
  record(
    "SignInScene: the found-server screen keeps the server screen's step and headline (#262)",
    /findNode\("foundStep"\)\.text = ServerStepMarker\(\)/.test(signIn) &&
      /findNode\("foundHeadline"\)\.text = ServerHeadline\(\)/.test(signIn),
    "the found-server screen lost its step or headline",
  );
  record(
    "SignInScene: every cancel goes through stepCancelled, which shows the server screen (#262)",
    /m\.preset = invalid\s+showServer\(\)/.test(
      body(signIn, "stepCancelled"),
    ) && !/Sign-in was cancelled|cancelledAt/.test(signIn),
    "a cancel no longer goes to the server screen",
  );
  record(
    "SignInScene treats Back on the cleartext, password-fallback and Quick Connect needed dialogs as Cancel",
    /observeFieldScoped\("wasClosed", "onChoiceDialogClosed"\)/.test(
      body(signIn, "chooseOrCancel"),
    ) &&
      /"confirm"[\s\S]*"passwordFallback"[\s\S]*closeDialog\(\)[\s\S]*stepCancelled\(\)/.test(
        body(signIn, "onChoiceDialogClosed"),
      ) &&
      /chooseOrCancel\(CleartextTitle\(\)/.test(signIn) &&
      /chooseOrCancel\("Quick Connect is off"/.test(signIn) &&
      /"quickConnectNeeded"[\s\S]*closeDialog\(\)/.test(
        body(signIn, "onChoiceDialogClosed"),
      ) &&
      /chooseOrCancel\("Quick Connect",/.test(
        body(signIn, "showQuickConnectNeeded"),
      ),
    "Back on the cleartext confirmation, the Quick Connect off dialog or the Quick Connect needed dialog is not a cancel",
  );
  record(
    "SignInScene lists Cancel first on the cleartext question, and only the second button accepts it (#262)",
    /CleartextBody\(m\.address\.viaFallback\)/.test(signIn) &&
      /\[CleartextCancel\(\), CleartextConnect\(\)\]/.test(signIn) &&
      /m\.step = "confirm"\s*if index = 1\s*m\.acknowledgement = m\.address/.test(
        body(signIn, "onDialogButton"),
      ),
    "the focused button accepts an unencrypted connection",
  );
  record(
    "SignInScene sets asking true when a dialog opens and false when signed in or cancelled",
    /m\.top\.asking = true/.test(body(signIn, "openDialog")) &&
      /m\.top\.asking = false[\s\S]*m\.top\.signedIn = true/.test(
        body(signIn, "becomeSignedIn"),
      ) &&
      /m\.top\.asking = false/.test(body(signIn, "cancelSignIn")) &&
      /id="asking"/.test(
        fs.readFileSync(
          path.join(root, "src", "components", "SignInScene.xml"),
          "utf-8",
        ),
      ),
    "asking is not set in openDialog, becomeSignedIn (before signedIn) and cancelSignIn, or not declared",
  );
  record(
    "LiveScene declares the rendered field",
    /id="rendered"/.test(
      fs.readFileSync(
        path.join(root, "src", "components", "LiveScene.xml"),
        "utf-8",
      ),
    ),
    "LiveScene.xml has no rendered field",
  );
});

// A Sign out in a demo launch (a stream or synthetic library handed in at launch, never signed in) sets signedIn false over false. Without
// alwaysNotify MainScene never hears it, showSignIn never runs and the address prompt opens over the live scene. Source checks (SceneGraph
// does not run headless), anchored to the field and to signOut.
section("6l sign-out notify", () => {
  const xml = fs.readFileSync(
    path.join(root, "src", "components", "SignInScene.xml"),
    "utf-8",
  );
  const code = fs
    .readFileSync(
      path.join(root, "src", "components", "SignInScene.bs"),
      "utf-8",
    )
    .replace(/^\s*'.*$/gm, "");
  const bodyOf = (name) => {
    const at = code.search(new RegExp(`^(sub|function) ${name}\\(`, "m"));
    return at < 0 ? "" : code.slice(at, code.indexOf("\nend ", at));
  };
  const signOut = bodyOf("signOut");
  const forget = bodyOf("forgetSession");
  record(
    "SignInScene.signedIn notifies on every set, so a demo launch's Sign out reaches MainScene",
    /<field id="signedIn"[^>]*alwaysNotify="true"/.test(xml),
    "the signedIn field lacks alwaysNotify",
  );
  const mainText = fs
    .readFileSync(path.join(root, "src", "components", "MainScene.bs"), "utf-8")
    .replace(/^\s*'.*$/gm, "");
  const onSignedInAt = mainText.search(/^sub onSignedIn\(/m);
  const onSignedIn =
    onSignedInAt < 0
      ? ""
      : mainText.slice(
          onSignedInAt,
          mainText.indexOf("\nend sub", onSignedInAt),
        );
  record(
    "signedIn is written in exactly two places (an event: every write reaches MainScene), and MainScene sends false to showSignIn",
    (code.match(/m\.top\.signedIn = /g) || []).length === 2 &&
      /m\.top\.signedIn = true/.test(code) &&
      /showLive\(\)[\s\S]*else[\s\S]*showSignIn\(\)/.test(onSignedIn),
    "SignInScene writes signedIn somewhere new, or MainScene.onSignedIn no longer shows the sign-in on false",
  );
  record(
    "SignInScene.signOut sets signedIn false before it asks for the address",
    /m\.top\.signedIn = false/.test(forget) &&
      /forgetSession\(\)[\s\S]*askAddress\(\)/.test(signOut),
    "signOut no longer sets signedIn false ahead of askAddress",
  );
  const authAt = code.search(/^sub onAuthenticated\(/m);
  const authenticated =
    authAt < 0 ? "" : code.slice(authAt, code.indexOf("\nend sub", authAt));
  // A source check, deliberately textual: it pins WHERE the clear is called (a runtime test would need the scene's registry and node tree); a rename of
  // LibraryChoiceClear has to move this check with it.
  record(
    "the library choice is cleared on a new sign-in only (LibrarySetupOnNewSignIn, once, in onAuthenticated), never on sign-out",
    (code.match(/LibrarySetupOnNewSignIn\(/g) || []).length === 1 &&
      /LibrarySetupOnNewSignIn\(/.test(authenticated) &&
      !/LibrarySetupOnNewSignIn|LibraryChoiceClear|LibraryChoiceWrite/.test(
        signOut + forget,
      ) &&
      !/LibraryChoiceClear\(/.test(code),
    "LibrarySetupOnNewSignIn moved: it must run once, in onAuthenticated, and never in signOut; the scene never calls LibraryChoiceClear itself",
  );
  // onAuthenticated is the one place that clears, so every route into it must be an interactive sign-in. The routes today are the password result (the
  // debug preset goes through it too) and Quick Connect; a new caller, in any form, fails here so that someone decides whether it may clear the choice.
  const callerSubs = [];
  let inSub = "";
  for (const line of code.split("\n")) {
    const head = /^\s*(?:sub|function)\s+(\w+)\b/i.exec(line);
    if (head !== null) {
      inSub = head[1];
      if (head[1] === "onAuthenticated") continue;
    }
    if (/\bonAuthenticated\(/.test(line)) callerSubs.push(inSub);
  }
  record(
    "onAuthenticated is called from exactly the password result and Quick Connect",
    callerSubs.length === 2 &&
      callerSubs.includes("onTaskResult") &&
      callerSubs.includes("finishQuickConnect"),
    `onAuthenticated is called from [${callerSubs.join(", ")}]: it clears the library choice, so a new caller must be an interactive sign-in (see LibrarySetupOnNewSignIn); update this check with it`,
  );
});

// 6q. The scripts each component includes cover what the files it includes say they need. Every component lists its scripts by hand, and a missing one only
// fails on a device ("function not found") or in the compiler where a call site exists. A source file's header says what it needs ("Needs A.bs, core/B.bs and
// C.bs."): each component that includes the file must include those too. A header that says "Needs" but that this check cannot read FAILS (a reworded one
// would otherwise read as "no dependencies"), and the files in `mustNeed` must carry a readable one. Textual on purpose: the headers are the contract.
section("6q component script closure", () => {
  const mustNeed = [
    "source/app/AccountValuesBudget.bs",
    "source/app/LibrarySetup.bs",
    "source/app/ViewerChoicesOrder.bs",
    "source/platform/AccountKey.bs",
    "source/platform/LibraryChoiceStore.bs",
    "source/platform/HouseholdFlagStore.bs",
  ];
  const sourceRoot = path.join(root, "src", "source");
  const byName = {};
  const walk = (dir) => {
    for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
      const full = path.join(dir, entry.name);
      if (entry.isDirectory()) walk(full);
      else if (entry.name.endsWith(".bs"))
        (byName[entry.name] = byName[entry.name] || []).push(
          path.relative(path.join(root, "src"), full).split(path.sep).join("/"),
        );
    }
  };
  walk(sourceRoot);
  // { said, names, partial }: whether the header says "Needs" (at the start of a sentence, any case), the file names it lists, and whether the list ended
  // anywhere but at the sentence's full stop (a header read in part would read as fewer dependencies). The header is the FIRST comment block of the file (after
  // the licence line): it ends at the first blank or code line.
  const needsOf = (file) => {
    const head = [];
    let started = false;
    for (const line of fs
      .readFileSync(path.join(root, "src", file), "utf-8")
      .split("\n")) {
      if (!started && (line.trim() === "" || /^'\s*SPDX-License/.test(line)))
        continue;
      started = true;
      if (line.startsWith("'")) head.push(line.slice(1).trim());
      else break;
    }
    const text = head.join(" ");
    const said = /(^|[.!?]\s+)needs\s/i.exec(text);
    // The loose detector: "needs" within 30 characters of a .bs file name anywhere in the block. A file where it hits but the strict reader does not has a header this check cannot see ("Needs" after a
    // colon, a semicolon or a dash, in a second paragraph, or a first line that is not the licence line): it would read as "no dependencies".
    // Plain English "needs" is everywhere (13 files use it), so the detector is "needs" followed within 30 characters by a .bs file name. KNOWN LIMIT: a prose
    // sentence with "needs" shortly before a .bs name would be flagged (reword it); a dependency declared further than 30 characters away would not be.
    const loose = /\bneeds\b[^.]{0,30}?[\w/]+\.bs\b/i.test(text);
    if (said === null) return { said: false, names: [], partial: false, loose };
    let rest = text.slice(said.index + said[0].length);
    const names = [];
    for (;;) {
      const hit =
        /^\s*([\w/]+\.bs)(\s*\([^)]*\))?(\s*,\s*and\s+|\s*,\s*|\s+and\s+)?/.exec(
          rest,
        );
      if (hit === null) break;
      names.push(hit[1].split("/").pop());
      rest = rest.slice(hit[0].length);
    }
    return {
      said: true,
      names,
      partial: !/^\.(\s|$)/.test(rest.trim()),
      loose,
    };
  };
  const problems = [];
  const read = {};
  const all = Object.values(byName).flat();
  for (const file of all) read[file] = needsOf(file);
  for (const file of all) {
    if (read[file].said && read[file].names.length === 0)
      problems.push(
        `${file}: a sentence starts with "Needs" but no .bs file names follow (reword it, or list the files it needs)`,
      );
    else if (read[file].loose && !read[file].said)
      problems.push(
        `${file}: the first comment block says "needs" but not as "Needs <files>." at the start of a sentence, so this check cannot read it`,
      );
    else if (read[file].partial)
      problems.push(
        `${file}: the "Needs" list is only partly read (it must end at a full stop)`,
      );
  }
  for (const file of mustNeed) {
    if (!(file in read) || read[file].names.length === 0)
      problems.push(`${file} must carry a readable "Needs ..." header`);
  }
  const componentsDir = path.join(root, "src", "components");
  for (const xmlName of fs
    .readdirSync(componentsDir)
    .filter((name) => name.endsWith(".xml"))) {
    const included = [
      ...fs
        .readFileSync(path.join(componentsDir, xmlName), "utf-8")
        .matchAll(/uri="pkg:\/([^"]+\.bs)"/g),
    ].map((hit) => hit[1]);
    for (const file of included.filter((f) => f in read)) {
      for (const need of read[file].names) {
        const found = byName[need] || [];
        if (found.length !== 1)
          problems.push(`${file} needs ${need}, which is not exactly one file`);
        else if (!included.includes(found[0]))
          problems.push(`${xmlName} includes ${file} but not ${found[0]}`);
      }
    }
  }
  // The library write is internal to the app seam: only LibrarySetup.bs calls LibraryChoiceWrite, and LibrarySetupSaveIn (the injectable one) is for the headless tests.
  // A caller anywhere else could point the write at another section or build its own budget. TEXTUAL, so a convention check and not a guarantee: it strips full-line
  // comments and looks for the name (a call or a function reference); the store's own checks (the budget must be this account's) are what guard the write.
  const callers = { write: [], saveIn: [] };
  const scan = (dir) => {
    for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
      const full = path.join(dir, entry.name);
      if (entry.isDirectory()) scan(full);
      else if (entry.name.endsWith(".bs")) {
        const rel = path
          .relative(path.join(root, "src"), full)
          .split(path.sep)
          .join("/");
        const code = fs.readFileSync(full, "utf-8").replace(/^\s*'.*$/gm, "");
        if (
          /\bLibraryChoiceWrite\b/.test(code) &&
          !/^source\/(app\/LibrarySetup|platform\/LibraryChoiceStore)\.bs$/.test(
            rel,
          )
        )
          callers.write.push(rel);
        if (
          /\bLibrarySetupSaveIn\b/.test(code) &&
          rel !== "source/app/LibrarySetup.bs"
        )
          callers.saveIn.push(rel);
      }
    }
  };
  scan(path.join(root, "src"));
  record(
    "LibraryChoiceWrite is called only by LibrarySetup.bs and LibrarySetupSaveIn only inside it (the seam opens its own section and registry)",
    callers.write.length === 0 && callers.saveIn.length === 0,
    `outside callers: LibraryChoiceWrite in [${callers.write.join(", ")}], LibrarySetupSaveIn in [${callers.saveIn.join(", ")}]`,
  );
  const picker = fs
    .readFileSync(path.join(sourceRoot, "ui", "LibraryPicker.bs"), "utf-8")
    .replace(/^\s*'.*$/gm, "");
  const internal = picker.match(
    /\b(LibraryIsText|LibraryIdIn|LibraryIdListUsable|LibraryIdsDistinct|LibraryIdUsable|LibraryIsVideoEntry)\(/g,
  );
  record(
    "the picker model uses only the rules module's documented functions, never its internal helpers",
    internal === null,
    `LibraryPicker.bs calls ${internal === null ? "" : internal.join(", ")}: expose what it needs from LibraryDefaults.bs instead`,
  );
  // The router's wiring in the live scene (Textual: a convention check, the pure decisions are tested headless in 4u).
  const strip = (file) =>
    fs
      .readFileSync(path.join(root, "src", "components", file), "utf-8")
      .replace(/^\s*'.*$/gm, "");
  const scene = strip("LiveScene.bs");
  const subOf = (code, name) => {
    const at = code.search(new RegExp(`^sub ${name}\\(`, "m"));
    return at < 0 ? "" : code.slice(at, code.indexOf("\nend sub", at));
  };
  const sceneXml = fs.readFileSync(
    path.join(root, "src", "components", "LiveScene.xml"),
    "utf-8",
  );
  record(
    "a library choice saved mid-load cancels and refetches: onLibraryChoiceChanged decides with LibraryLoadOnChoiceChanged and restarts through beginLibrary, which stops both tasks first",
    /LibraryLoadOnChoiceChanged\(/.test(
      subOf(scene, "onLibraryChoiceChanged"),
    ) &&
      /beginLibrary\(\)/.test(subOf(scene, "onLibraryChoiceChanged")) &&
      /stopLibraryTask\(\)/.test(subOf(scene, "startLibraryLoad")) &&
      /m\.routeTask\.cancel = true/.test(subOf(scene, "stopLibraryTask")) &&
      /m\.loadTask\.cancel = true/.test(subOf(scene, "stopLibraryTask")) &&
      /unobserveField\("result"\)[\s\S]*m\.routeTask\.cancel = true/.test(
        subOf(scene, "stopLibraryTask"),
      ) &&
      /m\.loadTask\.unobserveField\("result"\)[\s\S]*m\.loadTask\.cancel = true/.test(
        subOf(scene, "stopLibraryTask"),
      ) &&
      /<field id="libraryChoiceChanged"[^>]*alwaysNotify="true"/.test(sceneXml),
    "the scene no longer restarts the load from the top when the library choice changes",
  );
  record(
    "the load routes before it reads: beginLibrary starts LibrariesTask (never SnapshotTask), and the snapshot starts only from followRoute's fetch route",
    /"LibrariesTask"/.test(subOf(scene, "startLibraryLoad")) &&
      !/"SnapshotTask"/.test(subOf(scene, "startLibraryLoad")) &&
      /"SnapshotTask"/.test(subOf(scene, "beginSnapshot")) &&
      (scene.match(/\bbeginSnapshot\(\)/g) || []).length === 2 &&
      /beginSnapshot\(\)/.test(subOf(scene, "followRoute")) &&
      /libraryRoute = /.test(subOf(scene, "showPicker")) &&
      /LibraryRouteEvent\(/.test(subOf(scene, "showPicker")) &&
      /m\.loadState = "picking"/.test(subOf(scene, "showPicker")) &&
      // Published ONCE, and last: no card or state change follows it, so the host never sees the route before the scene is done with the view.
      (scene.match(/m\.top\.libraryRoute = /g) || []).length === 2 &&
      /m\.top\.libraryRoute = \{\}/.test(subOf(scene, "clearLibraryRoute")) &&
      /clearLibraryRoute\(\)/.test(subOf(scene, "startLibraryLoad")) &&
      /clearLibraryRoute\(\)/.test(subOf(scene, "endSession")) &&
      !/m\.top\.libraryRoute = [^\n]*\n[\s\S]*\b(show\w*|m\.loadState = )/.test(
        subOf(scene, "showPicker"),
      ) &&
      /followRoute\(/.test(subOf(scene, "onRouteResult")),
    "the snapshot is started from somewhere other than the router's fetch route (or the router was bypassed)",
  );
  // The routes: ONE followRoute for the router's result and a failed fetch; the stub is replaced when a picker is wired; every load state the scene sets is in the one list.
  const onSnap = subOf(scene, "onSnapshotResult");
  const stateList = [
    ...(/function LoadStateActions\(\)[^\n]*\n\s*return \{([^}]*)\}/.exec(
      fs.readFileSync(path.join(sourceRoot, "app", "LoadState.bs"), "utf-8"),
    ) || [null, ""])[1].matchAll(/(\w+):/g),
  ].map((x) => x[1]);
  const setStates = [...scene.matchAll(/m\.loadState = "([^"]*)"/g)].map(
    (x) => x[1],
  );
  const pickerWired = fs
    .readdirSync(path.join(root, "src", "components"))
    .filter((f) => f.endsWith(".bs") && f !== "LiveScene.bs")
    .some((f) => /\bLibraryPicker\w*\(/.test(strip(f)));
  record(
    "one followRoute takes the router's result and a failed fetch, and the picker stub is gone now that a picker is wired into a component",
    /followRoute\(/.test(subOf(scene, "onRouteResult")) &&
      /loadFailed\(result, true\)/.test(onSnap) &&
      /followRoute\(LibraryRouteAfterFetchFailure\(/.test(
        subOf(scene, "loadFailed"),
      ) &&
      !/SessionExpired/.test(onSnap) &&
      /LibraryAfterFetchAction\(plan, m\.library\.restarted\)/.test(
        subOf(scene, "followRoute"),
      ) &&
      /restartRouterOnce\(\)/.test(subOf(scene, "followRoute")) &&
      /m\.library\.restarted = true[\s\S]*startLibraryLoad\(\)/.test(
        subOf(scene, "restartRouterOnce"),
      ) &&
      // The guard is cleared in exactly two places: the record's reset (init and endSession call it) and a load start that does not keep it.
      (scene.match(/restarted(: | = )false/g) || []).length === 2 &&
      /m\.library\.restarted = false/.test(subOf(scene, "beginLibrary")) &&
      /startLibraryLoad\(\)/.test(subOf(scene, "beginLibrary")) &&
      /resetLibraryState\(\)/.test(subOf(scene, "init")) &&
      /resetLibraryState\(\)/.test(subOf(scene, "endSession")) &&
      (scene.match(/startLibraryLoad\(\)/g) || []).length === 3 &&
      (scene.match(/\bfollowRoute\(/g) || []).length === 3 &&
      pickerWired &&
      !/showPickerStub/.test(scene),
    "the routes no longer go through followRoute, or a picker is wired while showPickerStub is still in LiveScene.bs (5c replaces the stub)",
  );
  record(
    "every load state LiveScene sets is in the one table (LoadStateActions, LoadState.bs)",
    stateList.length > 0 &&
      setStates.every((x) => x === "" || stateList.includes(x)),
    `LiveScene sets [${[...new Set(setStates)].join(", ")}], the list is [${stateList.join(", ")}]`,
  );
  // Every way out of "picking" goes through startLibraryLoad or endSession (both take the picker back with clearLibraryRoute), or is gated away while it is up: the load state is set only
  // at the sites below (the task results that set it are gated on the "loading", "choosing" and "ready" states by ResultGate.bs), the mode only where noted, and the synthetic switch
  // returns while a session is active. A NEW site fails this check so that someone decides how it leaves "picking".
  const siteSubs = (re) => {
    const names = new Set();
    let inSub = "";
    for (const line of scene.split("\n")) {
      const head = /^\s*(?:sub|function)\s+(\w+)\b/i.exec(line);
      if (head !== null) inSub = head[1];
      if (re.test(line)) names.add(inSub);
    }
    return [...names].sort();
  };
  const loadStateSites = siteSubs(/^\s*m\.loadState = "/);
  const modeSites = siteSubs(/^\s*m\.mode = "/);
  record(
    "every way out of the picking state is accounted for: the load state and the mode are set only at the known sites, and the synthetic switch yields to a session",
    JSON.stringify(loadStateSites) ===
      JSON.stringify(
        [
          "endSession",
          "init",
          "loadFailed",
          "onLineup",
          "onSnapshotResult",
          "showFamilyEmpty",
          "showLoadFailedCard",
          "showPicker",
          "startLibraryLoad",
        ].sort(),
      ) &&
      JSON.stringify(modeSites) ===
        JSON.stringify(
          [
            "endSession",
            "init",
            "onStreamChanged",
            "onSyntheticLibraryChanged",
            "startLibraryLoad",
          ].sort(),
        ) &&
      /activeSession\(\) <> invalid[\s\S]*return/.test(
        subOf(scene, "onSyntheticLibraryChanged"),
      ) &&
      /m\.mode = ""[\s\S]*m\.mode = "standin"/.test(
        subOf(scene, "onStreamChanged"),
      ),
    `load state set in [${loadStateSites.join(", ")}], mode set in [${modeSites.join(", ")}]: a new site must leave "picking" through startLibraryLoad or endSession`,
  );
  // CONVENTION CHECKS (textual): these read source text, so they catch the usual slips and not a determined one; the store and task code are what guard the token.
  const libTask = strip("LibrariesTask.bs");
  const libXml = fs.readFileSync(
    path.join(root, "src", "components", "LibrariesTask.xml"),
    "utf-8",
  );
  const setFields = (libTask.match(/m\.top\.\w+\s*=/g) || []).map((x) =>
    x.replace(/\s*=$/, ""),
  );
  const libFields = [...libXml.matchAll(/<field id="(\w+)"/g)].map((x) => x[1]);
  const printy = (code) => /\bprint\b/i.test(code) || /^\s*\?/m.test(code);
  const fieldy = (code) =>
    /\bsetField\(|\baddFields?\(|\.update\(|\bm\.top\[/.test(code);
  const probeSrc = fs
    .readFileSync(path.join(sourceRoot, "platform", "ServerProbe.bs"), "utf-8")
    .replace(/^\s*'.*$/gm, "");
  const sessionSrc = fs
    .readFileSync(path.join(sourceRoot, "platform", "TaskSession.bs"), "utf-8")
    .replace(/^\s*'.*$/gm, "");
  record(
    "LibrariesTask keeps the token off every field and never prints: it sets only result (and its functionName), has only the cancel, waitMs (a wait in ms, never a secret) and result fields, uses no setField, addFields, update or m.top[...], and no print (or ?) or token appears in it; the shared ServerProbe.bs and TaskSession.bs never print",
    !printy(libTask) &&
      !printy(probeSrc) &&
      !printy(sessionSrc) &&
      !fieldy(probeSrc) &&
      !fieldy(sessionSrc) &&
      !fieldy(libTask) &&
      !/token/i.test(libTask) &&
      !/session\s*=\s*m\.top/.test(libTask) &&
      setFields.every(
        (f) => f === "m.top.result" || f === "m.top.functionName",
      ) &&
      libFields.length === 3 &&
      libFields.includes("cancel") &&
      libFields.includes("waitMs") &&
      libFields.includes("result"),
    `LibrariesTask sets [${setFields.join(", ")}], fields [${libFields.join(", ")}]`,
  );
  // The picker screen's hygiene (convention checks, like the task's): it draws and presses only. No print, no token, the choice is stored only through LibrarySetupSave, Back
  // is reported to the host (never handled by skipping setup), and the host answers Back with the EXISTING Sign out question (its words appear once, so no new copy).
  const pickerScene = strip("LibraryPickerScene.bs");
  const mainBs = strip("MainScene.bs");
  record(
    "the library picker screen draws and presses only: no print, token or global (it never reads m.global), it stores through LibrarySetupSave alone with the route's own ids, Back goes to the host, and the host asks the existing Sign out question once",
    !printy(pickerScene) &&
      !/token/i.test(pickerScene) &&
      !/\bglobal\b/i.test(pickerScene) &&
      /route\.userId/.test(pickerScene) &&
      /LibrarySetupSave\(/.test(pickerScene) &&
      !/LibraryChoiceWrite|LibrarySetupSaveIn|LibraryChoiceClear/.test(
        pickerScene,
      ) &&
      /kind: "back"/.test(pickerScene) &&
      /showSignedIn\(\)/.test(subOf(mainBs, "onPickerExit")) &&
      !/m\.picker\.setFocus/.test(mainBs) &&
      /callFunc\("focus"\)/.test(subOf(mainBs, "restorePickerFocus")) &&
      /hidePicker\(\)/.test(subOf(mainBs, "onLibraryRoute")) &&
      /routeUsable\(\)/.test(subOf(pickerScene, "onButton")) &&
      /LibraryPickerSubmit\(/.test(pickerScene) &&
      /LibraryPickerPress\(/.test(pickerScene) &&
      (mainBs.match(/You'll need to sign in again on this TV\./g) || [])
        .length === 1 &&
      /buttons = \["Stay signed in", "Sign out"\]/.test(mainBs) &&
      /index = 1[\s\S]*callFunc\("signOut"\)/.test(
        subOf(mainBs, "onSignOutChoice"),
      ) &&
      /restorePickerFocus\(\)/.test(subOf(mainBs, "onSignOutClosed")) &&
      /hidePicker\(\)/.test(subOf(mainBs, "showSignIn")),
    "the picker screen does more than draw and press, or Back no longer goes through the existing Sign out question",
  );
  // The host's wiring of the two ways the picker is opened (convention checks; the decisions are pure and tested in 4u): the mode is snapshotted when the screen is shown, a way out is decided by
  // LibraryExitAction over THAT snapshot, the Libraries screen's route is dropped for another user or while a picker is up, and MainScene assigns the event's mode without a second normalisation.
  record(
    "MainScene snapshots the mode at show and decides every way out with LibraryExitAction; a Libraries screen route is checked against the signed-in user and never replaces a picker that is up",
    /m\.pickerMode = route\.mode/.test(subOf(mainBs, "showPickerFor")) &&
      /m\.picker\.mode = route\.mode/.test(subOf(mainBs, "showPickerFor")) &&
      /LibraryExitAction\(m\.pickerMode, outcome\.kind\)/.test(
        subOf(mainBs, "onPickerExit"),
      ) &&
      !/m\.picker\.mode/.test(subOf(mainBs, "onPickerExit")) &&
      /LibraryRouteIsCurrent\(route, m\.global\.session\)/.test(
        subOf(mainBs, "onLibrariesScreen"),
      ) &&
      /m\.picker\.visible/.test(subOf(mainBs, "onLibrariesScreen")) &&
      /m\.live\.libraryChoiceChanged = true/.test(
        subOf(mainBs, "onPickerExit"),
      ) &&
      (mainBs.match(/m\.live\.libraryChoiceChanged = true/g) || []).length ===
        1 &&
      !/LibraryRoute\.bs|LibraryDefaults\.bs/.test(
        fs.readFileSync(
          path.join(root, "src", "components", "MainScene.xml"),
          "utf-8",
        ),
      ),
    "MainScene no longer snapshots the picker's mode, decides a way out another way, skips the user check on the Libraries screen route, or includes more of the library files than LibraryHost.bs",
  );
  // The Libraries screen's PEEK in the live scene (convention checks: the outcomes are pure and tested in 4u, the gate in 6d): it never writes libraryRoute or the load state, it ends on the current
  // node's answer whatever the gate says, and it is stopped (unobserve first) when a load starts, the session ends or the guide or Channels open.
  const peekSubs = [
    "openLibraries",
    "onPeekResult",
    "publishLibrariesScreen",
    "clearLibrariesScreen",
    "stopPeekTask",
  ];
  const peekCode = peekSubs.map((name) => subOf(scene, name)).join("\n");
  record(
    "the Libraries screen's peek never touches libraryRoute or the load state, decides with LibraryPeekOutcome, always ends on the current answer, and is stopped with every load, sign-out, guide and Channels",
    !/m\.top\.libraryRoute = /.test(peekCode) &&
      !/m\.loadState = /.test(peekCode) &&
      /LibraryPeekOutcome\(/.test(subOf(scene, "onPeekResult")) &&
      /ResultGatePeek\([\s\S]*stopPeekTask\(\)[\s\S]*LibraryPeekResultStep\(/.test(
        subOf(scene, "onPeekResult"),
      ) &&
      /m\.peekTask\.unobserveField\("result"\)[\s\S]*m\.peekTask\.cancel = true/.test(
        subOf(scene, "stopPeekTask"),
      ) &&
      /stopPeekTask\(\)/.test(subOf(scene, "stopLibraryTask")) &&
      /stopPeekTask\(\)/.test(subOf(scene, "openChannels")) &&
      /stopPeekTask\(\)/.test(
        scene.slice(
          scene.search(/^function openGuide\(/m),
          scene.search(/^sub closeGuide\(/m),
        ),
      ) &&
      /clearLibrariesScreen\(\)/.test(subOf(scene, "startLibraryLoad")) &&
      /clearLibrariesScreen\(\)/.test(subOf(scene, "endSession")),
    "the Libraries screen's peek touches the first pick's field or the load state, skips LibraryPeekOutcome, can stay set after a dropped answer, or is not stopped with a load, a sign-out, the guide or Channels",
  );
  // The stay-current refresh (Roku item 4, PR 3). Convention checks (the decisions are pure and tested in 4x and 6d): it shows nothing (no card, no loading screen, no progress observer, no load state of its own), it is gated by
  // ResultGateRefresh, a refused session goes through the foreground's loadFailed, it is stopped with every load and every sign-out, and no token, address or print is in it.
  // The trial node must be given every input the scene gives its own lineup task (LineupTask.xml's interface), except the snapshot's cache (a trial computes fresh), the made-up-library switch (never on in session mode), the stand-in request, answer and held pools (6c-3: asked of a finished build, not an input of one) and the
  // result: so its verdict predicts the real rebuild. The fields the trial sets are read from startTrial and compared with the component's.
  const lineupXml = fs.readFileSync(
    path.join(root, "src", "components", "LineupTask.xml"),
    "utf-8",
  );
  const lineupInputs = [...lineupXml.matchAll(/<field id="(\w+)"/g)]
    .map((x) => x[1])
    .filter(
      (f) =>
        ![
          "result",
          "cache",
          "useSyntheticSnapshot",
          "standInRequest",
          "standInResult",
          "standInPools",
          "standInTable",
          "standInHashes",
          "standInHeldChannels",
          "pickers",
          "previewRequest",
          "previewResult",
        ].includes(f),
    )
    .sort();
  const trialSets = [
    ...subOf(scene, "startTrial").matchAll(/^\s*task\.(\w+) = /gm),
  ]
    .map((x) => x[1])
    .filter((f) => f !== "control")
    .sort();
  const trialFieldsMatch =
    trialSets.length > 0 &&
    JSON.stringify(trialSets) === JSON.stringify(lineupInputs);
  const refreshCode = [
    "armRefresh",
    "stopRefresh",
    "onRefreshTimer",
    "onRefreshResult",
    "startTrial",
    "onTrialResult",
    "stopTrial",
    "gateView",
  ]
    .map((name) => subOf(scene, name))
    .join("\n");
  record(
    "the stay-current refresh shows nothing, is gated by ResultGateRefresh, signs out through loadFailed, and is stopped with every load and sign-out",
    refreshCode.length > 400 &&
      !/showCard|showRestCard|showSyncScreen|SyncScreen|syncFloor|hideSyncScreen|showLoadFailedCard|showChannelCard/.test(
        refreshCode,
      ) &&
      !/observeField\("progress"/.test(refreshCode) &&
      !/^\s*m\.loadState = /m.test(refreshCode) &&
      !/\bprint\b|JfDebugTrace|token|baseUrl|address/i.test(refreshCode) &&
      /observeField\("result", "onRefreshResult"\)/.test(
        subOf(scene, "launchRefresh"),
      ) &&
      /launchRefresh\(\)/.test(subOf(scene, "onRefreshTimer")) &&
      /ResultGateRefresh\(gateView\(current\), result\)/.test(
        subOf(scene, "onRefreshResult"),
      ) &&
      /SyncRefreshTick\(/.test(subOf(scene, "onRefreshTimer")) &&
      /SyncRefreshBusy\(busy, m\.pendingSnapshot <> invalid\)/.test(
        subOf(scene, "onRefreshTimer"),
      ) &&
      /m\.pendingSnapshot = snapshot[\s\S]*?if m\.task\.state <> "run"\s+startLineupTask\(\)\s+end if\s+finishSyncNow\(\{ kind: "done", failure: "" \}\)/.test(
        subOf(scene, "onTrialResult"),
      ) &&
      (
        subOf(scene, "onTrialResult").match(
          /finishSyncNow\(\{ kind: "done"/g,
        ) || []
      ).length === 1 &&
      /SyncRefreshOutcome\(/.test(subOf(scene, "onRefreshResult")) &&
      /loadFailed\(result, false\)/.test(subOf(scene, "onRefreshResult")) &&
      /unobserveField\("result"\)[\s\S]*cancel = true/.test(
        subOf(scene, "dropRefreshNodes"),
      ) &&
      /dropRefreshNodes\(\)/.test(subOf(scene, "stopRefresh")) &&
      !/refreshTimer/.test(subOf(scene, "dropRefreshNodes")) &&
      /dropRefreshNodes\(\)/.test(subOf(scene, "onRefreshTimer")) &&
      !/stopRefresh\(\)|refreshTimer\.control = "stop"/.test(
        subOf(scene, "onRefreshTimer"),
      ) &&
      /ResultGateSameSignIn\(gateView\(true\)\)/.test(
        subOf(scene, "startLineupTask"),
      ) &&
      /stopRefresh\(\)/.test(subOf(scene, "stopLibraryTask")) &&
      /m\.pendingSnapshot/.test(subOf(scene, "startLineupTask")) &&
      /m\.task\.snapshot = \{\}[\s\S]*m\.task\.cache = \{\}/.test(
        subOf(scene, "startLineupTask"),
      ) &&
      /task\.background = true/.test(subOf(scene, "launchRefresh")) &&
      /LineupTask/.test(subOf(scene, "startTrial")) &&
      /ResultGateLineup\(gateView\(current\), result\)/.test(
        subOf(scene, "onTrialResult"),
      ) &&
      /SyncRefreshTrialVerdict\(/.test(subOf(scene, "onTrialResult")) &&
      /armRefresh\(\)/.test(subOf(scene, "onLineup")) &&
      (scene.match(/m\.pendingSnapshot = (?!invalid)/g) || []).length === 1 &&
      !/m\.task\.(snapshot|serverId|userId) = /.test(
        subOf(scene, "onRefreshResult") + subOf(scene, "onTrialResult"),
      ) &&
      /m\.pendingSnapshot <> invalid and m\.task\.state <> "run"/.test(
        subOf(scene, "startLineupTask"),
      ) &&
      /m\.pendingSnapshot <> invalid and m\.task\.state <> "run"/.test(
        subOf(scene, "onLineup"),
      ) &&
      /m\.pendingSnapshot = invalid/.test(subOf(scene, "stopLibraryTask")) &&
      !/m\.pendingSnapshot/.test(subOf(scene, "stopRefresh")) &&
      (scene.match(/task\.background = true/g) || []).length === 1 &&
      (scene.match(/task\.maxItems = SyncRefreshMaxItems\(\)/g) || [])
        .length === 1 &&
      /SyncRefreshIsStuck\(/.test(subOf(scene, "onRefreshTimer")) &&
      !/trialSnapshot/.test(scene) &&
      trialFieldsMatch &&
      !/m\.task\.snapshot = m\.pendingSnapshot/.test(
        subOf(scene, "onRefreshResult"),
      ),
    "the refresh draws something, trusts a result without the refresh gate, signs out another way, is not stopped with a load or a sign-out, hands the lineup task a snapshot while it runs, or has an address, token or print in it",
  );
  // The loading screen (Roku item 4, PR 2): the words, the count and the bar are SyncScreen.bs (pure, tested in 4w); the scene only draws them. Convention checks.
  const liveXml = fs.readFileSync(
    path.join(root, "src", "components", "LiveScene.xml"),
    "utf-8",
  );
  record(
    "the loading screen is drawn from the SyncScreen model: no card text of its own for a load, the bar and count hidden by every other card, the Retry button the one focusable thing and its focus given back",
    /SyncScreenModel\(/.test(subOf(scene, "showSyncScreen")) &&
      /SyncScreenNextFloor\(/.test(subOf(scene, "showSyncScreen")) &&
      /m\.cardLine\.translation/.test(subOf(scene, "showSyncScreen")) &&
      !/Loading your library|Choosing your channels|could not be loaded/.test(
        scene,
      ) &&
      /showSyncScreen\("starting"/.test(subOf(scene, "startLibraryLoad")) &&
      /showSyncScreen\("walking"/.test(subOf(scene, "onSnapshotProgress")) &&
      /showSyncScreen\("choosing"/.test(subOf(scene, "onSnapshotResult")) &&
      /showSyncScreen\("failed"/.test(subOf(scene, "showLoadFailedCard")) &&
      /hideSyncScreen\(\)/.test(subOf(scene, "showCard")) &&
      /hideSyncScreen\(\)/.test(subOf(scene, "showVideo")) &&
      /hasFocus\(\)[\s\S]*m\.top\.setFocus\(true\)/.test(
        subOf(scene, "hideSyncScreen"),
      ) &&
      /beginLibrary\(\)/.test(subOf(scene, "onSyncRetry")) &&
      /observeField\("buttonSelected", "onSyncRetry"\)/.test(scene) &&
      /<Button id="syncRetry"[^>]*visible="false"/.test(liveXml) &&
      !/focusable|setFocus/.test(
        subOf(scene, "onSnapshotProgress") + subOf(scene, "startLibraryLoad"),
      ),
    "the loading screen has card text of its own again, a card leaves the bar or button up, the button keeps the focus after it is hidden, or something on a loading screen takes focus",
  );
  // The Update library chip (Roku item 4, PR 5): the state and the words are SyncNow.bs (pure, tested in 4y); the scene runs the refresh through the SAME launchRefresh and gates, shows nothing of the loading screen, and ends or cancels
  // the update with every answer, load and sign-out. Convention checks.
  // The update line's label must be able to WRAP to two lines without clipping (the device clipped Fire's longest sentence to one line with an ellipsis when the label was only 64 high): wrap on, two lines, a height for two lines of the small font,
  // a width inside the safe area, and its box ending above the chip row (y 372).
  const overlayXml = fs.readFileSync(
    path.join(root, "src", "components", "GuideOverlay.xml"),
    "utf-8",
  );
  const lineLabel = /<Label id="syncLineLabel"[^>]*>/.exec(overlayXml);
  const attrOf = (tag, name) =>
    tag === null
      ? null
      : (new RegExp(`${name}="([^"]*)"`).exec(tag[0]) || [])[1];
  // The label sits inside the sheet; GuideSettingsLayout gives it a row of its own under Update library (6b checks the places).
  // The help well starts under the lowest row (6b: User guide at 660 with the sync line shown, 68 tall) and ends above the hints.
  const boxOf = (id) => {
    const tag = new RegExp(`<[A-Za-z]+ id="${id}"[^>]*>`).exec(overlayXml);
    const at = (attrOf(tag, "translation") || "")
      .replace(/[\[\]\s]/g, "")
      .split(",")
      .map(Number);
    return { top: at[1], height: Number(attrOf(tag, "height") || 0) };
  };
  const help = boxOf("settingsHelp");
  const helpOk =
    help.top >= 660 + 68 && help.top + help.height <= boxOf("hints").top;
  const syncLineLabelOk =
    helpOk &&
    lineLabel !== null &&
    attrOf(lineLabel, "wrap") === "true" &&
    attrOf(lineLabel, "maxLines") === "3" &&
    attrOf(lineLabel, "height") === undefined &&
    Number(attrOf(lineLabel, "width")) <= 424 &&
    /placeMenuEntries\(about <> "", syncShown, item\)/.test(
      strip("GuideOverlay.bs"),
    ) &&
    /m\.syncLineLabel\.translation = \[72, layout\.syncY\]/.test(
      strip("GuideOverlay.bs"),
    );
  const syncNowCode = [
    "startSyncNow",
    "finishSyncNow",
    "cancelSyncNow",
    "onSyncNowTimeout",
    "publishSyncNow",
  ]
    .map((name) => subOf(scene, name))
    .join("\n");
  record(
    "the Update library chip runs the refresh through launchRefresh (no second request path), shows no loading screen, and is ended or cancelled by every answer, load and sign-out",
    syncNowCode.length > 400 &&
      !/CreateObject|SnapshotTask|LineupTask|observeField/.test(syncNowCode) &&
      !/showCard|showRestCard|showSyncScreen|SyncScreen|syncFloor|showLoadFailedCard/.test(
        syncNowCode,
      ) &&
      !/\bprint\b|JfDebugTrace|token|baseUrl|address/i.test(syncNowCode) &&
      /launchRefresh\(\)/.test(subOf(scene, "startSyncNow")) &&
      /SyncNowPress\(/.test(subOf(scene, "startSyncNow")) &&
      /SyncRefreshMayRun\(/.test(subOf(scene, "startSyncNow")) &&
      (scene.match(/CreateObject\("roSGNode", "SnapshotTask"\)/g) || [])
        .length === 3 &&
      /CreateObject\("roSGNode", "SnapshotTask"\)/.test(
        subOf(scene, "launchRefresh"),
      ) &&
      /startSyncNow\(\)/.test(subOf(scene, "onGuideAction")) &&
      /cancelSyncNow\(\)/.test(subOf(scene, "stopLibraryTask")) &&
      /finishSyncNow\(/.test(subOf(scene, "onTrialResult")) &&
      /finishSyncNow\(/.test(subOf(scene, "onRefreshResult")) &&
      /cancelSyncNow\(\)/.test(subOf(scene, "onRefreshResult")) &&
      /SyncNowTimeout\(/.test(subOf(scene, "onSyncNowTimeout")) &&
      /dropRefreshNodes\(\)/.test(subOf(scene, "onSyncNowTimeout")) &&
      /m\.guide\.syncLine = /.test(subOf(scene, "publishSyncNow")) &&
      /SyncNowMayPress\(/.test(subOf(scene, "startSyncNow")) &&
      /SyncNowShouldLaunch\(/.test(subOf(scene, "startSyncNow")) &&
      /m\.pendingSnapshot <> invalid/.test(subOf(scene, "startSyncNow")) &&
      /SyncNowApplyDecision\(/.test(subOf(scene, "onRefreshResult")) &&
      (
        scene.match(/m\.refreshDropSeen = (?!invalid|decision\.dropSeen)/g) ||
        []
      ).length === 0 &&
      !/refreshDropSeen\.(addReplace|setEntry|append|push|delete|clear|\w+\()/.test(
        scene,
      ) &&
      !/refreshDropSeen\[/.test(scene) &&
      /if SyncNowIsRunning\(m\.syncNow\)\s+cancelSyncNow\(\)\s+dropRefreshNodes\(\)\s+rearmRefreshIfReady\(\)\s+end if/.test(
        subOf(scene, "openLibraries"),
      ) &&
      /if SyncNowDropsPending\(m\.syncJoinedPending, m\.pendingSnapshot <> invalid\)\s+m\.pendingSnapshot = invalid\s+m\.refreshItems = SyncRefreshCountAfterDrop\(m\.refreshItemsBefore\)\s+m\.refreshItemsBefore = invalid\s+end if/.test(
        subOf(scene, "onSyncNowTimeout"),
      ) &&
      (
        subOf(scene, "onSyncNowTimeout").match(
          /m\.pendingSnapshot = invalid/g,
        ) || []
      ).length === 1 &&
      /stamp = clockStampNow\(\)\s+m\.syncNow = SyncNowFinish\(m\.syncNow, answer, stamp\.ms, stamp\.seconds\)/.test(
        subOf(scene, "finishSyncNow"),
      ) &&
      /return \{ ms: SyncEpochMs\(seconds, CInt\(dt\.GetMilliseconds\(\)\)\), seconds: seconds \}/.test(
        scene,
      ) &&
      syncLineLabelOk &&
      /JfDebugTrace\("update:doneatsec"/.test(
        subOf(scene, "traceUpdateLine"),
      ) &&
      /JfDebugTrace\("update:finetype"/.test(subOf(scene, "traceUpdateLine")) &&
      /JfDebugTrace\("update:guidetype"/.test(
        subOf(scene, "traceUpdateLine"),
      ) &&
      /SyncNowShownLine\(m\.syncNow, m\.offsetMinutes\)/.test(
        subOf(scene, "publishSyncNow"),
      ) &&
      !/SyncIsMs\(|SyncClockMs\(|clockNowMsFine\(/.test(
        subOf(scene, "publishSyncNow"),
      ) &&
      /JfDebugTrace\("update:doneat"/.test(subOf(scene, "traceUpdateLine")) &&
      /SyncRefreshRearmWanted\(/.test(subOf(scene, "rearmRefreshIfReady")) &&
      /m\.refreshItemsBefore = invalid/.test(subOf(scene, "startLineupTask")) &&
      /if m\.pendingSnapshot = invalid\s+m\.refreshItemsBefore = m\.refreshItems\s+end if\s+m\.refreshItems = snapshot\.items\.count\(\)\s+m\.pendingSnapshot = snapshot/.test(
        subOf(scene, "onTrialResult"),
      ) &&
      /syncLineLabel/.test(strip("GuideOverlay.bs")) &&
      syncLineLabelOk &&
      (scene.match(/m\.refreshDropSeen = decision\.dropSeen/g) || []).length ===
        1 &&
      !/SyncRefreshDropVerdict|SyncNowAnswer\(result, m\.refreshItems\)[\s\S]*startTrial/.test(
        subOf(scene, "onRefreshResult"),
      ) &&
      /finishSyncNow\(/.test(subOf(scene, "startLineupTask")) &&
      /rearmRefreshIfReady\(\)/.test(subOf(scene, "onSyncNowTimeout")) &&
      /refreshTimer\.control = "stop"/.test(
        subOf(scene, "rearmRefreshIfReady"),
      ) &&
      /SyncRefreshOn\(\)/.test(subOf(scene, "startSyncNow")) &&
      /resetSyncNow\(\)/.test(subOf(scene, "startLibraryLoad")) &&
      /stopLibraryTask\(\)[\s\S]*resetSyncNow\(\)/.test(
        scene.slice(scene.search(/^sub endSession\(/m)),
      ) &&
      /m\.syncNow = SyncNowIdle\(\)[\s\S]*publishSyncNow\(\)/.test(
        subOf(scene, "resetSyncNow"),
      ) &&
      /ResultGateSameSignIn\(gateView\(true\)\)/.test(
        subOf(scene, "rearmRefreshIfReady"),
      ) &&
      /GuideUpdateChipOn\(\)/.test(strip("GuideOverlay.bs")),
    "the Update library chip starts its own request, shows a loading screen, has an address, token or print in it, or an answer, a load or a sign-out can leave it running",
  );
  // The open guide's clock moves at the minute boundary (a one-shot guideClockTimer re-armed from the fine clock), and a model arrival never sets the guide's seconds from CInt of a Double (a Float on a device: about 128 s steps).
  record(
    "the open guide's clock: a minute-aligned timer armed on open and stopped on close, no CInt of the model's milliseconds, the overlay redraws on a new nowSeconds",
    /GuideClockTimerOn\(\)[\s\S]*GuideNextTickDelayMs\(m\.model, guideViewportStartMs\(\), clockNowMsFine\(\)\)/.test(
      subOf(scene, "armGuideClock"),
    ) &&
      /^\s*armGuideClock\(\)/m.test(subOf(scene, "onGuideClockTimer")) &&
      /m\.guideOpen/.test(subOf(scene, "onGuideClockTimer")) &&
      /nowSeconds = clockNowSeconds\(\)/.test(
        subOf(scene, "onGuideClockTimer"),
      ) &&
      (scene.match(/^\s*armGuideClock\(\)/gm) || []).length >= 3 &&
      /guideClockTimer\.control = "stop"/.test(subOf(scene, "closeGuide")) &&
      /GuideNextTickDelayMs\(m\.model, guideViewportStartMs\(\), clockNowMsFine\(\)\)/.test(
        subOf(scene, "armGuideClock"),
      ) &&
      /m\.guide\.nowSeconds = clockNowSeconds\(\)\s+m\.guide\.model = m\.model/.test(
        fs.readFileSync(
          path.join(root, "src", "components", "LiveScene.bs"),
          "utf-8",
        ),
      ) &&
      !/CInt\(m\.model\.nowMs/.test(scene) &&
      /nowSeconds" type="integer" onChange="onNowSeconds"/.test(
        fs.readFileSync(
          path.join(root, "src", "components", "GuideOverlay.xml"),
          "utf-8",
        ),
      ) &&
      /id="guideClockTimer" repeat="false"/.test(
        fs.readFileSync(
          path.join(root, "src", "components", "LiveScene.xml"),
          "utf-8",
        ),
      ),
    "the open guide's clock is not minute-aligned, is set from CInt of a Double, is not stopped on close, or the overlay does not redraw on a new nowSeconds",
  );
  // The Update library exit evidence (debug-only trace lines): the scene logs each key with whether it was handled, each guide action, the end of an update, and why main leaves. Fixed words only; behaviour unchanged (handleKey is the old onKeyEvent body).
  const body2 = (code, name) => {
    const at = code.search(new RegExp(`^function ${name}\\(`, "m"));
    return at < 0
      ? ""
      : code
          .slice(at, code.indexOf("\nend function", at))
          .split("\n")
          .slice(1)
          .join("\n");
  };
  const mainSource = fs.readFileSync(
    path.join(root, "src", "source", "main.bs"),
    "utf-8",
  );
  const debugSource = fs
    .readFileSync(
      path.join(root, "src", "source", "jellyfin", "JfDebug.bs"),
      "utf-8",
    )
    .replace(/^\s*'.*$/gm, "");
  record(
    "the exit trace lines: onKeyEvent is handleKey plus one JfDebugKey call and ends in a bare return handled, onGuideAction and finishSyncNow call the JfDebug subs, main traces both ways out, and the JfDebug subs are wholly inside the debug switch",
    /handled = handleKey\(key, press\)\s+if press\s+JfDebugKey\(key, handled, m\.guideOpen, m\.channelsOpen\)\s+end if\s+return handled$/.test(
      body2(scene, "onKeyEvent").trim(),
    ) &&
      (body2(scene, "onKeyEvent").match(/\breturn\b/g) || []).length === 1 &&
      /JfDebugGuideAction\(action\.kind\)/.test(
        subOf(scene, "onGuideAction"),
      ) &&
      /JfDebugUpdateFinish\(answer\.kind, answer\.failure\)/.test(
        subOf(scene, "finishSyncNow"),
      ) &&
      /main:exit:screenclosed/.test(mainSource) &&
      /main:exit:requested/.test(mainSource) &&
      ["JfDebugKey", "JfDebugGuideAction", "JfDebugUpdateFinish"].every(
        (name) => {
          const at = debugSource.search(new RegExp(`^sub ${name}\\(`, "m"));
          const text = debugSource.slice(
            at,
            debugSource.indexOf("\nend sub", at),
          );
          const lines = text
            .split("\n")
            .map((l) => l.trim())
            .filter((l) => l !== "");
          return (
            lines.length > 2 &&
            lines[1] === "#if SB_DEBUG_SIGNIN" &&
            lines[lines.length - 1] === "#end if" &&
            lines.filter((l) => l === "#if SB_DEBUG_SIGNIN").length === 1
          );
        },
      ),
    "an exit trace line is missing, a trace sub does work outside the debug switch, or onKeyEvent does more than wrap handleKey",
  );
  // A dead program's 3 s hold (item 6a): a flip and a deep link cancel it (after the channel changes), the timer's handler returns unless the hold still belongs to the
  // channel on the screen, stopStream stops it, the guide's exit stops it and the block timer, the run of dead programs is counted before the plan and reset when a picture plays.
  const ordered = (text, parts) => {
    let at = -1;
    return parts.every((part) => {
      const found = text.indexOf(part, at + 1);
      if (found < 0) return false;
      at = found;
      return true;
    });
  };
  record(
    "a dead program's hold is cancelled by a flip, a deep link, stopStream and the guide's exit, checked against the channel when it fires, and the run is counted and reset on playing",
    ordered(subOf(scene, "flipTo"), ["m.channel = target", "cancelDead()"]) &&
      ordered(subOf(scene, "onDeepLink"), [
        "m.channel = found",
        "cancelDead()",
      ]) &&
      ordered(subOf(scene, "onDeadTimer"), [
        "PlaybackDeadHoldDue(plan, m.channel.id)",
        "return",
        "m.driftMs = plan.driftMs",
        "airNow(m.air, false)",
      ]) &&
      ordered(subOf(scene, "stopStream"), [
        "PlaybackRealPlay(m.playStartMs, clockNowMs())",
        "m.deadRun = 0",
        "m.playStartMs = invalid",
        'm.deadTimer.control = "stop"',
        "m.deadPlan = invalid",
      ]) &&
      ordered(subOf(scene, "cancelDead"), [
        'm.deadTimer.control = "stop"',
        "m.deadPlan = invalid",
      ]) &&
      ordered(subOf(scene, "onGuideAction"), [
        'action.kind = "exit"',
        "leaveStream()",
        "m.top.exitRequested = true",
      ]) &&
      ordered(subOf(scene, "leaveStream"), [
        "cancelDead()",
        'm.blockTimer.control = "stop"',
        "stopStream()",
      ]) &&
      ordered(subOf(scene, "playItem"), [
        "airChannelId = invalid",
        "if m.channel <> invalid",
        "airChannelId = m.channel.id",
        "m.air = { channelId: airChannelId,",
      ]) &&
      ordered(subOf(scene, "playDead"), [
        "PlaybackDeadOwnsAir(m.air, m.channel.id)",
        "m.deadRun = m.deadRun + 1",
        "PlaybackDeadPlan(m.air.blockEndMs, nowMs, m.driftMs, m.deadRun)",
        'plan.action = "giveUp"',
        "plan.channelId = m.channel.id",
      ]) &&
      ordered(subOf(scene, "onVideoState"), [
        'state = "playing"',
        "m.playStartMs = clockNowMs()",
        "reportPlaying()",
      ]) &&
      ordered(subOf(scene, "onVideoState"), [
        "startSessionCheck()",
        "playDead(clockNowMs() + m.driftMs)",
      ]),
    "the dead program's hold is not cancelled by a flip, a deep link, stopStream or the guide's exit, onDeadTimer does not check the channel, or the run is not counted or reset",
  );
  // The player's states (item 6a device fix): the scene asks PlaybackVideoStep once; its "dead" answer is the error branch, which clears hasStream before playDead, and its "airNow" answer is the only
  // thing that asks the schedule on finished.
  record(
    "onVideoState: the player's state goes through PlaybackVideoStep; error clears hasStream before playDead; only its airNow asks the schedule",
    (() => {
      const body = subOf(scene, "onVideoState");
      const at = (t) => body.indexOf(t);
      return (
        at(
          "act = PlaybackVideoStep(state, m.hasStream, m.playStartMs, sinceStartMs, activeSession() <> invalid, m.air <> invalid)",
        ) > -1 &&
        at('if act = "dead"') > -1 &&
        at("m.hasStream = false") > at('if act = "dead"') &&
        at("m.hasStream = false") < at("playDead(") &&
        /else if act = "airNow"\s+(?:'[^\n]*\n\s+)?if not standInOnPieceEnd\(\)\s+airNow\(m\.air, false\)\s+end if/.test(
          body,
        ) &&
        !/state = "finished"/.test(body) &&
        /else if act = "hold"\s+holdFinished\(\)\s+else if act = "recheck"\s+(?:'[^\n]*\n\s+)*m\.finishTimer\.control = "stop"\s+m\.finishTimer\.duration = PlaybackRecheckMs\(sinceStartMs\) \/ 1000#\s+m\.finishTimer\.control = "start"/.test(
          body,
        ) &&
        /stopStream\(\)\s+(?:'[^\n]*\n\s+)*if standInOnDead\(sittingNowMs\(\)\)\s+return\s+end if\s+showChannelRest\("Next programme soon"\)/.test(
          subOf(scene, "holdFinished"),
        ) &&
        /PlaybackFinishHoldDue\(m\.video\.state, m\.hasStream, m\.playStartMs\)\s+holdFinished\(\)/.test(
          subOf(scene, "onFinishTimer"),
        ) &&
        /m\.finishTimer\.control = "stop"\s+m\.startedSteadyMs = invalid/.test(
          subOf(scene, "stopStream"),
        ) &&
        /sinceStartMs = piNowMs\(\) - m\.startedSteadyMs/.test(body) &&
        !/clockNowMsFine/.test(body) &&
        /PlaybackBlockTimerHeld\(LiveTransportIsBehind\(m\.transport\), m\.playStartMs\)/.test(
          subOf(scene, "onBlockTimer"),
        ) &&
        /m\.playStartMs = invalid\s+m\.startedSteadyMs = piNowMs\(\)/.test(
          subOf(scene, "onStreamChanged"),
        ) &&
        /m\.hasStream = true\s+m\.startedSteadyMs = piNowMs\(\)/.test(
          subOf(scene, "playItem"),
        )
      );
    })(),
    "onVideoState does not go through PlaybackVideoStep, the error branch does not clear hasStream before the dead plan, or finished still asks the schedule on its own",
  );
  // The stall watchdog (Fire's 20 s PLAYING_TIMEOUT): the scene's stallTimer is 20 s, buffering arms it and every other state and stopStream disarm it, and its fire asks PlaybackStallStep and
  // runs the same error path (onVideoState with stallDead), so the retry, the slate and the stand-in are not a second copy.
  record(
    "the stall watchdog: stallTimer is 20 s, buffering arms it, other states, stopStream and a flip disarm it, a seek and a resume restart it, and a dead step runs the error path of onVideoState",
    (() => {
      const xml = fs.readFileSync(
        path.join(root, "src", "components", "LiveScene.xml"),
        "utf-8",
      );
      const body = subOf(scene, "onVideoState");
      return (
        /<Timer id="stallTimer" repeat="false" duration="20" \/>/.test(xml) &&
        /m\.stallTimer\.observeField\("fire", "onStallTimer"\)/.test(scene) &&
        /state = m\.video\.state\s+(?:'[^\n]*\n\s+)*if m\.stallDead\s+state = "error"\s+end if/.test(
          body,
        ) &&
        /if state = "buffering"\s+armStall\(false\)\s+else\s+disarmStall\(\)\s+end if/.test(
          body,
        ) &&
        /disarmStall\(\)/.test(subOf(scene, "stopStream")) &&
        /m\.stallTimer\.duration = PlaybackStallLimitFor\(coldStream, m\.playStartMs <> invalid or moved\) \/ 1000#/.test(
          subOf(scene, "armStall"),
        ) &&
        /PlaybackStallStep\(m\.video\.state, m\.hasStream, /.test(
          subOf(scene, "onStallTimer"),
        ) &&
        /m\.stallDead = true\s+onVideoState\(\)\s+m\.stallDead = false/.test(
          subOf(scene, "onStallTimer"),
        ) &&
        /disarmStall\(\)/.test(subOf(scene, "flipTo")) &&
        /m\.video\.control = "resume"\s+sendReport\(\{ type: "Unpaused" \}\)\s+clearPlace\(\)\s+restartStall\(\)/.test(
          subOf(scene, "applyTransport"),
        ) &&
        /m\.video\.seek = action\.toMs \/ 1000#\s+restartStall\(\)/.test(
          subOf(scene, "applyTransport"),
        ) &&
        /JfDebugTrace\("stall:timeout", invalid, invalid\)/.test(
          subOf(scene, "onStallTimer"),
        ) &&
        /m\.stallStreamAt = m\.startedSteadyMs/.test(
          subOf(scene, "armStall"),
        ) &&
        /claim = PlaybackColdClaim\(m\.coldClaimed, m\.coldStreamAt, m\.startedSteadyMs\)/.test(
          subOf(scene, "claimCold"),
        ) &&
        !/coldClaimed|coldStreamAt|claimCold/.test(
          subOf(scene, "onVideoState"),
        ) &&
        /m\.startedSteadyMs = piNowMs\(\)\s+claimCold\(\)\s+showVideo\(\)/.test(
          scene,
        ) &&
        /m\.startedSteadyMs = piNowMs\(\)\s+claimCold\(\)\s+m\.transport = LiveTransportNew/.test(
          scene,
        ) &&
        /coldStream = PlaybackIsColdStream\(m\.coldStreamAt, m\.startedSteadyMs\)/.test(
          subOf(scene, "armStall"),
        ) &&
        /armStall\(true\)/.test(subOf(scene, "restartStall"))
      );
    })(),
    "the stall watchdog is not wired (the timer, the arming on buffering, the disarming, or the error path)",
  );
  // A program that left the library (item 6b): airNow and the captions' wanted item both ask PlaybackWhatNowIn (the one place a play of a missing item becomes "gone"), before any
  // start gap or fetch, and the gone card starts no stream.
  record(
    "airNow and piWantOnAir turn a play of an item the lineup has not got into gone through PlaybackWhatNowIn, and the gone card starts nothing",
    (() => {
      const body = subOf(scene, "airNow");
      const at = (t) => body.indexOf(t);
      return (
        at("PlaybackWhatNowIn(m.channel, nowMs, playing, m.lineup)") > -1 &&
        at("PlaybackWhatNowIn") < at("PlaybackStartDelayMs") &&
        at("PlaybackStartDelayMs") < at("playItem(session, what, nowMs)") &&
        /else if what\.action = "gone"\s+m\.air = invalid\s+('[^\n]*\s+)?showStan\("offAir", invalid, "BACK WITH THE NEXT PROGRAMME", [^\n]*PlaybackGoneLine\(GuideOffAirText\(\)\)\)/.test(
          body,
        ) &&
        /PlaybackWhatNowIn\(m\.channel, sittingNowMs\(\), invalid, m\.lineup\)/.test(
          subOf(scene, "piWantOnAir"),
        ) &&
        !/PlaybackWhatNow\(/.test(subOf(scene, "piWantOnAir")) &&
        !/PlaybackWhatNow\(/.test(body)
      );
    })(),
    "airNow or piWantOnAir does not go through PlaybackWhatNowIn, or the gone branch starts a stream",
  );
  // The retry at the place (item 6d): the error branch reads what the play was doing BEFORE the stream is dropped, both dead branches try the retry before the dead plan, and the retry goes through
  // PlaybackRetryPlan with the block's key, taking the key before it starts anything; a behind retry restores the transport after playItem, a live one asks airNow as a tune (no start gap).
  record(
    "a failed play is retried once per block before the dead plan: captured before stopStream, planned by PlaybackRetryPlan, keyed per block, behind state restored",
    (() => {
      // Whole-line comments are dropped first: a name in a comment must not satisfy, or break, an order check.
      const bare = (text) =>
        text
          .split("\n")
          .filter((line) => !line.trim().startsWith("'"))
          .join("\n");
      const vs = bare(subOf(scene, "onVideoState"));
      const fnAt = scene.search(/^function tryRetry\(/m);
      const retry =
        fnAt < 0
          ? ""
          : bare(scene.slice(fnAt, scene.indexOf("\nend function", fnAt)));
      // The request, and the only place the Authorization header is set, are playItem's: nowhere else in the scene.
      const playItemBody = subOf(scene, "playItem");
      const elsewhere = bare(scene.replace(playItemBody, ""));
      const capture = bare(subOf(scene, "captureRetry"));
      const at = (t, b) => b.indexOf(t);
      return (
        at("captureRetry()", vs) > at('if act = "dead"', vs) &&
        at("captureRetry()", vs) < at("m.hasStream = false", vs) &&
        (
          vs.match(
            /if not tryRetry\(\)\s+playDead\(clockNowMs\(\) \+ m\.driftMs\)/g,
          ) || []
        ).length === 2 &&
        /PlaybackRetryPlace\(currentPlayerMs\(\), estimateMs, TransportInPointMs\(block\), paused\)/.test(
          capture,
        ) &&
        at("PlaybackDeadOwnsAir(m.air, m.channel.id)", retry) > -1 &&
        at("PlaybackRetryKey(m.channel.id, m.air.blockStartMs)", retry) <
          at("PlaybackRetryPlan(m.retryKey = key", retry) &&
        at("PlaybackRetryPlan(m.retryKey = key", retry) <
          at("m.retryKey = key", retry) &&
        at("m.retryKey = key", retry) <
          retry.lastIndexOf("airNow(invalid, true)") &&
        /plan\.action = "end"\s+airNow\(invalid, true\)/.test(retry) &&
        /playItem\(session, what, clockNowMs\(\) \+ m\.driftMs\)\s+if m\.hasStream[\s\S]*m\.transport = t/.test(
          retry,
        ) &&
        !/token|baseUrl|PlaybackContent/.test(retry) &&
        // A paused failure is held, not played: the block timer waits, and Play asks the same retry.
        /plan\.action = "hold"\s+holdBroken\(ctx\)\s+return true/.test(retry) &&
        !/playItem|airNow|playDead/.test(bare(subOf(scene, "holdBroken"))) &&
        /if LiveTransportIsBroken\(m\.transport\) or PlaybackBlockTimerHeld/.test(
          subOf(scene, "onBlockTimer"),
        ) &&
        /estimateMs = m\.transport\.settle\.target\.toMs[\s\S]*m\.placeKept = false/.test(
          capture,
        ) &&
        /m\.placeKept = true\s+requestPlaceSave\(\)/.test(
          bare(subOf(scene, "holdBroken")),
        ) &&
        ["flipTo", "onDeepLink"].every((name) =>
          bare(subOf(scene, name)).includes("dropBroken()"),
        ) &&
        /armBlockTimer\(nowMs, changeMs\)[\s\S]*if tryRetry\(\)\s+return[\s\S]*PlaybackHeldEnded\(TransportLiveMs\([^\n]*\), TransportCutMs\(t\.block\)\)\s+airNow\(invalid, true\)\s+else\s+playDead\(nowMs\)/.test(
          bare(subOf(scene, "playHeld")),
        ) &&
        // The seek spinner's wiring: the seek is stamped, a retry drops the stamp, and each tick writes the state to the strip.
        /m\.transport\.seekAtMs = sittingNowMsFine\(\)\s+m\.video\.seek = /.test(
          scene,
        ) &&
        /m\.transport\.seekAtMs = 0#\s+m\.retryCtx = \{/.test(bare(capture)) &&
        /m\.transportStrip\.seeking = LiveTransportSeeking\(m\.transport, m\.video\.state, nowMs\)\s+m\.transportStrip\.line = line/.test(
          scene,
        ) &&
        // The strip is shown again, which is also what starts the catch-up timer.
        /t\.shownAtMs = sittingNowMsFine\(\)[\s\S]*showTransport\(\)/.test(
          retry,
        ) &&
        playItemBody.includes("PlaybackContent(") &&
        playItemBody.includes("HttpHeaders") &&
        !/PlaybackContent\(|HttpHeaders/.test(elsewhere)
      );
    })(),
    "a failed play is not captured before stopStream, not tried again through PlaybackRetryPlan and the block's key before the dead plan, or the retry builds a request of its own",
  );
  // The kept paused place (item 6, 6e-3): written only through requestPlaceSave (the rate) from a pause and a settled step while paused, with the stream's channel and the settled media position; cleared on play, go-live, catch-up
  // and by stopStream (every route off a paused place) except the restore's own start; loaded once, at the first tune of a launch with no deep link, with the lineup (an item that left the library is not tuned again); restored by
  // the first airNow before any start; the player is held at its first frame unless Play came first. The store is called from these functions and nowhere else in the scene.
  record(
    "the kept paused place: saved through the rate limit from a pause and a settled step, cleared on play, go-live, catch-up and by stopStream except the restore, loaded once at launch and restored before any start, held at its first frame",
    (() => {
      const bare = (text) =>
        text
          .split("\n")
          .filter((line) => !line.trim().startsWith("'"))
          .join("\n");
      const fnBody = (name) => {
        const at = scene.search(new RegExp(`^(sub|function) ${name}\\(`, "m"));
        if (at < 0) return "";
        const rest = scene.slice(at);
        return bare(rest.slice(0, rest.search(/^end (sub|function)/m)));
      };
      const apply = fnBody("applyTransport");
      const request = fnBody("requestPlaceSave");
      const save = fnBody("savePlaceNow");
      const clear = fnBody("clearPlace");
      const launch = fnBody("launchPlace");
      const restore = fnBody("restoreAt");
      const air = fnBody("airNow");
      const stop = fnBody("stopStream");
      const lineup = fnBody("onLineup");
      const code = bare(scene);
      const count = (re) => (code.match(re) || []).length;
      const at = (t, b) => b.indexOf(t);
      return (
        /sendReport\(\{ type: "Paused", positionMs: currentPlayerMs\(\) \}\)\s+requestPlaceSave\(\)/.test(
          apply,
        ) &&
        /else if action\.kind = "resume"\s+m\.pauseOnPlay = false\s+m\.video\.control = "resume"\s+sendReport\(\{ type: "Unpaused" \}\)\s+clearPlace\(\)/.test(
          apply,
        ) &&
        /sendReport\(\{ type: "Seeked", toMs: action\.toMs \}\)\s+requestPlaceSave\(\)/.test(
          apply,
        ) &&
        /action\.kind = "goLive" or action\.kind = "catchUp"\s+m\.pauseOnPlay = false\s+clearPlace\(\)\s+m\.transport = invalid\s+airNow\(invalid, true\)/.test(
          apply,
        ) &&
        at("PausedPlaceSaveDelayMs(m.placeLastSaveMs, piNowMs())", request) >
          -1 &&
        at("PausedPlaceSaveDelayMs(m.placeLastSaveMs, piNowMs())", request) <
          at("savePlaceNow()", request) &&
        at("savePlaceNow()", request) <
          at('m.placeTimer.control = "start"', request) &&
        /if m\.transport = invalid or not m\.transport\.paused or m\.channel = invalid or placeAccount\(\) = invalid/.test(
          request,
        ) &&
        /if m\.transport = invalid or not m\.transport\.paused or m\.air = invalid or account = invalid\s+return/.test(
          save,
        ) &&
        /channelId: m\.air\.channelId, block: m\.transport\.block, mediaMs: PausedPlaceMedia\(m\.transport\.mediaMs, m\.transport\.block\), savedAtMs: clockNowMs\(\)/.test(
          save,
        ) &&
        /m\.placeLastSaveMs = piNowMs\(\)\s+if text <> invalid\s+m\.placeKept = true\s+PausedPlaceStoreSave\(/.test(
          save,
        ) &&
        /PausedPlaceStoreSave\(account\.lookup\("serverId"\), account\.lookup\("userId"\), text, clockNowMs\(\)\)/.test(
          save,
        ) &&
        count(/PausedPlaceStoreSave\(/g) === 1 &&
        count(/PausedPlaceStoreLoad\(/g) === 1 &&
        count(/PausedPlaceStoreClear\(/g) === 1 &&
        /sub clearPlace\(\)\s+m\.placeTimer\.control = "stop"\s+m\.placeKept = not PausedPlaceStoreClear\(\)\s*$/.test(
          clear,
        ) &&
        !/placeClearPending/.test(code) &&
        /PausedPlaceStoreLoad\(account\.lookup\("serverId"\), account\.lookup\("userId"\), nowMs\)/.test(
          launch,
        ) &&
        /PausedPlaceLaunch\(text, PausedPlaceStoreEmpty\(\), m\.order, nowMs, m\.lineup\)/.test(
          launch,
        ) &&
        /plan\.action = "restore"[\s\S]*m\.restorePlace = plan\.place[\s\S]*plan\.action = "clear"\s+clearPlace\(\)/.test(
          launch,
        ) &&
        /if m\.restorePlace = invalid\s+clearPlace\(\)/.test(
          fnBody("emitTuned"),
        ) &&
        /if PausedPlaceStopClears\(m\.placeKept, m\.leaving\)\s+clearPlace\(\)/.test(
          stop,
        ) &&
        /playItem\(session, what, nowMs\)\s+if not m\.hasStream or m\.air = invalid or m\.air\.itemId <> block\.itemId or m\.air\.blockStartMs <> block\.startMs\s+clearPlace\(\)\s+return\s+end if\s+m\.placeKept = true/.test(
          restore,
        ) &&
        at("clearPlace()", fnBody("endSession")) >
          at("stopReporting()", fnBody("endSession")) &&
        /m\.restorePlace = invalid/.test(fnBody("endSession")) &&
        /m\.restorePlace = invalid/.test(fnBody("dropLineup")) &&
        /m\.restorePlace = invalid\s+m\.channel = found/.test(
          fnBody("onDeepLink"),
        ) &&
        at("hadLink = m.pendingLink <> invalid or m.linkSeen", lineup) > -1 &&
        at("hadLink = m.pendingLink <> invalid or m.linkSeen", lineup) <
          at("m.pendingLink = invalid", lineup) &&
        /if previous = invalid\s+if not m\.launchPlaceDone and not hadLink\s+launchPlace\(\)\s+end if\s+m\.launchPlaceDone = true\s+end if\s+if previous = invalid or lost or m\.retune\s+m\.retune = false\s+showChannelCard\(\)\s+emitTuned\(\)/.test(
          lineup,
        ) &&
        at("startReporting()", air) < at("m.restorePlace <> invalid", air) &&
        at("m.restorePlace <> invalid", air) < at("PlaybackWhatNowIn(", air) &&
        /if place\.channelId = m\.channel\.id\s+m\.tuneCard = true\s+restoreAt\(session, place\)\s+(?:'[^\n]*\s+)*m\.tuneCard = false\s+return/.test(
          air,
        ) &&
        /m\.placeKept = true\s+t = LiveTransportNew\([^\n]*\)\s+t\.mode = "behind"\s+t\.paused = true[\s\S]*m\.pauseOnPlay = true/.test(
          restore,
        ) &&
        /if m\.pauseOnPlay or LiveTransportRepause\(m\.transport, state, m\.hasStream\)\s+m\.pauseOnPlay = false\s+m\.video\.control = "pause"/.test(
          fnBody("onVideoState"),
        ) &&
        /m\.pauseOnPlay = false/.test(stop) &&
        /action\.kind = "exit"\s+leaveStream\(\)\s+m\.top\.exitRequested = true/.test(
          fnBody("onGuideAction"),
        ) &&
        /cancelDead\(\)\s+m\.blockTimer\.control = "stop"\s+m\.leaving = true\s+m\.placeTimer\.control = "stop"\s+savePlaceNow\(\)\s+stopStream\(\)/.test(
          fnBody("leaveStream"),
        ) &&
        /m\.launchPlaceDone = false\s+m\.linkSeen = false/.test(
          fnBody("endSession"),
        ) &&
        /sub onDeepLink\(\)\s+link = m\.top\.deepLink\s+if type\(link\) = "roAssociativeArray"\s+m\.linkSeen = true\s+end if/.test(
          fnBody("onDeepLink"),
        ) &&
        !/m\.restoring/.test(code) &&
        // The places that set the kept flag and the leaving flag are exactly these: a revert of stopStream to an unconditional clear, or another writer of either flag, fails here (the cold-launch test in
        // registrybudget.test.brs is a MODEL of the order over the real policy, store and launch plan; these counts are what tie the scene to it).
        count(/m\.placeKept = true/g) === 3 &&
        count(/m\.placeKept = not PausedPlaceStoreClear\(\)/g) === 1 &&
        count(/m\.placeKept = false/g) === 2 &&
        count(/m\.leaving = true/g) === 1 &&
        // Set back at init and on resume from suspension (Instant Resume).
        count(/m\.leaving = false/g) === 2 &&
        count(/PausedPlaceStopClears\(/g) === 1 &&
        count(/clearPlace\(\)/g) >= 6 &&
        !/token|baseUrl|PlaybackContent|HttpHeaders/.test(
          save + request + clear + launch + restore,
        )
      );
    })(),
    "the kept paused place is saved outside the rate limit, from a place other than a pause or a settled step, or with a channel or position other than the stream's settled one; not cleared on play, go-live, catch-up or by stopStream (except the restore); loaded or cleared from another place, loaded at more than the first launch or with a deep link, not given the lineup, not restored before a start or for another channel, not forgotten at sign-out, a dropped lineup or a deep link, or not held at its first frame (or held after Play)",
  );
  // The last channel (item 6f-1): Left while live goes to LastChannelTarget through flipTo (the card and banner now, the tune at the settle), flip is flipTo over GuideFlipStep, the settled channel is
  // recorded in emitTuned, the memory is reset with the lineup, and Left is only taken after the guide and Channels guard, the rest-card keys and the transport keys (it never steals Left from them).
  record(
    "a Back the live screen took acts once: handleKey consumes its repeats and release first, holds it after the guard, and the Back that opens the guide does not hold",
    (() => {
      const keyAt = scene.search(/^function handleKey\(/m);
      const k =
        keyAt < 0
          ? ""
          : scene.slice(keyAt, scene.indexOf("\nend function", keyAt));
      return (
        /backStep = LiveBackStep\(m\.backHeld, key, press\)\s+if backStep <> "act"\s+m\.backHeld = backStep = "swallow"\s+return true\s+end if\s+if not press/.test(
          k,
        ) &&
        /if m\.guideOpen or m\.channelsOpen\s+[^]*?return false\s+end if\s+m\.backHeld = key = "back"/.test(
          k,
        ) &&
        /else if key = "back"\s+m\.backHeld = false\s+if GuideSceneBack\(false\) = "openGuide"/.test(
          k,
        )
      );
    })(),
    "handleKey does not consume a held Back's repeats and release, or a Back that opens the guide leaves the hold set (its release never comes back here)",
  );
  record(
    "Left while live is the last channel: after the overlay guard and the transport keys, through flipTo; the settled channel is recorded; a dropped lineup forgets it",
    (() => {
      const keyAt = scene.search(/^function handleKey\(/m);
      const keyBody =
        keyAt < 0
          ? ""
          : scene.slice(keyAt, scene.indexOf("\nend function", keyAt));
      const at = (t, b) => b.indexOf(t);
      return (
        keyBody !== "" &&
        at("if m.guideOpen or m.channelsOpen", keyBody) > -1 &&
        at("if m.guideOpen or m.channelsOpen", keyBody) <
          at(
            "LastChannelKeyIs(key, LiveTransportIsBehind(m.transport))",
            keyBody,
          ) &&
        at("if transportKey(key)", keyBody) <
          at(
            "LastChannelKeyIs(key, LiveTransportIsBehind(m.transport))",
            keyBody,
          ) &&
        at(
          "LastChannelKeyIs(key, LiveTransportIsBehind(m.transport))",
          keyBody,
        ) < at('if key = "up"', keyBody) &&
        /target = LastChannelTarget\(m\.lastChannel, m\.order\)\s+if target <> invalid\s+(?:'[^\n]*\n\s+)?flipTo\(target\)\s+m\.settleTimer\.control = "stop"\s+onSettled\(\)\s+return true\s+end if\s+return false/.test(
          keyBody,
        ) &&
        at("LoadStateRestKey(m.mode, m.loadState, key)", keyBody) > -1 &&
        at("LoadStateRestKey(m.mode, m.loadState, key)", keyBody) <
          at(
            "LastChannelKeyIs(key, LiveTransportIsBehind(m.transport))",
            keyBody,
          ) &&
        /if m\.channel = invalid or target = invalid\s+return/.test(
          subOf(scene, "flipTo"),
        ) &&
        /flipTo\(GuideFlipStep\(m\.order, m\.channel\.number, direction\)\)/.test(
          subOf(scene, "flip"),
        ) &&
        /m\.lastChannel = LastChannelTuned\(m\.lastChannel, m\.channel\.id\)/.test(
          subOf(scene, "emitTuned"),
        ) &&
        /m\.lastChannel = LastChannelNew\(\)/.test(
          subOf(scene, "dropLineup"),
        ) &&
        /m\.lastChannel = LastChannelNew\(\)/.test(subOf(scene, "init"))
      );
    })(),
    "Left while live is taken before the overlay guard or the transport keys, does not go through flipTo, or the last channel is not recorded at the settle or forgotten with the lineup",
  );
  // PausedPlaceWholeText (item 6, 6e-3 review): a Double through CInt is a 24 bit Float on a device, and the headless interpreter has an exact CInt, so no test here can show the failure. Only the SHAPE can be pinned: the pieces
  // are below 10000 (a divisor of 10000#, four digits of padding) and nothing hands CInt a big value. The stored text read back on the stick is the device job.
  record(
    "PausedPlaceWholeText builds the text from pieces below 10000 and never hands CInt a large Double",
    (() => {
      const text = fs.readFileSync(
        path.join(root, "src", "source", "playback", "PausedPlace.bs"),
        "utf-8",
      );
      const at = text.search(/^function PausedPlaceWholeText\(/m);
      if (at < 0) return false;
      const body = text.slice(at, text.indexOf("\nend function", at));
      const code = text
        .split("\n")
        .filter((line) => !line.trim().startsWith("'"))
        .join("\n");
      return (
        /high = PausedPlaceFloorDiv\(rest, 10000#\)/.test(body) &&
        /piece = CInt\(rest - high \* 10000#\)\.toStr\(\)/.test(body) &&
        /while len\(piece\) < 4/.test(body) &&
        /if value < 0#\s+return "0"/.test(body) &&
        (code.match(/CInt\(/g) || []).length === 2 &&
        !/CInt\(value/.test(code) &&
        !/100000000#/.test(code)
      );
    })(),
    "PausedPlaceWholeText no longer builds the text from pieces below 10000, or a CInt of a large Double is back in PausedPlace.bs",
  );
  // The guide's Exit ends the channel (device finding on the stick: Select on Exit stopped the stream and left the channel on the guide). The cause could not be shown from the source alone, so the path is made robust at both ends
  // and traced: LiveScene's exitRequested notifies on EVERY set (alwaysNotify, so an already-true field cannot hide a second press), main.bs observes the live scene's own field AS WELL AS the scene's alias of it and leaves its loop
  // on ExitRequestIs (the debug trace names the node that delivered it), and the scene's exit branch sets the field last, after the stream is stopped.
  record(
    "the guide's Exit sets exitRequested (alwaysNotify) and main.bs observes it on the live scene and on the scene's alias",
    (() => {
      const mainSource = fs.readFileSync(
        path.join(root, "src", "source", "main.bs"),
        "utf-8",
      );
      const sceneXml2 = fs.readFileSync(
        path.join(root, "src", "components", "LiveScene.xml"),
        "utf-8",
      );
      const mainScene = fs.readFileSync(
        path.join(root, "src", "components", "MainScene.xml"),
        "utf-8",
      );
      const exitBranch = scene.slice(
        scene.indexOf('action.kind = "exit"'),
        scene.indexOf("\n    end if", scene.indexOf('action.kind = "exit"')),
      );
      return (
        /<field id="exitRequested" type="boolean" value="false" alwaysNotify="true" \/>/.test(
          sceneXml2,
        ) &&
        /<field id="exitRequested" type="boolean" alias="live\.exitRequested" \/>/.test(
          mainScene,
        ) &&
        /scene\.observeField\("exitRequested", port\)/.test(mainSource) &&
        /live = scene\.findNode\("live"\)\s+if live <> invalid\s+live\.observeField\("exitRequested", port\)\s+end if/.test(
          mainSource,
        ) &&
        /if ExitRequestIs\(msg\.getField\(\), msg\.getData\(\)\)\s+JfDebugTrace\("main:exit:requested", \{ reason: JfDebugWord\(msg\.getNode\(\)\) \}, 0\)\s+exit while/.test(
          mainSource,
        ) &&
        !/msg\.getData\(\) = true/.test(mainSource) &&
        /leaveStream\(\)\s+m\.top\.exitRequested = true\s+JfDebugTrace\("scene:exit:set", invalid, 0\)\s*$/.test(
          exitBranch,
        ) &&
        (scene.match(/m\.top\.exitRequested = true/g) || []).length === 1
      );
    })(),
    "the guide's Exit no longer sets exitRequested last in its branch, the field lost alwaysNotify, main.bs stopped observing the live scene's own field or the scene's alias, or main.bs decides the exit event without ExitRequestIs",
  );
  // Device finding (stick, main b056829): a step while paused seeks, and the seek made the player play on while the transport still said paused. The rule that reconciles them is LiveTransportRepause (tested directly); here only
  // that the player's "playing" asks it, in the same branch that pauses a restored place again.
  record(
    "the player's playing state asks LiveTransportRepause and pauses again (source-pinned)",
    (() => {
      const at = scene.indexOf('else if state = "playing"');
      const body = scene.slice(
        at,
        scene.indexOf('else if state = "buffering"', at),
      );
      return /if m\.pauseOnPlay or LiveTransportRepause\(m\.transport, state, m\.hasStream\)\s+(?:'.*\n\s*)*m\.pauseOnPlay = false\s+m\.video\.control = "pause"\s+sendReport\(\{ type: "Paused", positionMs: currentPlayerMs\(\) \}\)/.test(
        body,
      );
    })(),
    "(source-pinned) the player's playing state no longer pauses again while the transport is paused (a step's seek makes the picture run on under a Paused label); the stick is the only real behavioural check of it",
  );
  // Item details for the info panel (a new authenticated request path): the request carries the token in the header only (authHeader), asks for nothing but the overview and genres, and the parser and its text cleaners
  // log nothing (no print and no JfDebug call), so no id or text from the server can reach a log.
  record(
    "the item details request is token-bearing with only the overview and genres, and its parser and cleaners log nothing",
    (() => {
      const strip = (text) =>
        text
          .split("\n")
          .filter((line) => !line.trim().startsWith("'"))
          .join("\n");
      const wire = strip(
        fs.readFileSync(
          path.join(root, "src", "source", "jellyfin", "JfItemsWire.bs"),
          "utf-8",
        ),
      );
      const requests = strip(
        fs.readFileSync(
          path.join(root, "src", "source", "jellyfin", "JfRequests.bs"),
          "utf-8",
        ),
      );
      const part = wire.slice(wire.indexOf("function JfMaxOverviewChars"));
      const req = requests.slice(
        requests.indexOf("function JfReqItemDetails"),
        requests.indexOf(
          "end function",
          requests.indexOf("function JfReqItemDetails"),
        ),
      );
      return (
        part.length > 1000 &&
        !/\bprint\b|JfDebug|\.log\b/i.test(part) &&
        /\[\["userId", user\], \["fields", "Overview,Genres,MediaStreams"\]\], invalid, "authHeader", invalid/.test(
          req,
        )
      );
    })(),
    "the item details request is not token-bearing in the header only, asks for more than the overview and genres, or the details parser or its cleaners print or trace",
  );
  // Device finding (Streaming Stick, firmware 15.3.4, main 44390fb): a scene.findNode before screen.show() in Main() blocks forever (the exit log says "roSGNode.FindNode: Rendezvous aborted for Scene") and the channel hangs on the
  // splash. So in Main() no findNode of the scene may come before screen.show(), and the only scene call before it is the observer of the scene's own exitRequested alias (which e2367f2 ran fine on the stick).
  record(
    "main.bs calls screen.show() before any findNode, and the only scene call before it is the exitRequested observer",
    (() => {
      const code = fs
        .readFileSync(path.join(root, "src", "source", "main.bs"), "utf-8")
        .split("\n")
        .filter((line) => !line.trim().startsWith("'"))
        .join("\n");
      const show = code.indexOf("screen.show()");
      const firstFind = code.indexOf("findNode(");
      if (
        show < 0 ||
        firstFind < 0 ||
        code.indexOf("screen.show()", show + 1) >= 0
      )
        return false;
      const before = code.slice(0, show);
      const sceneCalls = before.match(/\bscene\.\w+/g) || [];
      return (
        show < firstFind &&
        sceneCalls.length === 1 &&
        /scene\.observeField\("exitRequested", port\)/.test(before) &&
        /screen\.show\(\)\s+(.*\n)*\s*live = scene\.findNode\("live"\)\s+if live <> invalid\s+live\.observeField\("exitRequested", port\)\s+end if/.test(
          code,
        )
      );
    })(),
    "main.bs looks a node up on the scene before screen.show() (it hangs the channel on the splash on a Streaming Stick), has another scene call before show(), or lost the live scene's exit observer after it",
  );
  // Channel marks, slice B2 (the drawing, SOURCE-PINNED: the nodes cannot run headless; these pins catch a deletion or a rewiring, not wrong pixels, which the stick checks): the logo comes only through the strict index (MarkUriOf), and ONLY ChannelMark.bs
  // assigns a uri; the guide draws its row marks from one pool of nodes that is only SET; the banner reads hasLogo; the panel's mark exists only for a panel about a channel; Main() warms the index; and the 112 px shift is the number the layouts use.
  record(
    "the marks are drawn on the guide tile and box, the banner, the Channels list and its panels, only through the strict index, from nodes that are made once (source-pinned)",
    (() => {
      const read = (...p) =>
        fs.readFileSync(path.join(root, "src", ...p), "utf-8");
      const code = (t) =>
        t
          .split("\n")
          .filter((line) => !line.trim().startsWith("'"))
          .join("\n");
      const comps = fs
        .readdirSync(path.join(root, "src", "components"))
        .filter((f) => /\.(bs|xml)$/.test(f));
      const noUriElsewhere = comps
        .filter(
          (f) =>
            f !== "ChannelMark.bs" &&
            // The server's own programme logo.
            f !== "PanelLogo.bs" &&
            f !== "StanArt.bs" &&
            f !== "StanArtHost.bs" &&
            f !== "StanArtOpening.bs" &&
            f !== "StanArtHost.xml" &&
            f !== "SnowArt.xml" &&
            f !== "UserGuideQr.bs" &&
            f !== "TransportStrip.xml" &&
            // The set's shared components: their own bundled images (6x holds those).
            f !== "SetSlate.bs" &&
            f !== "SetKeyHint.xml",
        )
        .every((f) => {
          let text = code(read("components", f)).replace(
            /<!--[\s\S]*?-->/g,
            "",
          );
          // The guide overlay may name its static Settings row icons and the station bug, and no other uri.
          if (f === "GuideOverlay.xml")
            text = text.replace(
              /\buri="pkg:\/images\/guide\/(dot|dot-ring|key-cap|bug-ink|bug-paper)\.png"/g,
              "",
            );
          return !/\.uri\s*=|\buri\s*:|<(Poster|MaskGroup)\b[^>]*\buri=/i.test(
            text.replace(/<script[^>]*>/g, ""),
          );
        });
      const noPath = (t) => !/pkg:\/images|channelmarks/i.test(t);
      const allSrc = [];
      const walk = (dir, rel) => {
        for (const e of fs.readdirSync(path.join(root, "src", dir), {
          withFileTypes: true,
        })) {
          const next = path.join(dir, e.name);
          if (e.isDirectory()) walk(next, `${rel}${e.name}/`);
          else if (/\.(bs|brs)$/.test(e.name))
            allSrc.push({ name: `${rel}${e.name}`, text: code(read(next)) });
        }
      };
      walk("components", "components/");
      walk("source", "source/");
      const mark = code(read("components", "ChannelMark.bs"));
      const assets = code(read("source", "platform", "MarkAssets.bs"));
      const marks = code(read("source", "ui", "ChannelMarks.bs"));
      const guide = code(read("components", "GuideOverlay.bs"));
      const banner = code(read("components", "ChannelBanner.bs"));
      const channels = code(read("components", "ChannelsOverlay.bs"));
      const task = code(read("components", "ChannelsTask.bs"));
      const main = code(read("source", "main.bs"));
      const markXml = read("components", "ChannelMark.xml");
      const bannerXml = read("components", "ChannelBanner.xml");
      const guideModel = read("source", "ui", "GuideModel.bs");
      const shift = Number(
        /function GuideBannerMarkShift\(\) as integer\s+return (\d+)/.exec(
          guideModel,
        )?.[1],
      );
      return (
        noUriElsewhere &&
        /else\s+m\.logo\.uri = ""/.test(mark) &&
        /uri = MarkUriOf\(m\.index, m\.top\.markKey\)/.test(mark) &&
        // Light: the mono render, tinted, on every mark the guide and Channels own (the banner stays Dark).
        /m\.logo\.uri = MarkShownUri\(uri, m\.top\.tint\)/.test(mark) &&
        // What onTint needs on a reused node: the render it came from, and the way back to no tint.
        /m\.uri = uri/.test(mark) &&
        /m\.logo\.blendColor = m\.noTint/.test(mark) &&
        /if m\.uri <> invalid then m\.logo\.uri = MarkShownUri\(m\.uri, m\.top\.tint\)/.test(
          mark,
        ) &&
        (guide.match(/\.tint = BrandMarkTint\(m\.theme\)/g) || []).length ===
          2 &&
        (channels.match(/\.tint = BrandMarkTint\(m\.theme\)/g) || []).length ===
          2 &&
        noPath(mark) &&
        noPath(guide) &&
        noPath(banner) &&
        noPath(channels) &&
        noPath(assets) &&
        (assets.match(/GetDirectoryListing\(/g) || []).length === 1 &&
        allSrc.filter((f) => /GetDirectoryListing\(/.test(f.text)).length ===
          1 &&
        !allSrc.some((f) => /\bListDir\b/.test(f.text)) &&
        /try\s+source = files[\s\S]*catch error\s+names = \[\]\s+end try/.test(
          assets,
        ) &&
        /source\.GetDirectoryListing\(MarkAssetsFolder\(\)\)/.test(assets) &&
        /return "pkg:\/images\/channelmarks\/"/.test(marks) &&
        allSrc
          .filter((f) => /addFields\(/.test(f.text))
          .map((f) => f.name)
          .sort()
          .join() === "source/main.bs,source/platform/MarkAssets.bs" &&
        (marks.match(/MarkAssetsFolder\(\) \+ index\[key\]/g) || []).length ===
          1 &&
        /if index\.count\(\) > 0\s+globalNode\.addFields/.test(assets) &&
        !/addFields/.test(mark + guide + banner + channels + task) &&
        /MarkAssetWarm\(screen\.getGlobalNode\(\)\)/.test(main) &&
        !/print |JfDebug/.test(mark + assets) &&
        /<Poster id="logo"[^>]*visible="false"/.test(markXml) &&
        /<field id="hasLogo" type="boolean" value="false" \/>/.test(markXml) &&
        /placeRowMark\(slot, top \+ 14, row, numberColor\)/.test(guide) &&
        /while m\.markPool\.count\(\) <= slot\s+node = MarkNodeNew\(216, 0\)/.test(
          guide,
        ) &&
        !/CreateObject\("roSGNode", "ChannelMark"\)/.test(
          guide + channels + banner,
        ) &&
        !/row\.name/.test(
          guide.slice(
            guide.indexOf("sub renderRow"),
            guide.indexOf("sub renderCell"),
          ),
        ) &&
        /m\.channelMark\.markKey = markText\(boxRow\.lookup\("markKey"\)\)/.test(
          guide,
        ) &&
        /lines = GuideDetailLines\(shift\)/.test(guide) &&
        /m\.channelLine\.width = lines\.channelLine\.width/.test(guide) &&
        /m\.detailTitle\.width = lines\.title\.width/.test(guide) &&
        /m\.detailSubtitle\.width = lines\.subtitle\.width/.test(guide) &&
        /m\.mark\.markKey = bannerText\(info, "markKey"\)\s+m\.mark\.initials = bannerText\(info, "initials"\)/.test(
          banner,
        ) &&
        /m\.mark\.observeField\("hasLogo", "onHasLogo"\)/.test(banner) &&
        /sub onHasLogo\(\)\s+m\.name\.visible = not m\.mark\.hasLogo/.test(
          banner,
        ) &&
        (banner.match(/m\.name\.visible =/g) || []).length === 1 &&
        /m\.retried = true\s+m\.index = MarkAssetBuildIndex\(\)/.test(mark) &&
        /MarkShouldRetry\(m\.index, m\.top\.markKey, m\.retried\)/.test(mark) &&
        !/MarkAssets/.test(bannerXml) &&
        /slot\.mark\.markKey = entry\.markKey/.test(channels) &&
        /mark: MarkNodeNew\(216, 4\)/.test(channels) &&
        /m\.panelMark = MarkNodeNew\(0, 0\)/.test(channels) &&
        /markKey = invalid\s+if type\(panel\.id\)/.test(task) &&
        /markKey: MarkKeyText\(row\.markKey\), initials: MarkInitialsOf\(row\.name\)/.test(
          task,
        ) &&
        (task.match(/markKey: markKey, initials: initials/g) || []).length ===
          2 &&
        // the one shift every layout uses: the guide's detail lines at 96 + it, the Channels panel's title at 24 + it inside the panel
        shift === 112 &&
        /<Label id="number" translation="\[248, 954\]"/.test(bannerXml) &&
        new RegExp(
          `titleX = x \\+ 24 \\+ ${shift}\\s+titleWidth = 596 - ${shift}`,
        ).test(channels)
      );
    })(),
    "(source-pinned) a mark surface lost its ChannelMark or pool, a component other than ChannelMark.bs assigns a uri or names the package folder, the guide tile draws the name again, the guide's lines widths changed (the channel line must stay 700 - shift, ending before the clock), the banner hides the name without a logo or lists the folder itself, Main() stopped warming the index (or a Task could add fields), a panel about no channel draws a mark, or the 112 px shift of the banner, the guide lines and the Channels panel are no longer one number",
  );
  // Stick finding on #241 (source-pinned): the transport timer also reconciles a paused transport with a playing player, not only the player's own "playing" event.
  record(
    "the transport timer repauses a player that plays under a paused transport (source-pinned)",
    (() => {
      const at = scene.indexOf("sub onTransportTimer()");
      const body = scene.slice(at, scene.indexOf("end sub", at));
      return /LiveTransportRepause\(m\.transport, m\.video\.state, m\.hasStream\)\s+m\.video\.control = "pause"\s+sendReport\(\{ type: "Paused", positionMs: currentPlayerMs\(\) \}\)/.test(
        body.replace(/\n\s*'[^\n]*/g, ""),
      );
    })(),
    "(source-pinned) onTransportTimer no longer pauses a player that plays under a paused transport",
  );
  // The stand-in's debug trace words (source-pinned; debug builds only, compiled to nothing in a release): the testers read them to see the run. Every one is a fixed word and a number, never an id, a title, an address or a time of day.
  record(
    "the stand-in run and its task trace every step in fixed words and numbers only (source-pinned)",
    (() => {
      const code = (f) =>
        fs
          .readFileSync(path.join(root, "src", "components", f), "utf-8")
          .split("\n")
          .filter((line) => !line.trim().startsWith("'"))
          .join("\n");
      const scene = code("LiveStandIn.bs");
      const task = code("LineupTask.bs");
      const lines = [
        ...(scene + task).matchAll(
          /JfDebugTrace\("(?:standin|lineup:build)[^\n]*\)/g,
        ),
      ].map((m) => m[0]);
      const words = [
        "standin:begin",
        "standin:minutesleft",
        "standin:sent",
        "standin:waiting",
        "standin:answer",
        "standin:stale",
        "standin:held",
        "standin:pieces",
        "standin:piecefailed",
        "standin:pieceend",
        "standin:giveup",
        "standin:notwanted",
        "standin:task:store",
        "standin:task:answer",
        "standin:task:held",
        "lineup:buildstart",
        "lineup:buildms",
      ];
      const text = scene + task;
      return (
        words.every((w) => text.includes(`JfDebugTrace("${w}"`)) &&
        /JfDebugTrace\("standin:" \+ JfDebugWord\(action\.kind\)/.test(scene) &&
        lines.length >= 18 &&
        lines.every(
          (l) =>
            !/\b(channelId|itemId|exclude|title|name|url|token|piece\.id|\.id\b)/.test(
              l.replace(/JfDebugTrace\("[a-z:]+"/, ""),
            ),
        )
      );
    })(),
    "a stand-in trace word is missing (begin, sent, waiting, answer, stale, held, the run's action, pieces, piece failed or ended, give up, the task's store, answer time and held store, the lineup build time), or a trace line names an id, a title, a time of day or an address",
  );
  // The info panel's details (the scene side of the fetch): one ItemDetailsTask per open, asked only for the playing item's id with a session, dropped by every close, an answer read only from that task while the panel is open on the
  // same item, the cache bounded and cleared with the lineup, and nothing but the item id and cancel ever set on the task.
  record(
    "the scene fetches the info panel's details with one ItemDetailsTask per open, drops it on every close and reads an answer only while the panel is open on the same item",
    (() => {
      const bare2 = (text) =>
        text
          .split("\n")
          .filter((line) => !line.trim().startsWith("'"))
          .join("\n");
      const fn2 = (name) => {
        const at = scene.search(new RegExp(`^(sub|function) ${name}\\(`, "m"));
        if (at < 0) return "";
        const rest = scene.slice(at);
        return bare2(rest.slice(0, rest.search(/^end (sub|function)/m)));
      };
      const start = fn2("startDetails");
      const result = fn2("onDetailsResult");
      return (
        (scene.match(/CreateObject\("roSGNode", "ItemDetailsTask"\)/g) || [])
          .length === 2 &&
        // the guide panel's own fetch: one at a time, dropped with the lineup, cached like the info panel's
        /stopGuideDetails\(\)\s+id = m\.guide\.restedItem/.test(
          fn2("onGuideRested"),
        ) &&
        /isSameNode\(m\.guideDetailsTask\)/.test(fn2("onGuideDetails")) &&
        /InfoPanelDetailsOutcome\(m\.guideOpen, m\.guideItemId, result, m\.detailsCache\)/.test(
          fn2("onGuideDetails"),
        ) &&
        /stopGuideDetails\(\)/.test(fn2("dropLineup")) &&
        /stopDetails\(\)\s+m\.infoItemId = invalid/.test(start) &&
        /activeSession\(\) = invalid\s+m\.infoPanel\.more = \{ loading: false \}\s+return/.test(
          start,
        ) &&
        /task\.itemId = id\s+task\.observeField\("result", "onDetailsResult"\)/.test(
          start,
        ) &&
        /task\.control = "RUN"/.test(start) &&
        (start.match(/task\.\w+ =/g) || []).every((u) =>
          /task\.(itemId|control) =/.test(u),
        ) &&
        /<Label id="hint"[^>]*text="Back to close"/.test(
          fs.readFileSync(
            path.join(root, "src", "components", "InfoPanel.xml"),
            "utf-8",
          ),
        ) &&
        /m\.infoOpen = false\s+m\.infoPanel\.visible = false\s+stopDetails\(\)/.test(
          fn2("closeInfo"),
        ) &&
        /unobserveField\("result"\)\s+m\.detailsTask\.cancel = true\s+m\.detailsTask\.control = "STOP"/.test(
          fn2("stopDetails"),
        ) &&
        /isSameNode\(m\.detailsTask\)/.test(result) &&
        /outcome = InfoPanelDetailsOutcome\(m\.infoOpen, m\.infoItemId, result, m\.detailsCache\)\s+if not outcome\.apply\s+return\s+end if\s+m\.detailsCache = outcome\.cache\s+m\.infoPanel\.more = outcome\.more/.test(
          result,
        ) &&
        // the fetch is for the item the card's own title belongs to (GuideDetailsFor's itemId), never m.air
        /sub startDetails\(id as dynamic\)/.test(scene) &&
        /m\.infoItemId = id\n/.test(start) &&
        !/m\.air/.test(start) &&
        /startDetails\(info\.details\.lookup\("itemId"\)\)/.test(
          fn2("openInfo"),
        ) &&
        /m\.detailsCache = \{\}/.test(fn2("dropLineup")) &&
        /m\.detailsTask\.observeField|print /.test(start + result) === false
      );
    })(),
    "the scene starts the details fetch other than once per open for the playing item with a session, keeps the task after a close, reads an answer when the panel is closed or open on another item, sets anything but the item id on the task, or never bounds or clears the cache",
  );
  // The program info (item 6, 6f-2b part 2): modal while up (before the transport keys), opened by Right while live (after them, before the last channel, with a paused transport counting as behind), closed by every route that changes
  // what is on or what owns the keys, content from InfoPanelFor (the guide panel's own details); the component takes no focus and its scroll action notifies on every set.
  record(
    "the program info is modal, opens on Right while live through InfoPanelBehind, closes on every route off the picture and shows InfoPanelFor's details",
    (() => {
      const bare = (text) =>
        text
          .split("\n")
          .filter((line) => !line.trim().startsWith("'"))
          .join("\n");
      const fnBody = (name) => {
        const at = scene.search(new RegExp(`^(sub|function) ${name}\\(`, "m"));
        if (at < 0) return "";
        const rest = scene.slice(at);
        return bare(rest.slice(0, rest.search(/^end (sub|function)/m)));
      };
      const hk = fnBody("handleKey");
      const at = (t, b) => b.indexOf(t);
      const panelXml = fs.readFileSync(
        path.join(root, "src", "components", "InfoPanel.xml"),
        "utf-8",
      );
      const liveXml = fs.readFileSync(
        path.join(root, "src", "components", "LiveScene.xml"),
        "utf-8",
      );
      return (
        at("if m.guideOpen or m.channelsOpen", hk) > -1 &&
        at("if m.guideOpen or m.channelsOpen", hk) <
          at(
            "InfoPanelKeyRoute(m.infoOpen, m.guideOpen, m.channelsOpen, m.hasStream, m.transport, key)",
            hk,
          ) &&
        at("InfoPanelKeyRoute(", hk) < at('if route = "modal"', hk) &&
        at('if route = "modal"', hk) < at('if route = "show"', hk) &&
        at('if route = "show"', hk) < at("if transportKey(key)", hk) &&
        at("if transportKey(key)", hk) < at("LastChannelKeyIs(", hk) &&
        /if route = "modal"\s+if InfoPanelSwallowsKey\(key, m\.infoRightHeld\)\s+return true\s+end if\s+act = InfoPanelKey\(key, m\.infoPanel\.scrollable\)\s+if act = "close"\s+closeInfo\(\)\s+else if act <> "none"\s+m\.infoPanel\.scrollAction = act\s+end if\s+return true\s+end if/.test(
          hk,
        ) &&
        /if route = "show"\s+return openInfo\(\)\s+end if/.test(hk) &&
        /if route = "modal"\s+if InfoPanelSwallowsKey\(key, m\.infoRightHeld\)\s+return true\s+end if\s+act = InfoPanelKey/.test(
          hk,
        ) &&
        /m\.infoRightHeld = InfoPanelHeldAfter\(m\.infoRightHeld, key, press\)/.test(
          hk,
        ) &&
        /m\.infoRightHeld = true\s+m\.infoPanel\.visible = true\s+m\.infoPanel\.details = info\.details/.test(
          fnBody("openInfo"),
        ) &&
        !/m\.top\.visible = true/.test(
          fs.readFileSync(
            path.join(root, "src", "components", "InfoPanel.bs"),
            "utf-8",
          ),
        ) &&
        !/InfoPanelOpensOn|InfoPanelBehind/.test(hk) &&
        /function openInfo\(\) as boolean\s+if not m\.hasStream or m\.transport = invalid\s+return false\s+end if\s+channelId = invalid/.test(
          fnBody("openInfo"),
        ) &&
        /info = InfoPanelFor\(m\.model, channelId, sittingNowMs\(\), m\.offsetMinutes\)\s+if not info\.ok\s+return false\s+end if\s+m\.infoOpen = true\s+m\.infoRightHeld = true\s+m\.infoPanel\.visible = true\s+m\.infoPanel\.details = info\.details/.test(
          fnBody("openInfo"),
        ) &&
        /m\.infoOpen = false\s+m\.infoPanel\.visible = false/.test(
          fnBody("closeInfo"),
        ) &&
        [
          "flipTo",
          "emitTuned",
          "dropLineup",
          "openGuide",
          "openChannels",
          "openEmptyGuide",
          "onStreamChanged",
          "onVideoState",
          "stopStream",
        ].every((name) => /closeInfo\(\)/.test(fnBody(name))) &&
        // Every place the stream is dropped without stopStream closes the info beside it, and a programme boundary (airNow, playItem) goes through stopStream.
        /m\.hasStream = false\s+closeInfo\(\)/.test(
          fnBody("onStreamChanged"),
        ) &&
        /m\.hasStream = false\s+closeInfo\(\)/.test(fnBody("onVideoState")) &&
        /stopStream\(\)\s+showChannelTuning\(\)/.test(fnBody("airNow")) &&
        /\n    stopStream\(\)\n    if what\.action = "hold"/.test(
          fnBody("airNow"),
        ) &&
        /result = PlaybackContent\(input, what\.offsetMs\)\s+stopStream\(\)/.test(
          fnBody("playItem"),
        ) &&
        /m\.measureTimer\.control = "stop"/.test(
          fs.readFileSync(
            path.join(root, "src", "components", "InfoPanel.bs"),
            "utf-8",
          ),
        ) &&
        !/setFocus|focusable|observeField\("focusedChild"/.test(
          panelXml +
            fs.readFileSync(
              path.join(root, "src", "components", "InfoPanel.bs"),
              "utf-8",
            ),
        ) &&
        /<field id="scrollAction" type="string" alwaysNotify="true" onChange="onScroll" \/>/.test(
          panelXml,
        ) &&
        /<InfoPanel id="info" \/>/.test(liveXml) &&
        /pkg:\/source\/ui\/InfoPanel\.bs/.test(liveXml)
      );
    })(),
    "the program info is not modal before the transport keys, opens on another key or without InfoPanelBehind, is not closed on a flip, a tune, a dropped lineup, the guide, Channels or a stopped stream, or the panel takes focus",
  );
  // Left and Right scrub while paused and OK plays (item 6, 6f-2a): the scene asks the ONE pure route (LiveTransportKeyRoute, tested directly) in transportKey and the key-up path asks LiveTransportKeyIsStep under the press's guards.
  // Only a loose guard is pinned here: the route is asked, nothing else decides the transport keys, and the release is guarded like the press.
  record(
    "the transport keys go through LiveTransportKeyRoute and their release through LiveTransportKeyIsStep with the press's guards",
    (() => {
      const bare = (text) =>
        text
          .split("\n")
          .filter((line) => !line.trim().startsWith("'"))
          .join("\n");
      const tkAt = scene.search(/^function transportKey\(/m);
      const tk =
        tkAt < 0
          ? ""
          : bare(scene.slice(tkAt, scene.indexOf("\nend function", tkAt)));
      const hkAt = scene.search(/^function handleKey\(/m);
      const hk =
        hkAt < 0
          ? ""
          : bare(scene.slice(hkAt, scene.indexOf("\nend function", hkAt)));
      return (
        /route = LiveTransportKeyRoute\(m\.transport, key\)/.test(tk) &&
        /if m\.transport = invalid or not \(m\.hasStream or broken\)\s+return false/.test(
          tk,
        ) &&
        !/key = "(play|rewind|replay|fastforward|OK|left|right)"/.test(tk) &&
        /LiveTransportKeyIsStep\(key\) and m\.transport <> invalid and m\.hasStream and not m\.guideOpen and not m\.channelsOpen/.test(
          hk,
        ) &&
        /applyTransport\(LiveTransportStepReleased\(m\.transport, sittingNowMsFine\(\)\)\)/.test(
          hk,
        )
      );
    })(),
    "a transport key is decided somewhere other than LiveTransportKeyRoute, or the release of a step key is decided from the transport's state or lacks the press's guards",
  );
  // The empty guide says Fire's words (GuideEmptyText), not a literal of its own.
  record(
    "the guide comes back from About where it was: the state is kept on the about action, the close to the guide asks for it, and one open uses it",
    /if outcome\.action\.kind = "about" then m\.kept = m\.state\s+m\.state = outcome\.state/.test(
      strip("GuideOverlay.bs"),
    ) &&
      /if m\.top\.returning and m\.kept <> invalid\s+m\.state = GuideStateReturned\(shownModel\(\), m\.kept, [^\n]*\n\s+else\s+m\.state = GuideStateOpen\([^\n]*\n\s+end if\s+m\.top\.returning = false/.test(
        strip("GuideOverlay.bs"),
      ) &&
      /if effect\.lookup\("toGuide"\) = true\s+m\.guide\.returning = true\s+openGuide\(\)/.test(
        subOf(scene, "onChannelsEffect"),
      ),
    "the guide does not keep its state for the About sheet, or does not return to it",
  );
  record(
    "a custom channel's library and collection names reach the About sheet",
    /ctx\.sourceNames = \{\}[\s\S]*ctx\.sourceNames\[pair\[1\] \+ "\|" \+ entry\.key\] = entry\.label[\s\S]*screen = ChannelsOpen\(ctx, choices\)/.test(
      strip("ChannelsTask.bs"),
    ),
    "ChannelsTask does not build the source names before the screen opens",
  );
  record(
    "only the About sheet names where Back goes; a confirm question keeps Back  Cancel",
    /lines = invalid\s+holds = invalid\s+back = invalid\s+if panel\.kind = "about"[\s\S]*back = ChannelPropertiesBackText\(ChannelsIsTrue\(screen\.lookup\("fromGuide"\)\)\)\s+end if[\s\S]*back: back \}/.test(
      strip("ChannelsTask.bs"),
    ) &&
      /back = view\.panel\.lookup\("back"\)\s+if back = invalid then back = "Back  Cancel"\s+m\.hints\.text = "OK  Choose     " \+ back/.test(
        strip("ChannelsOverlay.bs"),
      ),
    "the About sheet's way back is not set or not drawn",
  );
  record(
    "a stand-in piece gets the Programme change banner at its first picture, and on OK",
    /standIn = standInPlaying\(\)\s+if standIn then info = GuideProgrammeChangeBanner\([^\n]*\n\s+tuning = not standIn and/.test(
      subOf(scene, "showBannerRow"),
    ) &&
      /if firstPlay and not m\.guideOpen\s+if standInPlaying\(\) then showBanner\(\)/.test(
        scene,
      ),
    "a stand-in plays with no banner, or with the dead programme's",
  );
  record(
    "the Channels list says Fire's heads-up under it once it is ready",
    /m\.headsUp\.visible = false\s+if type/.test(strip("ChannelsOverlay.bs")) &&
      /m\.headsUp\.visible = true/.test(strip("ChannelsOverlay.bs")) &&
      fs
        .readFileSync(
          path.join(root, "src", "components", "ChannelsOverlay.xml"),
          "utf-8",
        )
        .includes(
          'text="The more channels you switch on, the longer the guide takes to get ready."',
        ),
    "the heads-up is missing or shows before the list does",
  );
  record(
    "a Channels group heading is secondary text under a rule, and a row with a reason dims its number, mark and name to 70%, as Fire's do",
    /slot\.rule\.visible = isHeading/.test(strip("ChannelsOverlay.bs")) &&
      /slot\.heading\.color = BrandColor\("secondary", m\.theme\)\s+slot\.rule\.color = BrandColor\("sheetLine", m\.theme\)/.test(
        strip("ChannelsOverlay.bs"),
      ) &&
      /opacity = 1\.0\s+if entry\.dim = true then opacity = 0\.7\s+slot\.number\.opacity = opacity\s+slot\.mark\.opacity = opacity\s+slot\.name\.opacity = opacity/.test(
        strip("ChannelsOverlay.bs"),
      ),
    "the heading or the dimmed row is drawn another way",
  );
  record(
    "the Changing channel row stores the choice and stays in the guide, and a tune draws static when Static is stored",
    /if outcome\.action\.kind = "channelChange"\s+(?:'[^\n]*\s+)*ViewerPrefWrite\(m\.prefs, "channelChange", GuideChannelChangeNext\(ViewerPrefRead\(m\.prefs, "channelChange"\), outcome\.action\.key\)\)\s+render\(\)\s+return true/.test(
      strip("GuideOverlay.bs"),
    ) &&
      /if ViewerPrefRead\(m\.prefs, "channelChange"\) = "snow"[\s\S]*?m\.snow\.visible = true\s+return\s+end if\s+m\.stan = StanScreenModel\("tuning"/.test(
        subOf(scene, "showTuneCard"),
      ),
    "OK on the row does not store the choice, or a tune does not read it",
  );
  record(
    "the guide overlay's empty-grid text is GuideEmptyText(), not a literal",
    /GuideEmptyText\(\)/.test(strip("GuideOverlay.bs")) &&
      !/Nothing is on right now/.test(strip("GuideOverlay.bs")),
    "GuideOverlay.bs draws its own empty-guide text instead of GuideEmptyText()",
  );
  // The grid rebuilds at the guide's own minute-aligned tick (item B2): the guide's tick rebuilds through one gated rebuildModel (the 60 s timer is stopped while the guide is open and restarts on close for the time left), a model that missed a block end is retried
  // each second with no gap, the seconds are set BEFORE the rebuild that reads them, the new model re-arms the tick, and the overlay tells the scene where its viewport is.
  const guideTickBody = subOf(scene, "onGuideClockTimer");
  const lineupBody = subOf(scene, "onLineup");
  const inOrder = (text, parts) => {
    let at = -1;
    return parts.every((part) => {
      const found = text.indexOf(part, at + 1);
      if (found < 0) return false;
      at = found;
      return true;
    });
  };
  record(
    "the minute rebuild: onTick and the guide's tick rebuild through the gated rebuildModel (stale retries capped, no gap; seconds before the rebuild), onLineup re-arms after replacing the model, the 60 s timer stops while the guide is open and restarts (stop, duration, start) on close only for a guide that was open, both openers reset the viewport slot and the retries",
    /rebuildModel\(50000#\)/.test(subOf(scene, "onTick")) &&
      inOrder(subOf(scene, "onTick"), [
        "m.tickTimer.duration <> 60",
        'm.tickTimer.control = "stop"',
        "m.tickTimer.duration = 60",
        'm.tickTimer.control = "start"',
        "rebuildModel(50000#)",
      ]) &&
      inOrder(guideTickBody, [
        "m.guide.nowSeconds = clockNowSeconds()",
        "GuideStaleRetryDelayMs(GuideModelStale(m.model, clockNowSeconds()), m.staleRetries)",
        "rebuildModel(gapMs)",
        "armGuideClock()",
      ]) &&
      inOrder(subOf(scene, "armGuideClock"), [
        "GuideNextTickDelayMs(m.model, guideViewportStartMs(), clockNowMsFine())",
        "GuideStaleRetryDelayMs(GuideModelStale(m.model, clockNowSeconds()), m.staleRetries)",
        "m.staleRetries = m.staleRetries + 1",
        "delayMs = retryMs",
        "m.guideClockTimer.duration = delayMs / 1000#",
      ]) &&
      /GuideRebuildDue\(m\.lastRebuildMs, nowMs, gapMs\)/.test(
        subOf(scene, "rebuildModel"),
      ) &&
      /m\.lastRebuildMs = nowMs\s+startLineupTask\(\)/.test(
        subOf(scene, "rebuildModel"),
      ) &&
      inOrder(lineupBody, [
        "m.guide.model = m.model",
        "m.staleRetries = 0",
        "if m.guideOpen",
        "armGuideClock()",
      ]) &&
      /if m\.guideOpen\s+armGuideClock\(\)/.test(lineupBody) &&
      inOrder(subOf(scene, "closeGuide"), [
        "wasOpen = m.guideOpen",
        "if wasOpen",
        'm.tickTimer.control = "stop"',
        "m.tickTimer.duration = GuideTickRestartMs(m.lastRebuildMs, piNowMs()) / 1000#",
        'm.tickTimer.control = "start"',
      ]) &&
      /GuideClockTimerOn\(\)\s+m\.tickTimer\.control = "stop"/.test(
        subOf(scene, "stopTickTimerForGuide"),
      ) &&
      (scene.match(/m\.guide\.viewportSlot = 0\s+m\.staleRetries = 0/g) || [])
        .length === 2 &&
      (scene.match(/^\s*stopTickTimerForGuide\(\)/gm) || []).length === 2 &&
      /viewportSlot" type="integer"/.test(
        fs.readFileSync(
          path.join(root, "src", "components", "GuideOverlay.xml"),
          "utf-8",
        ),
      ) &&
      /m\.top\.viewportSlot = CInt\(GuideFloorDiv\(/.test(
        strip("GuideOverlay.bs"),
      ),
    "the guide's tick does not rebuild through the gated rebuildModel, the capped stale retry or an order (seconds before the rebuild; stale decision after the next-tick delay) is missing, onLineup does not re-arm after replacing the model, the 60 s timer is not stopped on open or restarted (stop, duration, start) on close of an open guide, onTick does not restore the whole 60 s, or the viewport slot and retries are not reset by both openers",
  );
  // The details panel draws what GuideDetailsFor decides (item D2/D3): the tuned channel is passed in for the Playing word; the NOW word sits at x 200 with the single time line narrowed to 936 only when the cell is on air (and is back at 96 / 1040 otherwise); the
  // bar and its fill show only when the fields say so and the fill is clamped; the three times are drawn from the fields; the nodes are declared at the places the layout expects.
  const panelCode = strip("GuideOverlay.bs");
  const panelXml = fs.readFileSync(
    path.join(root, "src", "components", "GuideOverlay.xml"),
    "utf-8",
  );
  const panelNode = (id) =>
    new RegExp(`<[A-Za-z]+ id="${id}"[^>]*>`).exec(panelXml);
  record(
    "the station bug leads the panel's channel line only: hidden on the channel box and an empty panel, the paper icon in Light",
    /bug = boxRow = invalid and details\.channelLine <> ""\s+m\.bugInk\.visible = bug and m\.theme <> "light"\s+m\.bugPaper\.visible = bug and m\.theme = "light"\s+m\.bugWord\.visible = bug/.test(
      panelCode,
    ),
    "GuideOverlay.bs does not show and hide the station bug by the panel's state and theme",
  );
  record(
    "a lineup that hides the watched channel by Family Mode's cap moves on to the next channel, not the one below",
    /else\s+m\.channel = FamilyChannelAfter\(m\.order, previous\)\s+end if/.test(
      strip("LiveScene.bs"),
    ),
    "LiveScene.bs does not move past Family Mode's cap with FamilyChannelAfter",
  );
  record(
    "a Family Mode change filters the lineup again, stops on a cap with no channel, else moves off a channel it hides",
    /m\.order = GuideFlipOrder\(m\.lineup\)\s+if m\.order\.count\(\) = 0\s+showFamilyEmpty\(\)\s+return\s+end if\s+m\.guide\.model = m\.model\s+if m\.channel = invalid then return\s+target = FamilyChannelAfter\(m\.order, m\.channel\)/.test(
      strip("LiveScene.bs"),
    ) &&
      /sub showFamilyEmpty\(\)\s+dropLineup\(\)\s+m\.loadState = "refused"/.test(
        strip("LiveScene.bs"),
      ),
    "LiveScene.bs does not apply a Family Mode change as expected",
  );
  record(
    "a first sync that fails with no network link waits for it, then loads again by itself",
    /m\.awaitingNetwork = m\.firstSync and m\.syncWalked and not CreateObject\("roDeviceInfo"\)\.GetLinkStatus\(\)/.test(
      strip("LiveScene.bs"),
    ) &&
      /if not CreateObject\("roDeviceInfo"\)\.GetLinkStatus\(\) then return\s+beginLibrary\(\)/.test(
        strip("LiveScene.bs"),
      ) &&
      /if not m\.awaitingNetwork\s+if m\.loadState = "failed" then showUnreachable/.test(
        strip("LiveScene.bs"),
      ),
    "LiveScene.bs does not wait for the network on a first sync",
  );
  record(
    "a PIN reset revokes an approver's session even when cancelled, and only then clears the PIN",
    /if act\.kind = "done"\s+finishReset\(act, stored, session\)\s+return\s+end if\s+if m\.top\.cancel then return/.test(
      strip("FamilyResetTask.bs"),
    ) &&
      /JfRunCall\(logout\.value, session, "logout", \{\}\)\s+end if\s+if m\.top\.cancel then return\s+if outcome = "approved"/.test(
        strip("FamilyResetTask.bs"),
      ),
    "FamilyResetTask.bs can leave an approver's session live, or clear the PIN after a cancel",
  );
  record(
    "the guide panel draws NOW before the facts on air, the bar only when the fields say so (clamped), and the three times from GuideDetailsFor, which is given the playing channel",
    /GuideDetailsFor\(model, state\.focus, nowMs, offset, m\.top\.playingChannelId\)/.test(
      panelCode,
    ) &&
      /rows = GuidePanelRows\(details\.subtitle <> "", meta <> "", details\.onNow, tags\.count\(\) > 0\)\s+[\s\S]*?placeTags\(tags, tagY\)\s+m\.detailMeta\.text = meta\s+m\.nowLabel\.text = ""\s+metaX = 96\s+if details\.onNow\s+m\.nowLabel\.text = "NOW"\s+metaX = 200\s+end if/.test(
        panelCode,
      ) &&
      /m\.progressTrack\.visible = GuideHasProgress\(details\.progress\)\s+m\.progressFill\.visible = GuideHasProgress\(details\.progress\)\s+m\.progressFill\.width = GuideProgressWidth\(details\.progress, 1040\)/.test(
        panelCode,
      ) &&
      /m\.timeStart\.text = details\.timeStart\s+m\.timeLeft\.text = details\.timeLeft\s+m\.timeEnd\.text = details\.timeEnd/.test(
        panelCode,
      ) &&
      /translation="\[96, 220\]"[^>]*width="100"/.test(
        panelNode("nowLabel")?.[0] ?? "",
      ) &&
      /translation="\[96, 220\]"[^>]*width="360"/.test(
        panelNode("timeStart")?.[0] ?? "",
      ) &&
      /translation="\[96, 216\]"[^>]*width="1040" height="4"/.test(
        panelNode("progressTrack")?.[0] ?? "",
      ) &&
      /translation="\[96, 216\]"[^>]*height="4"/.test(
        panelNode("progressFill")?.[0] ?? "",
      ) &&
      /translation="\[96, 220\]" width="1040" height="44"/.test(
        panelNode("detailTime")?.[0] ?? "",
      ) &&
      ["timeLeft", "timeEnd"].every((id) => panelNode(id) !== null),
    "the guide panel does not draw NOW before the facts only on air, the clamped bar only when the fields say so, or the three times from GuideDetailsFor, or is not told the playing channel, or a node is not at its place",
  );
  // The first visit's note (item D4): the flag is taken once, by the scene's openFirstVisitGuide on the FIRST tune of a lineup (previous = invalid); nothing else calls FirstVisitTake; the overlay shows the note
  // in the panel's place and a press dismisses it, then does its job; the field is consumed on open.
  const firstVisitCallers = [];
  const firstVisitScan = (dir) => {
    for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
      const full = path.join(dir, entry.name);
      if (entry.isDirectory()) firstVisitScan(full);
      else if (/\.(bs|brs)$/.test(entry.name)) {
        const text = fs.readFileSync(full, "utf-8").replace(/^\s*'.*$/gm, "");
        if (/\bFirstVisitTake(In)?\(/i.test(text))
          firstVisitCallers.push(path.relative(path.join(root, "src"), full));
      }
    }
  };
  firstVisitScan(path.join(root, "src"));
  record(
    "the first visit's flag is taken only by LiveScene's openFirstVisitGuide (the store defines it), on the first tune of a lineup, and the overlay's note is dismissed by a press and consumed on open",
    JSON.stringify(firstVisitCallers.sort()) ===
      JSON.stringify([
        "components/LiveScene.bs",
        "source/platform/FirstVisitStore.bs",
      ]) &&
      /FirstVisitTake\(m\.lineupAccount\.serverId, m\.lineupAccount\.userId\)/.test(
        subOf(scene, "openFirstVisitGuide"),
      ) &&
      (scene.match(/\bFirstVisitTake\(/gi) || []).length === 1 &&
      /if previous = invalid\s+openFirstVisitGuide\(\)/.test(
        subOf(scene, "onLineup"),
      ) &&
      /m\.firstVisitNote = m\.top\.firstVisit\s+m\.top\.firstVisit = false/.test(
        strip("GuideOverlay.bs"),
      ) &&
      /if m\.firstVisitNote and GuideFirstVisitDismisses\(press\)\s+m\.firstVisitNote = false/.test(
        strip("GuideOverlay.bs"),
      ) &&
      /if m\.firstVisitNote\s+details = GuideFirstVisitPanel\(\)/.test(
        strip("GuideOverlay.bs"),
      ),
    `the first visit's flag has another caller (${firstVisitCallers.join(", ")}), is not taken on the first tune only, or the overlay's note is not dismissed by a press, not consumed on open or not drawn in the panel's place`,
  );
  // The banner (item E1): the slot is followed by the minutes left, the title row collapses when there is no title (the subtitle takes its place), and the layout nodes are where the pure rows expect them.
  const bannerCode = strip("ChannelBanner.bs");
  const bannerNodes = fs.readFileSync(
    path.join(root, "src", "components", "ChannelBanner.xml"),
    "utf-8",
  );
  record(
    "the banner reads every field of its info by lookup with a type guard, joins the meta line with middle dots, and hides an empty title",
    !/\binfo\.(title|subtitle|rangeText|progress|numberText|name|nextText|minutesLeft|joinedText|label)\b/.test(
      bannerCode,
    ) &&
      [
        "numberText",
        "name",
        "rangeText",
        "minutesLeft",
        "joinedText",
        "title",
        "subtitle",
        "nextText",
        "label",
      ].every((key) =>
        new RegExp(`bannerText\\(info, "${key}"\\)`).test(bannerCode),
      ) &&
      /GuideBannerFill\(info\.lookup\("progress"\), 1724\)/.test(bannerCode) &&
      /\bbannerText\b[\s\S]*info\.lookup\(key\)/.test(bannerCode) &&
      /return " " \+ Chr\(183\) \+ " " \+ text/.test(bannerCode) &&
      /m\.title\.visible = GuideBannerHasTitle\(title\)/.test(bannerCode),
    "the banner reads a field of its info with a dot, not a type-guarded lookup, drops a meta part or its middle dot, or shows an empty title",
  );
  // The banner's number label is as wide as its text, and the row is placed over the measured widths, again once the text is laid out.
  const numberTag =
    /<Label id="number"[^>]*>[\s\S]*?<\/Label>/.exec(bannerNodes)?.[0] ?? "";
  const subBody = (name) => {
    const at = bannerCode.search(new RegExp(`^sub ${name}\\(`, "m"));
    return at < 0
      ? ""
      : bannerCode.slice(at, bannerCode.indexOf("\nend sub", at));
  };
  const inOrderIn = (text, parts) => {
    let at = -1;
    return parts.every((part) => {
      const found = text.indexOf(part, at + 1);
      if (found < 0) return false;
      at = found;
      return true;
    });
  };
  record(
    "the banner's number label has no fixed width; the row is placed (GuideBannerLayout over the measured widths) after the banner is visible and again by a one-shot timer once the text is laid out",
    numberTag !== "" &&
      !/\bwidth=/.test(numberTag) &&
      /<Timer id="measureTimer" repeat="false"/.test(bannerNodes) &&
      /m\.measureTimer\.observeField\("fire", "onMeasure"\)/.test(bannerCode) &&
      inOrderIn(subBody("onInfo"), [
        'm.number.text = bannerText(info, "numberText")',
        "m.top.visible = true",
        "placeRow(false)",
        'm.measureTimer.control = "stop"',
        'm.measureTimer.control = "start"',
      ]) &&
      inOrderIn(subBody("onInfo"), [
        "m.name.width = 0",
        "m.episode.width = 0",
        "m.tail.width = 0",
        'm.number.text = bannerText(info, "numberText")',
      ]) &&
      inOrderIn(subBody("placeRow"), [
        "number: m.number.boundingRect().width",
        "layout = GuideBannerLayout(",
        "if settled",
        "m.name.width = layout.nameWidth",
      ]) &&
      /if m\.top\.visible\s+placeRow\(true\)/.test(subBody("onMeasure")),
    "the banner's number label has a fixed width again (a 3-digit number is cut), or the row is not placed after the banner is visible and again by the one-shot measure timer",
  );
  // A channel change lies under Stan's card until the picture plays: the Video node is below every card, a tune's play shows the card over it, and "playing" (showVideo) takes it away.
  {
    const scene = strip("LiveScene.bs");
    const xml = fs.readFileSync(
      path.join(root, "src", "components", "LiveScene.xml"),
      "utf-8",
    );
    record(
      "the first sync shows Stan, and hiding the sync screen takes him away",
      /<StanArtHost id="syncStan" \/>/.test(xml) &&
        /showCard\(model\.headline, model\.line\)\s+end if\s+if phase = "walking" then m\.syncWalked = true\s+if m\.syncWalked then m\.syncStan\.cue = StanSyncCue\(phase\)/.test(
          scene,
        ) &&
        /m\.syncStan\.cue = ""/.test(subOf(scene, "hideSyncScreen")),
      "the sync screen no longer shows or clears Stan",
    );
    record(
      "a first sync starts with Stan; a later load, and a failure after a finished one, start with none (#366)",
      /m\.firstSync = not FirstSyncDone\(sessionUserId\(\)\)\s+m\.syncWalked = m\.firstSync\s+m\.failReason = ""\s+showSyncScreen\("starting", invalid\)/.test(
        subOf(scene, "startLibraryLoad"),
      ) &&
        /if m\.loadState <> "loading" and m\.loadState <> "choosing" then m\.syncWalked = false\s+m\.loadState = "failed"/.test(
          subOf(scene, "showLoadFailedCard"),
        ),
      "a later failure or a new load can show Stan from the finished one",
    );
    record(
      "a tune shows the stand-by card over the loading picture until it plays",
      xml.indexOf('<Video id="video"') < xml.indexOf('<Rectangle id="card"') &&
        /m\.tuneCard = tuning\s+playItem\(session, what, nowMs\)\s+m\.tuneCard = false/.test(
          scene,
        ) &&
        /showVideo\(\)\s+if m\.tuneCard then showTuneCard\(\)/.test(scene) &&
        /state = "paused" and \(m\.stan <> invalid or m\.snow\.visible\)\s+showVideo\(\)/.test(
          scene,
        ) &&
        /if m\.stan <> invalid and m\.hasStream then showTuneCard\(\)/.test(
          scene,
        ) &&
        /if not pictureIsPassed\(\) then showVideo\(\)/.test(scene) &&
        /if state <> "playing" and pictureIsPassed\(\)\s+disarmStall\(\)\s+return\s+end if\s+if act = "dead"/.test(
          subOf(scene, "onVideoState"),
        ) &&
        /return m\.air\.channelId <> m\.channel\.id/.test(scene) &&
        /m\.snow\.settle = true/.test(subOf(scene, "showVideo")) &&
        !/m\.snow/.test(subOf(scene, "hideStan")),
      "the Video node draws over the card again, or a tune no longer shows the card until the picture plays",
    );
  }
  // SyncNow.bs calls GuideClockText (GuideModel.bs), SyncPolicy.bs and SyncRefresh.bs, which are resolved at runtime: every component that includes it must include those too (the compiler also fails on a missing function, and its Needs header is read above).
  const syncNowHosts = fs
    .readdirSync(path.join(root, "src", "components"))
    .filter((f) => f.endsWith(".xml"))
    .filter((f) =>
      /source\/app\/SyncNow\.bs/.test(
        fs.readFileSync(path.join(root, "src", "components", f), "utf-8"),
      ),
    );
  record(
    "every component that includes SyncNow.bs also includes GuideModel.bs, SyncPolicy.bs and SyncRefresh.bs",
    syncNowHosts.length > 0 &&
      syncNowHosts.every((f) => {
        const xml = fs.readFileSync(
          path.join(root, "src", "components", f),
          "utf-8",
        );
        return ["ui/GuideModel", "app/SyncPolicy", "app/SyncRefresh"].every(
          (need) => xml.includes(`source/${need}.bs`),
        );
      }),
    `SyncNow.bs is included without the files it calls in: ${syncNowHosts.join(", ")}`,
  );
  const pickerRender = subOf(pickerScene, "render");
  // The picker's key wiring (a device batch found a CheckList that wrapped past its last row, so Continue could not be reached, and a focus that jumped to the first row after every OK): the list is a
  // MarkupList of LibraryRow items (floating focus; that it does not wrap is UNVERIFIED, #258, so a wrap is caught in onFocused), a press only updates the rows in place (the content is assigned only when the set of rows changes, because assigning it
  // resets the focus), Down reaches the button and Up goes back to the last row. Convention checks: the device is the proof (docs/library-selection.md).
  const pickerXml = fs.readFileSync(
    path.join(root, "src", "components", "LibraryPickerScene.xml"),
    "utf-8",
  );
  record(
    "the picker's collections row is taller than a library's, set before the content",
    /if row\.id = LibraryPickerHouseholdId\(\) then height = 128[\s\S]*m\.list\.rowHeights = heights[\s\S]*m\.list\.content = content/.test(
      subOf(pickerScene, "syncRows"),
    ),
    "the collections row no longer gets its own height",
  );
  record(
    "the picker's list is wired thin: a MarkupList of LibraryRow items with floating focus, the plan decides content vs row edits, a wrap onto the first row is caught, a press goes through the model, Down reaches the button and Up the last row",
    /<MarkupList id="list"[^>]*itemComponentName="LibraryRow"[^>]*vertFocusAnimationStyle="floatingFocus"/.test(
      pickerXml,
    ) &&
      !/<CheckList|<LabelList/.test(pickerXml) &&
      /LibraryPickerWrapped\(/.test(subOf(pickerScene, "onFocused")) &&
      /LibraryPickerRowKindLine\(/.test(subOf(pickerScene, "fillRow")) &&
      /<Button id="button"[^>]*iconUri=""/.test(pickerXml) &&
      /LibraryPickerRowsPlan\(/.test(subOf(pickerScene, "syncRows")) &&
      !/checkedState/.test(pickerScene) &&
      /observeField\("itemSelected", "onSelected"\)/.test(pickerScene) &&
      /LibraryPickerPress\(/.test(subOf(pickerScene, "onSelected")) &&
      !/m\.list\.content = /.test(subOf(pickerScene, "onSelected")) &&
      /key = "down" and m\.list\.hasFocus\(\)/.test(pickerScene) &&
      /m\.button\.setFocus\(true\)/.test(pickerScene) &&
      /m\.list\.jumpToItem = m\.rowIds\.count\(\) - 1/.test(pickerScene),
    "the picker's list is no longer a floating-focus MarkupList of LibraryRow (a CheckList, a LabelList or a floating-focus change), no longer catches a wrap, no longer asks the plan, or Down/Up no longer move between the list and the button",
  );
  record(
    "the Libraries screen opens with its loading line and Back ends the peek: the scene publishes the loading event and bounds the task's wait, the host lets a screen replace only a loading one, and a dismissal stops the peek",
    /LibraryLoadingEvent\(/.test(subOf(scene, "openLibraries")) &&
      /task\.waitMs = LibraryPeekWaitMs\(\)/.test(
        subOf(scene, "openLibraries"),
      ) &&
      /stopPeekTask\(\)/.test(subOf(scene, "onLibrariesDismissed")) &&
      /LibraryScreenMayShow\(/.test(subOf(mainBs, "onLibrariesScreen")) &&
      /else if m\.pickerMode = LibraryModeChange\(\)[\s\S]*librariesDismissed = true/.test(
        subOf(mainBs, "onPickerExit"),
      ) &&
      /m\.pickerLoading = false/.test(subOf(mainBs, "hidePicker")) &&
      /hidePicker\(\)/.test(subOf(mainBs, "showSignIn")) &&
      /clearLibrariesScreen\(\)[\s\S]*stopLibraryTask\(\)/.test(
        subOf(scene, "endSession"),
      ) &&
      /LibraryPeekResultStep\(/.test(subOf(scene, "onPeekResult")) &&
      /LibraryPeekMayStart\(/.test(subOf(scene, "openLibraries")) &&
      /LibraryPickerRouteLoading\(\)/.test(pickerScene) &&
      /m\.lineupAccount = invalid/.test(subOf(scene, "dropLineup")) &&
      /activeSession\(\) = invalid/.test(
        scene
          .slice(scene.search(/^function openEmptyGuide\(/m))
          .split(/^end function/m)[0],
      ),
    "the Libraries screen's loading line, the peek's bounded wait, its cancel on Back, or the empty guide's session guard is no longer wired",
  );
  record(
    "the picker's render resets the button (visible and focusable) before any phase turns it off",
    /m\.button\.visible = true\s*\n\s*m\.button\.focusable = true[\s\S]*LibraryPickerPhaseLoadFailed\(\)/.test(
      pickerRender,
    ),
    "render no longer resets the button's visible and focusable first, so the load-failed phase could leave Retry unfocusable for the next show",
  );
  const guideOverlayXml = fs.readFileSync(
    path.join(root, "src", "components", "GuideOverlay.xml"),
    "utf-8",
  );
  record(
    "the guide's Libraries row is drawn (a chip for the model's menu item) and opens the screen through the scene's action handler",
    /id="librariesChip"/.test(guideOverlayXml) &&
      /id="librariesLabel"[^>]*text="Libraries"/.test(guideOverlayXml) &&
      /m\.librariesChip/.test(strip("GuideOverlay.bs")) &&
      /action\.kind = "libraries"[\s\S]*openLibraries\(\)/.test(
        subOf(scene, "onGuideAction"),
      ),
    "the Libraries chip is not drawn or the guide's action does not open the screen",
  );
  record(
    "every component includes the scripts that the files it includes say they need, and every Needs header is readable",
    problems.length === 0,
    problems.join("; "),
  );
});

// Brand colours (issue #260): src/source/ui/BrandColors.bs holds Fire's tokens (core/ui BrandColors.kt, read from the reference at test time; the same file at
// REFERENCE_COMMIT and at Fire's main), and no colour in src/components is anything else. XML cannot call a function, so its literals are held to the set here.
section("6s brand colours", () => {
  const ui = path.join(
    root,
    "..",
    "stationbreaktv",
    "core",
    "ui",
    "src",
    "main",
    "kotlin",
    "tv",
    "stationbreak",
    "core",
    "ui",
  );
  const kotlin = fs.readFileSync(path.join(ui, "BrandColors.kt"), "utf-8");
  const fire = {};
  for (const m of kotlin.matchAll(/val (\w+) = Color\(0xFF([0-9A-F]{6})\)/g))
    fire[m[1]] = m[2];
  const guide = fs.readFileSync(path.join(ui, "GuideColors.kt"), "utf-8");
  const alpha = /FOCUS_SECONDARY_ALPHA = ([0-9.]+)f/.exec(guide);
  const bs = fs.readFileSync(
    path.join(root, "src", "source", "ui", "BrandColors.bs"),
    "utf-8",
  );
  const mine = {};
  for (const m of bs.matchAll(
    /^' BrandColors\.(\w+):[^\n]*\nfunction (\w+)\(\) as string\n {4}return "0x([0-9A-F]{6})FF"/gm,
  ))
    mine[m[1]] = m[3];
  const tokens = Object.keys(mine);
  record(
    "the Roku colour file names Ink, Panel, Line, Cream, Muted and Orange, each with the value of Fire's BrandColors.kt",
    ["Ink", "Panel", "Line", "Cream", "Muted", "Orange"].every((t) =>
      tokens.includes(t),
    ) && tokens.every((t) => fire[t] === mine[t]),
    tokens.map((t) => `${t} ${mine[t]} vs ${fire[t]}`).join("; "),
  );
  const secondary =
    /function BrandFocusSecondary\(\) as string\n {4}return "0x([0-9A-F]{6})([0-9A-F]{2})"/.exec(
      bs,
    );
  record(
    "the focus secondary colour is Ink at Fire's FOCUS_SECONDARY_ALPHA (GuideColors.kt)",
    secondary !== null &&
      alpha !== null &&
      secondary[1] === fire.Ink &&
      parseInt(secondary[2], 16) === Math.round(Number(alpha[1]) * 255),
    `${secondary && secondary[0]} vs alpha ${alpha && alpha[1]}`,
  );
  // XML draws Dark until it is painted, so the light tokens are not literals.
  const lightOnly = [
    "Paper",
    "PaperEdge",
    "PaperLift",
    "PaperLine",
    "PaperTrack",
    "DeepOrange",
    "DarkGrey",
  ];
  const allowed = new Set(
    tokens.filter((t) => !lightOnly.includes(t)).map((t) => mine[t]),
  );
  const stray = [];
  const dir = path.join(root, "src", "components");
  for (const name of fs.readdirSync(dir).sort()) {
    if (!/\.(xml|bs)$/.test(name)) continue;
    // MainScene's black is the letterbox behind the video, not a brand colour: the one exception.
    const text = fs.readFileSync(path.join(dir, name), "utf-8");
    for (const m of text.matchAll(/0x([0-9A-Fa-f]{6})([0-9A-Fa-f]{2})\b/g)) {
      if (name === "MainScene.bs" && m[1] === "000000") continue;
      // The menu sheet's scrim: black at 55% (Fire's Sheet.kt SHEET_SCRIM_ALPHA, 0x8C), the other exception.
      if (
        name === "GuideOverlay.xml" &&
        m[1] === "000000" &&
        m[2].toUpperCase() === "8C"
      )
        continue;
      if (name.endsWith(".bs") || !allowed.has(m[1].toUpperCase()))
        stray.push(`${name}: ${m[0]}`);
    }
  }
  record(
    "no component draws a colour that is not a brand colour (XML literals from the set, .bs through BrandColors.bs, MainScene's black excepted)",
    stray.length === 0,
    stray.slice(0, 8).join("; "),
  );
  // #300: a painted component's XML literals are exactly its roles' Dark values, so painting it changes nothing in Dark.
  const darkRoles = Object.fromEntries(
    [
      .../else\s+roles = \{[^}]*\}/
        .exec(bs)[0]
        .matchAll(/(\w+): Brand(\w+)\(\)/g),
    ].map((m) => [m[1], mine[m[2]]]),
  );
  // Each role is the field of Fire's GuideColors.Dark / .Light it stands for.
  const fields = {
    page: "page",
    card: "card",
    sheet: "surface",
    line: "line",
    track: "progressTrack",
    text: "textPrimary",
    secondary: "textSecondary",
    accent: "accent",
    focusText: "focusText",
  };
  const off = [];
  for (const theme of ["Dark", "Light"]) {
    const from = guide.indexOf(`val ${theme} =`);
    let block = guide.slice(
      from,
      theme === "Dark" ? guide.indexOf("val Light =") : undefined,
    );
    if (theme === "Dark")
      block += /val DarkSheet =\s+SheetColors\([^)]*\)/.exec(guide)[0];
    const roles =
      theme === "Dark"
        ? /else\s+roles = \{[^}]*\}/
        : /theme = "Light"\s+roles = \{[^}]*\}/;
    const got = Object.fromEntries(
      [...(roles.exec(bs) ?? [""])[0].matchAll(/(\w+): Brand(\w+)\(\)/g)].map(
        (m) => [m[1], m[2]],
      ),
    );
    for (const [role, field] of Object.entries(fields)) {
      const theirs = new RegExp(`\\b${field} = BrandColors\\.(\\w+)`).exec(
        block,
      );
      if (!theirs || got[role] !== theirs[1])
        off.push(`${theme} ${role}: ${got[role]} vs ${theirs && theirs[1]}`);
    }
  }
  record(
    "BrandColor gives each role the token Fire's GuideColors gives it, in Dark and in Light",
    off.length === 0,
    off.join("; "),
  );
  for (const [name, fn] of [
    ["ChannelsOverlay", "ChannelsOverlayColours"],
    ["GuideOverlay", "GuideOverlayColours"],
  ]) {
    const xml = fs.readFileSync(path.join(dir, `${name}.xml`), "utf-8");
    const code = fs.readFileSync(path.join(dir, `${name}.bs`), "utf-8");
    const table = new RegExp(`function ${fn}\\(\\)[\\s\\S]*?end function`).exec(
      code,
    )[0];
    const specs = Object.fromEntries(
      [...table.matchAll(/(\w+): "([\w/]+)"/g)].map((m) => [
        m[1],
        m[2].split("/"),
      ]),
    );
    const wrong = [];
    // Every coloured node has an id, so none slips past (the menu's black scrim is in no theme).
    const coloured = xml
      .replace(/<!--[\s\S]*?-->/g, "")
      .match(/\bcolor="0x(?!000000)/g);
    const named = xml
      .replace(/<!--[\s\S]*?-->/g, "")
      .match(/<\w+ id="\w+"[^>]*?\bcolor="0x(?!000000)/g);
    if (coloured.length !== named.length)
      wrong.push(
        `${coloured.length - named.length} coloured nodes without an id`,
      );
    for (const m of xml.matchAll(
      /<\w+ id="(\w+)"[^>]*?\bcolor="0x([0-9A-F]{6})([0-9A-F]{2})"/g,
    )) {
      const spec = specs[m[1]];
      if (m[2] === "000000") continue;
      if (!spec || darkRoles[spec[0]] !== m[2] || (spec[1] ?? "FF") !== m[3])
        wrong.push(`${m[1]} ${m[2]}${m[3]} vs ${spec}`);
      delete specs[m[1]];
    }
    if (name === "GuideOverlay")
      record(
        "the menu sheet's rule takes the sheet-line role and lies over the sheet, as Fire's does",
        /menuEdge: "sheetLine"/.test(table) &&
          /id="menuSheet" translation="\[0, 0\]" width="520"/.test(xml) &&
          /id="menuEdge" translation="\[518, 0\]" width="2"/.test(xml) &&
          // The User guide's ground is drawn later: it stops short of the rule.
          /id="userGuideBack" translation="\[0, 0\]" width="518"/.test(xml),
        "the rule is off the sheet or takes another role",
      );
    record(
      `${name} paints every coloured node, and in Dark with the XML's own colours`,
      wrong.length === 0 && Object.keys(specs).length === 0,
      `${wrong.join("; ")} unpainted or unknown: ${Object.keys(specs)}`,
    );
  }
});

// Brand fonts (issue #260, docs/fonts.md): the six TrueType files in src/fonts/ are Fire's own, byte for byte (core/ui/src/main/res/font/, read from the reference at test
// time) with their OFL texts; docs/fonts.sha256 lists them; src/source/ui/BrandFonts.bs holds the type scale (Fire's sp at 2x, DESIGN.md); and every <Font> in
// src/components, and every role a component asks for in code, is one of its roles. No component uses a system font.
section("6t brand fonts", () => {
  const crypto = require("crypto");
  const sha = (bytes) =>
    crypto.createHash("sha256").update(bytes).digest("hex");
  const dir = path.join(root, "src", "fonts");
  const listed = listPlainFiles(dir);
  const manifest = new Map();
  for (const line of fs
    .readFileSync(path.join(root, "docs", "fonts.sha256"), "utf-8")
    .split("\n")) {
    const hit = /^([0-9a-f]{64}) {2}src\/fonts\/(.+)$/.exec(line);
    if (hit) manifest.set(hit[2], hit[1]);
    else if (line !== "")
      record("fonts manifest line is well formed", false, line);
  }
  record(
    "src/fonts holds plain files only, exactly the ones docs/fonts.sha256 lists: Manrope Regular, Medium, SemiBold and Bold, Space Mono Bold, Ranchers, Jost Bold and ExtraBold, Plus Jakarta Sans Medium to ExtraBold, and the five OFL texts",
    listed.problems.length === 0 &&
      listed.files.join("\n") === [...manifest.keys()].sort().join("\n") &&
      listed.files.length === 17,
    `${listed.files.length} files; ${listed.problems.join("; ")}`,
  );
  const mismatched = listed.files.filter(
    (n) => sha(fs.readFileSync(path.join(dir, n))) !== manifest.get(n),
  );
  record(
    "every bundled font and licence file matches its hash in docs/fonts.sha256",
    mismatched.length === 0,
    mismatched.join("; "),
  );
  // Fire's files: the same bytes. The OFL texts are stored LF in both repositories.
  const fire = path.join(root, "..", "stationbreaktv", "core", "ui");
  const pairs = {
    "Manrope-Regular.ttf": "src/main/res/font/manrope_regular.ttf",
    "Manrope-Medium.ttf": "src/main/res/font/manrope_medium.ttf",
    "Manrope-SemiBold.ttf": "src/main/res/font/manrope_semibold.ttf",
    "Manrope-Bold.ttf": "src/main/res/font/manrope_bold.ttf",
    "SpaceMono-Bold.ttf": "src/main/res/font/space_mono_bold.ttf",
    "Ranchers-Regular.ttf": "src/main/res/font/ranchers_regular.ttf",
    "OFL-Manrope.txt": "src/main/assets/licenses/OFL-Manrope.txt",
    "OFL-SpaceMono.txt": "src/main/assets/licenses/OFL-SpaceMono.txt",
    "OFL-Ranchers.txt": "src/main/assets/licenses/OFL-Ranchers.txt",
  };
  const fireManifest = fs.readFileSync(
    path.join(fire, "fonts.sha256"),
    "utf-8",
  );
  const notFire = Object.entries(pairs)
    .filter(([mine, theirs]) => {
      const bytes = fs.readFileSync(path.join(fire, theirs));
      return (
        sha(bytes) !== manifest.get(mine) ||
        !fireManifest.includes(`${manifest.get(mine)}  ${theirs}`) ||
        !fs.readFileSync(path.join(dir, mine)).equals(bytes)
      );
    })
    .map(([mine]) => mine);
  record(
    "every font and OFL text is byte for byte Fire's (core/ui/src/main/res/font, assets/licenses) and Fire's own manifest lists the same hash",
    notFire.length === 0,
    notFire.join("; "),
  );
  // "The set" faces are newer than REFERENCE_COMMIT, so the checkout lacks them: these are the hashes in Fire's core/ui/fonts.sha256 at cf592f27.
  const setFire = {
    "Jost-Bold.ttf":
      "dbc0f62fa0fd28db503db250c522dfe485fa92534145ddf54090310a4d2043cf",
    "Jost-ExtraBold.ttf":
      "bd5fbbe63558accdb59de76f111176de3ec047378a3ad6e9b52242c0a76c445f",
    "PlusJakartaSans-Medium.ttf":
      "71792e14e0cddabe8c841adcf19af2d6d9ba15d601fadcee85b628f2fdebc32e",
    "PlusJakartaSans-SemiBold.ttf":
      "78bd7ed588a552787563ed38b7b0d22442daf847531f04889368a51e0c450156",
    "PlusJakartaSans-Bold.ttf":
      "1231e9a017c81509c68f6bdbf520535248f71c9e7515c5d92d1b5c164c93d6eb",
    "PlusJakartaSans-ExtraBold.ttf":
      "c8d553a7956de3bf2e329bfb1692c96b5735ac7a65b711331705c36b598f0c87",
    "OFL-Jost.txt":
      "1af3438a4d5f0ed2bdbc5751a5a67ebf6d537334161184b7fbb68503ef0ea0c5",
    "OFL-PlusJakartaSans.txt":
      "995c7199cab65954f545996326755daee7b63cc6b42b06c13da1f9502ab08a99",
  };
  const notSet = Object.entries(setFire)
    .filter(([name, hash]) => manifest.get(name) !== hash)
    .map(([name]) => name);
  record(
    "the set's fonts and OFL texts are the bytes Fire ships",
    notSet.length === 0,
    notSet.join("; "),
  );
  const staged = path.join(root, "out", ".roku-deploy-staging", "fonts");
  const stagedList = listPlainFiles(staged);
  const stagedProblems = [...stagedList.problems];
  if (stagedList.files.join("\n") !== listed.files.join("\n"))
    stagedProblems.push("the staged names differ from the folder's");
  else
    for (const n of stagedList.files)
      if (sha(fs.readFileSync(path.join(staged, n))) !== manifest.get(n))
        stagedProblems.push(`${n}: staged hash`);
  record(
    "the staged package carries exactly the fonts and licences, byte for byte as the manifest says",
    stagedProblems.length === 0,
    stagedProblems.slice(0, 5).join("; ") + " (run npm run build first)",
  );
  // The type scale.
  const bs = fs.readFileSync(
    path.join(root, "src", "source", "ui", "BrandFonts.bs"),
    "utf-8",
  );
  const roles = {};
  for (const m of bs.matchAll(
    /^ {8}(\w+): \{ uri: "pkg:\/fonts\/([\w.-]+)", size: (\d+) \},?$/gm,
  ))
    roles[m[1]] = { file: m[2], size: Number(m[3]) };
  const names = Object.keys(roles);
  record(
    "BrandFonts.bs names 21 roles, each a bundled .ttf at 20 points or more (Fire's ten-foot floor: nothing under 10 sp)",
    names.length === 21 &&
      names.every(
        (n) =>
          /\.ttf$/.test(roles[n].file) &&
          manifest.has(roles[n].file) &&
          roles[n].size >= 20,
      ),
    JSON.stringify(roles),
  );
  // Fire's DESIGN.md typography: the Roku size is the sp at 2x, the face is the family and weight.
  const design = fs.readFileSync(
    path.join(root, "..", "stationbreaktv", "DESIGN.md"),
    "utf-8",
  );
  const fireType = {};
  for (const m of design.matchAll(
    /^ {2}([\w-]+):\n {4}fontFamily: "([^"]+)"\n(?: {4}fontSize: "(\d+)sp"\n)? {4}fontWeight: (\d+)/gm,
  ))
    fireType[m[1]] = {
      family: m[2],
      sp: m[3] ? Number(m[3]) : 0,
      weight: m[4],
    };
  const weightName = {
    400: "Regular",
    500: "Medium",
    600: "SemiBold",
    700: "Bold",
  };
  const faceOf = (family, weight) =>
    family === "Space Mono"
      ? "SpaceMono-Bold.ttf"
      : family === "Ranchers"
        ? "Ranchers-Regular.ttf"
        : `Manrope-${weightName[weight]}.ttf`;
  const scale = {
    title: "headline",
    body: "sheet-body",
    caption: "sheet-caption",
    itemTitle: "title",
    detail: "body",
    label: "label",
    flag: "flag",
    wordmark: "name",
  };
  const off = [];
  for (const [role, key] of Object.entries(scale)) {
    const f = fireType[key];
    if (!f || !roles[role]) {
      off.push(`${role}: missing`);
      continue;
    }
    if (roles[role].file !== faceOf(f.family, f.weight))
      off.push(`${role}: face ${roles[role].file}`);
    if (f.sp > 0 && roles[role].size !== f.sp * 2)
      off.push(`${role}: size ${roles[role].size} vs ${f.sp * 2}`);
  }
  record(
    "the roles that DESIGN.md's typography names have its face and its size at 2x (headline, sheet body and caption, title, body, label, flag, name)",
    off.length === 0 && Object.keys(fireType).length >= 8,
    off.join("; "),
  );
  // Components: only these fonts, only these sizes.
  const componentDir = path.join(root, "src", "components");
  const allowed = new Set(
    names.map((n) => `${roles[n].file}|${roles[n].size}`),
  );
  // A set component writes a role of SetFonts.bs, the set's own table.
  const setBs = fs.readFileSync(
    path.join(root, "src", "source", "ui", "SetFonts.bs"),
    "utf-8",
  );
  for (const m of setBs.matchAll(/uri: "pkg:\/fonts\/([\w.-]+)", size: (\d+)/g))
    allowed.add(`${m[1]}|${m[2]}`);
  const stray = [];
  const asked = [];
  let fontNodes = 0;
  for (const name of fs.readdirSync(componentDir).sort()) {
    const text = fs.readFileSync(path.join(componentDir, name), "utf-8");
    if (/SystemFont/.test(text)) stray.push(`${name}: a system font`);
    for (const m of text.matchAll(/<Font\b([^>]*)\/>/g)) {
      fontNodes++;
      const uri = /\buri="pkg:\/fonts\/([^"]+)"/.exec(m[1]);
      const size = /\bsize="(\d+)"/.exec(m[1]);
      if (
        !/\brole="font"/.test(m[1]) ||
        !uri ||
        !size ||
        !allowed.has(`${uri[1]}|${size[1]}`)
      )
        stray.push(`${name}: ${m[0]}`);
    }
    if (name.endsWith(".bs")) {
      for (const line of text.split("\n")) {
        if (/newLabel\(/.test(line) && !/^\s*function /.test(line))
          for (const m of line.matchAll(
            /, "(\w+)", (?:BrandColor\("\w+", m\.theme\)|Brand\w+\(\)|\w+)\)/g,
          ))
            asked.push([name, m[1]]);
        const set = /^\s*(?:title|line)Font = "(\w+)"/.exec(line);
        if (set) asked.push([name, set[1]]);
      }
    }
  }
  for (const [name, role] of asked)
    if (!roles[role]) stray.push(`${name}: role ${role}`);
  record(
    'every component font is a <Font role="font"> child or a BrandFontNode of a role of BrandFonts.bs: no system font, no file or size outside that table and SetFonts.bs',
    stray.length === 0 && fontNodes >= 40 && asked.length >= 12,
    `${fontNodes} Font nodes, ${asked.length} role requests; ${stray.slice(0, 6).join("; ")}`,
  );
});

const sectionWeights = {
  "4zf9 planner first choice": 168,
  "4zf8 selection": 347,
  "4zf7 curation": 73,
  "4zf6 fit score": 8,
  "4zf5 titles": 23,
  "4zf4 seasons": 1,
  "4zf3b brand colours": 1,
  "4zf3 viewer settings": 1,
  "2 CoreVersion": 1,
  "3 primitives vectors": 7,
  "4 strict json": 76,
  "4b strict json bytes": 3,
  "4c rules vocabulary": 1,
  "4s library choice rules": 2,
  "4sf family lock": 1,
  "4sg family pad": 1,
  "4t library picker model": 5,
  "4u library router": 3,
  "4w sync screen": 1,
  "4v sync policy": 1,
  "4vb snapshot delta": 1,
  "4vc refresh task wiring": 1,
  "4z gap fill": 5,
  "4za lineup repair": 3,
  "4zc stand-in pick": 8,
  "4zc2 stand-in pool": 27,
  "4n9b rating tables data": 1,
  "4n9c rating tables": 7,
  "4n9d rating map": 73,
  "4n9e rating tiers": 17,
  "4n6c explicit pool": 270,
  "4n6b channel bounds": 18,
  "4zc4 stand-in run": 1,
  "4zc5 stand-in scene hooks": 1,
  "4zc3 stand-in task declarations": 1,
  "4zb exit trace": 1,
  "4x sync refresh": 2,
  "4y sync now": 1,
  "4d name fold": 3,
  "4ex extras filter": 1,
  "7h3 no client certificates": 1,
  "4d2 studio fold 2": 5,
  "4e rules fields": 1,
  "4f rules timing": 6,
  "4g rules sources": 11,
  "4h rules filters": 6,
  "4i rules ordering": 4,
  "4j rules decode": 27,
  "4k rules reader examples": 21,
  "4l rules reader": 58,
  "4m pool vectors": 218,
  "4m2 studio fold 2 format": 89,
  "4m3 studio fold 2 matching": 13,
  "4n epoch pool": 4,
  "4n2 kid hold and grown-up hold": 232,
  "4n3 lineup leaves, recipe and theme": 9,
  "4n4 starter catalog": 491,
  "4n5 rules writer": 27,
  "4n6 lineup model, kid status and leftovers": 51,
  "4n7 recipe resolver": 323,
  "4n8 recipe resolver, themed recipes": 149,
  "4o2 best fit": 22,
  "4o key order vectors": 46,
  "4p lineup vectors": 146,
  "4q day timing": 47,
  "4r lineup from snapshot": 1900,
  "4r3 lineup from snapshot, leftovers and curation": 1900,
  "5 rating vectors": 4,
  "7a jellyfin address": 2,
  "7b jellyfin auth header": 1,
  "7c jellyfin errors": 1,
  "7d jellyfin requests and stream urls": 5,
  "9v pause and seek arithmetic": 1,
  "9w pause and seek on a live channel": 1,
  "4r2 viewer channel choices": 1,
  "4n8 lineup edits": 176,
  "4n10 channel draft": 15,
  "4n11 draft rules": 109,
  "4n12 catalog picker": 5,
  "4n14 custom channel store": 74,
  "4n15 draft preview": 140,
  "4n16 builder model": 20,
  "4n17 builder flow": 165,
  "4n9 channels model": 1116,
  "9r playback reporting watch ledger": 1,
  "9s playback reporting worker": 1,
  "4ze paused place": 4,
  "4zd last channel": 1,
  "4zk kept library": 3,
  "7w instant resume": 1,
  "7x kept tune": 1,
  "4zl stan screens": 1,
  "4zl16 font node": 1,
  "4zl17 task shells": 1,
  "4zl18 main scene beacons": 1,
  "4zm signed in copy": 1,
  "4zm2 quick connect copy": 1,
  "4zn server found copy": 1,
  "4zf exit request": 1,
  "4zf2 welcome copy": 1,
  "4zg info panel": 1,
  "4zh channel marks": 2,
  "4zi item details reduce": 1,
  "4zj mark assets": 1,
  "9t playback reporting pause and lifecycle": 2,
  "9u playback reporting visit": 1,
  "7d2 jellyfin playback reporting calls": 1,
  "7e jellyfin sign-in, probe and library parsers": 2,
  "7f jellyfin item, series and playback parsers": 39,
  "7g jellyfin answers into the pool": 5,
  "7h jellyfin transport plan": 2,
  "7h2 transport failure reason": 1,
  "7i2 sign-in details line": 1,
  "7i jellyfin session and sign-in": 3,
  "7n registry budget": 53,
  "7j jellyfin debug sign-in": 2,
  "7s sign-in password gate": 4,
  "4zl2 setup stan art": 1,
  "4zl3 library pick stan": 1,
  "4zl4 empty lineup screen": 1,
  "4zl5 library row": 1,
  "4zl6 stan host wake": 1,
  "4zl7 setup stan hides": 1,
  "4zl8 library cheer": 1,
  "4zl9 library pick step": 1,
  "4zl10 stand-by clock": 1,
  "4zl20 guide panel fetch": 1,
  "4zl19 snow least time": 1,
  "4zl11 server unreachable": 1,
  "4zl14 opening": 1,
  "4zl13 first sync cheer": 1,
  "4zl12 change server": 1,
  "4zl15 switch user": 1,
  "7m jellyfin quick connect flow": 1,
  "7k debug sign-in is off by default": 1,
  "7l jellyfin snapshot fetch": 206,
  "6 demo lineup": 1,
  "6b guide model": 2,
  "6c playback": 3,
  "6d result gate": 1,
  "6k deep link": 1,
  "6v first channel": 1,
  "6w held key": 1,
  "6m playback subtitles": 1,
  "6n playback info": 2,
  "6o playback info wiring": 1,
  "6p subtitle chip": 1,
  "6e boxed values": 1,
  "6f boxed type names": 1,
  "6g reserved names": 2,
  "6h log lines": 1,
  "6i manifest art": 1,
  "6r channel marks assets": 1,
  "6j launch beacons": 1,
  "6l sign-out notify": 1,
  "6q component script closure": 1,
  "6s brand colours": 1,
  "6u deploy file list": 1,
  "6t brand fonts": 1,
  "4zf3c set look": 1,
  "6x set art": 1,
  "4zf3d set parts": 1,
};
const defaultShardTotal = 4;

function shardPlan(total) {
  const names = Object.keys(sectionWeights);
  const order = [...names].sort(
    (a, b) =>
      sectionWeights[b] - sectionWeights[a] ||
      names.indexOf(a) - names.indexOf(b),
  );
  const shards = Array.from({ length: total }, () => ({
    weight: 0,
    names: [],
  }));
  for (const name of order) {
    let lightest = shards[0];
    for (const shard of shards)
      if (shard.weight < lightest.weight) lightest = shard;
    lightest.weight += sectionWeights[name];
    lightest.names.push(name);
  }
  // Run each shard's sections in the original order.
  for (const shard of shards)
    shard.names.sort((a, b) => names.indexOf(a) - names.indexOf(b));
  return shards;
}

// Every section the runner knows must be in exactly one shard of the plan, and nothing else may be.
function checkPlan(total) {
  const problems = [];
  const known = sections.map((s) => s.name);
  for (const name of known)
    if (known.filter((n) => n === name).length > 1)
      problems.push(`section "${name}" is registered twice`);
  for (const name of known)
    if (!(name in sectionWeights))
      problems.push(`section "${name}" has no entry in sectionWeights`);
  for (const name of Object.keys(sectionWeights))
    if (!known.includes(name))
      problems.push(`sectionWeights names "${name}", which is not a section`);
  const shards = shardPlan(total);
  for (const name of known) {
    const where = shards.filter((s) => s.names.includes(name)).length;
    if (where !== 1)
      problems.push(`section "${name}" is in ${where} shards, not 1`);
  }
  shards.forEach((shard, i) => {
    if (shard.names.length === 0) problems.push(`shard ${i} has no sections`);
  });
  return { problems, shards };
}

function parseCount(name, value) {
  if (!/^\d+$/.test(value ?? "")) {
    console.error(`${name} must be a non-negative integer, got "${value}"`);
    process.exit(2);
  }
  return Number(value);
}

const shardIndexSet = process.env.SB_SHARD_INDEX !== undefined;
const shardTotalSet = process.env.SB_SHARD_TOTAL !== undefined;
if (shardIndexSet !== shardTotalSet && process.env.SB_SHARD_PLAN !== "1") {
  console.error("SB_SHARD_INDEX and SB_SHARD_TOTAL must be set together");
  process.exit(2);
}
const shardTotal = shardTotalSet
  ? parseCount("SB_SHARD_TOTAL", process.env.SB_SHARD_TOTAL)
  : defaultShardTotal;
const shardIndex = shardIndexSet
  ? parseCount("SB_SHARD_INDEX", process.env.SB_SHARD_INDEX)
  : undefined;
if (shardTotal < 1 || (shardIndex !== undefined && shardIndex >= shardTotal)) {
  console.error(
    `SB_SHARD_INDEX ${shardIndex} is outside 0..${shardTotal - 1} (SB_SHARD_TOTAL ${shardTotal})`,
  );
  process.exit(2);
}

if (process.env.SB_SHARD_PLAN === "1") {
  const { problems, shards } = checkPlan(shardTotal);
  shards.forEach((shard, i) => {
    console.log(`shard ${i}/${shardTotal}: weight ${shard.weight} s`);
    for (const name of shard.names)
      console.log(`  ${String(sectionWeights[name]).padStart(4)} s  ${name}`);
  });
  for (const problem of problems) console.log(`PLAN FAIL ${problem}`);
  console.log(
    problems.length === 0
      ? `plan ok: ${sections.length} sections, each in exactly one of ${shardTotal} shards`
      : `${problems.length} plan problems`,
  );
  process.exit(problems.length === 0 ? 0 : 1);
}

let selected = sections;
if (shardIndex !== undefined) {
  const { problems, shards } = checkPlan(shardTotal);
  for (const problem of problems) record(`shard plan: ${problem}`, false, "");
  // A section this shard is assigned but the runner does not have is a failure, not a skip.
  for (const name of shards[shardIndex].names)
    if (!sections.some((s) => s.name === name))
      record(`shard ${shardIndex}: assigned section ${name}`, false, "missing");
  selected = sections.filter((s) => shards[shardIndex].names.includes(s.name));
  console.log(
    `shard ${shardIndex}/${shardTotal}: ${selected.length} sections: ${selected.map((s) => s.name).join(", ")}`,
  );
}

// SB_ONLY (a local convenience, never set in CI): run only the sections whose name starts with one of its comma-separated prefixes.
if (process.env.SB_ONLY) {
  const prefixes = process.env.SB_ONLY.split(",");
  selected = selected.filter((s) => prefixes.some((p) => s.name.startsWith(p)));
}

// 1. Compile src/ to out/ (in every shard).
execSync("npx bsc", { cwd: root, stdio: "inherit" });

for (const { name, run } of selected) {
  const started = Date.now();
  run();
  console.log(
    `     section ${name}: ${((Date.now() - started) / 1000).toFixed(1)} s`,
  );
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
