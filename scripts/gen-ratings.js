// Generates the non-US rating systems' data (engine catch-up, slice 1a) from the reference's AndroidTvRatingSystems.kt at REFERENCE_COMMIT_NEXT.
//
//   node scripts/gen-ratings.js           writes src/source/core/RatingTablesData.bs (committed)
//   node scripts/gen-ratings.js --check   exits non-zero when the committed file differs from a fresh generation
//
// WHY GENERATED. The table is about 500 (country, spelling) entries of the Android TV ratings XML; a hand port can mistype one and nobody would see.
// This reads the Kotlin and writes the data, so a change to the reference shows as a diff, and the test runner fails when the committed file is not what
// a fresh generation gives. It is deterministic. What the Kotlin DOES with the data (CountryRatingTables, BoardRatings) is ported by hand.
//
// WHAT IT READS: only `system(listOf("XX", ...), rating(<int>, "name", ...), ...)` calls inside `val SYSTEMS`, comments, and nothing else.
// Anything else throws "reference changed: ...". A string with a backslash or a `$` is refused. Every text in the output goes through bs().
const fs = require("fs");
const path = require("path");
const { bs, whole } = require("./gen-vectors");
const { nextCommit, showNext, blobIdNext } = require("./reference-next");

const root = path.resolve(__dirname, "..");
const source =
  "core/engine/src/commonMain/kotlin/tv/stationbreak/core/engine/AndroidTvRatingSystems.kt";
const output = path.join(root, "src", "source", "core", "RatingTablesData.bs");

function fail(why) {
  throw new Error(`reference changed: ${why}`);
}

// Tokens: identifiers, integers, strings, ( ) , and nothing else once comments are dropped.
function tokens(text) {
  const out = [];
  let i = 0;
  while (i < text.length) {
    const c = text[i];
    if (/\s/.test(c)) i++;
    else if (c === "/" && text[i + 1] === "/") {
      while (i < text.length && text[i] !== "\n") i++;
    } else if (c === '"') {
      const end = text.indexOf('"', i + 1);
      const s = end < 0 ? "" : text.slice(i + 1, end);
      if (end < 0 || s.includes("\\") || s.includes("$"))
        fail("an unreadable string");
      out.push({ kind: "str", value: s });
      i = end + 1;
    } else if ("(),".includes(c)) {
      out.push({ kind: c });
      i++;
    } else {
      const m = /^(?:[A-Za-z_][A-Za-z0-9_]*|\d+)/.exec(text.slice(i));
      if (m === null) fail(`unexpected ${c}`);
      out.push({
        kind: /^\d/.test(m[0]) ? "int" : "id",
        value: /^\d/.test(m[0]) ? Number(m[0]) : m[0],
      });
      i += m[0].length;
    }
  }
  return out;
}

// The token at `i`, or a "reference changed" error when the tokens have run out (never a TypeError).
function tokenAt(t, i) {
  if (i >= t.length) fail("the text ended inside a call");
  return t[i];
}

// A call `name(arg, arg, ...)`: { name, args } with args strings, integers or calls. An argument is followed by `,` or `)` and nothing else.
function parseCall(t, at) {
  if (tokenAt(t, at).kind !== "id" || tokenAt(t, at + 1).kind !== "(")
    fail("a call was expected");
  const call = { name: t[at].value, args: [] };
  let i = at + 2;
  while (tokenAt(t, i).kind !== ")") {
    if (t[i].kind === "str" || t[i].kind === "int") {
      call.args.push(t[i].value);
      i++;
    } else {
      const sub = parseCall(t, i);
      call.args.push(sub.call);
      i = sub.next;
    }
    const after = tokenAt(t, i).kind;
    if (after === ",") i++;
    else if (after !== ")") fail("an argument is not followed by , or )");
  }
  return { call, next: i + 1 };
}

// The text with its comments and strings taken out, for counting calls.
function withoutCommentsAndStrings(text) {
  return text
    .replace(/\/\*[\s\S]*?\*\//g, "")
    .replace(/\/\/[^\n]*/g, "")
    .replace(/"[^"\n]*"/g, '""');
}

// Every `system(` and `rating(` of the WHOLE file must be one the SYSTEMS list read, plus the definition of each helper: a second list elsewhere in the file (a `val MORE = listOf(system(...))` joined
// into the tables) would otherwise be dropped silently with the counts still passing.
function requireWholeFile(text, systems) {
  const bare = withoutCommentsAndStrings(text);
  const callsOf = (name) =>
    (bare.match(new RegExp(`\\b${name}\\(`, "g")) ?? []).length;
  const ratings = systems.reduce((n, s) => n + s.ratings.length, 0);
  if (callsOf("system") !== systems.length + 1)
    fail(
      `the file has ${callsOf("system")} system( where ${systems.length + 1} were read (the list and the definition)`,
    );
  if (callsOf("rating") !== ratings + 1)
    fail(
      `the file has ${callsOf("rating")} rating( where ${ratings + 1} were read (the list and the definition)`,
    );
}

// The blob of AndroidTvRatingSystems.kt this generator was written against. A different blob means the file changed: read the change, port it, then update this pin.
const EXPECTED_BLOB = "1a9956defcfb9152040c50b7cae1a892488143f9";

function requireBlob(actual) {
  if (actual !== EXPECTED_BLOB)
    fail(
      `${source} is blob ${actual}, not ${EXPECTED_BLOB}: read the change, port it, then update the pin`,
    );
}

function readSystems(text, wholeFile = false) {
  const from = text.indexOf("val SYSTEMS");
  const to = text.indexOf("private fun system(", from);
  if (from < 0 || to < 0) fail("SYSTEMS not found");
  const open = text.indexOf("listOf(", from);
  if (open < 0 || open > to) fail("SYSTEMS listOf not found");
  // Nothing may sit between `val SYSTEMS` and `listOf(` (a `EXTRA + listOf(` would drop EXTRA), and nothing after the call up to the next declaration.
  if (!/^val SYSTEMS(\s*:\s*List<\w+>)?\s*=\s*$/.test(text.slice(from, open)))
    fail("SYSTEMS is not a plain listOf");
  const t = tokens(text.slice(open, to));
  const parsed = parseCall(t, 0);
  if (parsed.next !== t.length) fail("text after the SYSTEMS list");
  const outer = parsed.call;
  if (outer.name !== "listOf") fail("SYSTEMS is not a listOf");
  const systems = [];
  for (const sys of outer.args) {
    if (typeof sys !== "object" || sys.name !== "system") fail("not a system");
    const [countries, ...ratings] = sys.args;
    if (
      typeof countries !== "object" ||
      countries.name !== "listOf" ||
      countries.args.length === 0 ||
      !countries.args.every(
        (a) => typeof a === "string" && /^[A-Z]{2}$/.test(a),
      )
    )
      fail("a system's countries");
    const rows = ratings.map((r) => {
      if (typeof r !== "object" || r.name !== "rating") fail("not a rating");
      const [hint, ...names] = r.args;
      if (
        !Number.isInteger(hint) ||
        hint < 0 ||
        hint > 99 ||
        names.length === 0 ||
        !names.every((n) => typeof n === "string" && n.length > 0)
      )
        fail("a rating's hint or names");
      return { hint, names };
    });
    if (rows.length === 0) fail("a system with no ratings");
    systems.push({ countries: countries.args, ratings: rows });
  }
  if (wholeFile) requireWholeFile(text, systems);
  return systems;
}

// The table the reference has today: 14 systems, 508 (country, spelling) entries. A reference that has more or fewer is a change to read and port, not to take on trust.
const EXPECTED_SYSTEMS = 14;
const EXPECTED_ENTRIES = 508;

function entryCount(systems) {
  let n = 0;
  for (const s of systems)
    for (const r of s.ratings) n += r.names.length * s.countries.length;
  return n;
}

// A table of other size than the reference has today is refused.
function requireExpected(systems) {
  if (
    systems.length !== EXPECTED_SYSTEMS ||
    entryCount(systems) !== EXPECTED_ENTRIES
  )
    fail(
      `${systems.length} systems and ${entryCount(systems)} entries, not ${EXPECTED_SYSTEMS} and ${EXPECTED_ENTRIES}`,
    );
}

function generate() {
  requireBlob(blobIdNext(source));
  const systems = readSystems(showNext(source), true);
  requireExpected(systems);
  const lines = [];
  lines.push("' SPDX-License-Identifier: Apache-2.0");
  lines.push(
    "' GENERATED by scripts/gen-ratings.js from the reference's AndroidTvRatingSystems.kt. Do not edit by hand: change the reference, then run",
  );
  lines.push(
    "' `node scripts/gen-ratings.js`. scripts/test-runner.js fails when this file is not what a fresh generation gives.",
  );
  lines.push(`' Reference commit: ${nextCommit()} (REFERENCE_COMMIT_NEXT)`);
  lines.push("'");
  lines.push(
    "' Copyright (C) 2015 The Android Open Source Project. Licensed under the Apache License, Version 2.0 (LICENSES/Apache-2.0.txt, see NOTICE).",
  );
  lines.push(
    "' Source: https://android.googlesource.com/platform/packages/apps/TV/+/4e256ebdeb1333af4f2b9832d61078965e4a672f/ratings/",
  );
  lines.push(
    "' (res/xml/tv_content_rating_systems.xml, blob 361393f5728921ff08c73b0e65224b70a478fba8, and res/values/rating_system_strings.xml, blob",
  );
  lines.push(
    "' 9922cb1cd6652de5205ec7eab4a4007891a6024e). Derived: fixed rating table. Names upper-cased, the rating ID's suffix added as a second spelling,",
  );
  lines.push(
    "' the US systems, the sub-ratings and the duplicate DTMB block left out (the reference's own derivation).",
  );
  lines.push("'");
  lines.push(
    "' The non-US rating systems of the Android TV ratings XML (#987), as the XML has them: per system its ISO 3166 country codes, and per rating its",
  );
  lines.push(
    "' `contentAgeHint` and its spellings. Data only: CountryRatingTables.bs turns the hints into ladder levels and holds StationBreak's overrides. A rating",
  );
  lines.push(
    "' the XML does not have is not here. A system is { countries: [codes], ratings: [[ageHint, [spellings]]] }.",
  );
  lines.push("");
  lines.push("function RatingTablesSystems() as object");
  lines.push("    return [");
  systems.forEach((s, i) => {
    const countries = s.countries.map(bs).join(", ");
    const ratings = s.ratings
      .map((r) => `[${whole(r.hint)}, [${r.names.map(bs).join(", ")}]]`)
      .join(", ");
    lines.push(
      `        { countries: [${countries}], ratings: [${ratings}] }${i < systems.length - 1 ? "," : ""}`,
    );
  });
  lines.push("    ]");
  lines.push("end function");
  lines.push("");
  return lines.join("\n");
}

// The rating rows of the reference's vector files kid-hold-6 to 15 at REFERENCE_COMMIT_NEXT, as BrightScript for the tests (written under out/, never committed). Each file is a delta on the one
// before: where two files give a row for the same rating, the LATER file's answer is the reference's (the earlier row is "superseded", as the files' descriptions say). `ratingMap` rows are
// { rating, level } (level -1 for null), `explicitRating` rows { rating, explicit }; a null rating is invalid.
// The hand-ported Kotlin files the rating map and the tiers are read from, pinned by blob id like the data file: a change to one needs a human look, then the port, then the pin.
const HAND_PORTED = {
  "KidHold.kt": "fb7baf6169bcb681ff8444142f0598316227a991",
  "RatingMap.kt": "2e3f355c07b47a73c9dd698947de1606d4424504",
  "ExplicitLabels.kt": "a60e1a95a7e2a5850643224d6749ea8de1835d11",
  "NoiseTidy.kt": "418c3ed072192f653faff26c5ec402f8af710aea",
  "CountryRatingTables.kt": "3572beac890b9f808793929407f5a7f4fea4a5e4",
  "BoardRatings.kt": "d5cf50cd7cad72c4fa362ddfad6a15c2563408c1",
  "RatingTier.kt": "2c7e22771e4e31b9cbb4c5584b2b16376de70b8e",
  "GrownUpHold.kt": "3e72bcf28e40fd1f8de90531d29fbb0a97f4c591",
  "AnimatedFamilySignal.kt": "8bef148c21a710365d42a92f0c805dc06c175cc4",
};
function requireHandPorted() {
  const dir = "core/engine/src/commonMain/kotlin/tv/stationbreak/core/engine/";
  for (const [name, expected] of Object.entries(HAND_PORTED)) {
    const actual = blobIdNext(dir + name);
    if (actual !== expected)
      fail(
        `${dir + name} is blob ${actual}, not ${expected}: read the change, port it, then update the pin`,
      );
  }
}

// A vector row must be what the tests assume: a rating that is text or null, a level that is null or a whole 0 to 7, an explicit flag that is a boolean.
function requireRow(row, kind, file) {
  const where = `kid-hold-${file} ${kind} row ${JSON.stringify(row)}`;
  if (row === null || typeof row !== "object")
    fail(`${where} is not an object`);
  if (row.rating !== null && typeof row.rating !== "string")
    fail(`${where}: rating is not a string or null`);
  if (kind === "ratingMap") {
    const l = row.level;
    if (l !== null && !(Number.isInteger(l) && l >= 0 && l <= 7))
      fail(`${where}: level is not null or an integer 0 to 7`);
  } else if (typeof row.explicit !== "boolean") {
    fail(`${where}: explicit is not a boolean`);
  }
}

function generateRatingRows() {
  requireHandPorted();
  const maps = new Map();
  const explicits = new Map();
  for (let n = 6; n <= 15; n++) {
    const file = JSON.parse(
      showNext(`docs/rules-format/vectors/kid-hold-${n}.json`),
    );
    // `from` is the file whose row won, so a test can tell an earlier file's row from a later one's.
    for (const row of file.ratingMap ?? []) {
      requireRow(row, "ratingMap", n);
      maps.set(row.rating, { ...row, from: n });
    }
    for (const row of file.explicitRating ?? []) {
      requireRow(row, "explicitRating", n);
      explicits.set(row.rating, row);
    }
  }
  const text = (v) => (v === null ? "invalid" : bs(v));
  const out = [];
  out.push(
    "' GENERATED at test time by scripts/gen-ratings.js (generateRatingRows) from the reference's kid-hold-6 to 15 vector files at REFERENCE_COMMIT_NEXT. Never committed.",
  );
  out.push("function RefRatingMapRows() as object");
  out.push("    return [");
  const m = [...maps.values()];
  m.forEach((row, i) => {
    const level = row.level === null ? -1 : whole(row.level);
    out.push(
      `        { rating: ${text(row.rating)}, level: ${level}, from: ${row.from} }${i < m.length - 1 ? "," : ""}`,
    );
  });
  out.push("    ]");
  out.push("end function");
  out.push("function RefRatingExplicitRows() as object");
  out.push("    return [");
  const e = [...explicits.values()];
  e.forEach((row, i) => {
    out.push(
      `        { rating: ${text(row.rating)}, explicit: ${row.explicit ? "true" : "false"} }${i < e.length - 1 ? "," : ""}`,
    );
  });
  out.push("    ]");
  out.push("end function");
  out.push("");
  return { text: out.join("\n"), maps: m.length, explicits: e.length };
}

// A vector row as a BrightScript literal. Keys are the vector files' own field names.
function literal(v) {
  if (v === null || v === undefined) return "invalid";
  if (typeof v === "string") return bs(v);
  if (typeof v === "boolean") return String(v);
  if (Array.isArray(v)) return `[${v.map(literal).join(", ")}]`;
  if (typeof v !== "object")
    throw new Error("reference changed: a number in a tier row");
  const pairs = Object.entries(v).map(([k, x]) => {
    if (!/^[A-Za-z]+$/.test(k))
      throw new Error("reference changed: a tier row key");
    return `${k}: ${literal(x)}`;
  });
  return `{ ${pairs.join(", ")} }`;
}

// The `tier`, `noMetadata`, `tierLimit`, `passesKidCeiling` and `customCeiling` rows of the kid-hold-6 to 15 vector files at REFERENCE_COMMIT_NEXT.
function generateTierRows() {
  requireHandPorted();
  const rows = {
    tier: [],
    noMetadata: [],
    tierLimit: [],
    passesKidCeiling: [],
    customCeiling: [],
  };
  for (let n = 6; n <= 15; n++) {
    const file = JSON.parse(
      showNext(`docs/rules-format/vectors/kid-hold-${n}.json`),
    );
    for (const key of Object.keys(rows))
      for (const row of file[key] ?? [])
        rows[key].push({ ...row, from: String(n) });
  }
  const out = [
    "' GENERATED at test time by scripts/gen-ratings.js (generateTierRows) from the reference's vector files. Never committed.",
  ];
  for (const [name, list] of [
    ["RefTierRows", rows.tier],
    ["RefNoMetadataRows", rows.noMetadata],
    ["RefTierLimitRows", rows.tierLimit],
    ["RefKidCeilingRows", rows.passesKidCeiling],
    ["RefCustomCeilingRows", rows.customCeiling],
  ]) {
    out.push(`function ${name}() as object`, "    out = []");
    for (const row of list) out.push(`    out.push(${literal(row)})`);
    out.push("    return out", "end function");
  }
  out.push("");
  return {
    text: out.join("\n"),
    tier: rows.tier.length,
    noMetadata: rows.noMetadata.length,
    tierLimit: rows.tierLimit.length,
    passesKidCeiling: rows.passesKidCeiling.length,
    customCeiling: rows.customCeiling.length,
  };
}

function checkRatingTablesData() {
  const fresh = generate();
  const have = fs.existsSync(output) ? fs.readFileSync(output, "utf-8") : "";
  return { ok: fresh === have, fresh };
}

if (require.main === module) {
  if (process.argv.includes("--check")) {
    const { ok } = checkRatingTablesData();
    if (!ok) {
      console.error(
        "src/source/core/RatingTablesData.bs differs from node scripts/gen-ratings.js",
      );
      process.exit(1);
    }
  } else {
    fs.writeFileSync(output, generate());
  }
}

module.exports = {
  generate,
  readSystems,
  checkRatingTablesData,
  generateRatingRows,
  generateTierRows,
  entryCount,
  requireExpected,
  requireBlob,
};
