// Generates the starter catalog's data (issue #7, slice 3) from the reference's Kotlin, and reads the reference's frozen
// manifests and catalog 2 for the tests.
//
//   node scripts/gen-catalog.js           writes src/source/core/CatalogData.bs (committed)
//   node scripts/gen-catalog.js --check   exits non-zero when the committed file differs from a fresh generation
//
// WHY GENERATED. The catalog is 95 recipes and about 1,100 lines of Kotlin whose every string is a persistence identifier or
// a matching rule. A hand port has to be retyped line by line; this reads the Kotlin and writes the data, so a typo cannot
// happen and a change to the reference shows as a diff in the generated file. It is deterministic (no clock, no environment,
// the same bytes on every run) and tests/catalog.test.brs, through scripts/test-runner.js, asserts that the committed file is
// exactly what a fresh generation from the reference at REFERENCE_COMMIT gives. What the Kotlin DOES (the `recipe()` helper's
// exclusions, the checked constructors) is not generated: it is ported by hand in StarterCatalog.bs, and
// requireText() below fails the run if the Kotlin function it ports has changed.
//
// WHAT IT READS. A deliberately small subset of Kotlin: string and integer literals, `+`, calls with positional and named
// arguments, `Enum.Entry`, names of earlier declarations, and `TMDB_GENRES.filter { it !in setOf(...) }`. Anything else
// throws "reference changed: ...", so a reference that moved fails loudly instead of generating a wrong catalog. A string with
// a backslash or a `$` is refused. Every text in the output goes through bs() (gen-vectors.js).
const fs = require("fs");
const path = require("path");
const { execFileSync } = require("child_process");
const { bs, whole, kotlinStrings } = require("./gen-vectors");

const root = path.resolve(__dirname, "..");
const referenceDir = path.resolve(root, "..", "stationbreaktv");
const lineupDir = path.join(
  referenceDir,
  "core",
  "engine",
  "src",
  "commonMain",
  "kotlin",
  "tv",
  "stationbreak",
  "core",
  "engine",
  "lineup",
);
const lineupTestDir = path.join(
  referenceDir,
  "core",
  "engine",
  "src",
  "commonTest",
  "kotlin",
  "tv",
  "stationbreak",
  "core",
  "engine",
  "lineup",
);
const dataFile = path.join(root, "src", "source", "core", "CatalogData.bs");

function fail(what) {
  throw new Error(`reference changed: ${what}`);
}

// --- reading the reference ------------------------------------------------------------------------------------------------

// The reference must be at REFERENCE_COMMIT: the committed data is pinned to it. scripts/reference.sh puts it there.
function referenceCommit() {
  const pinned = fs
    .readFileSync(path.join(root, "REFERENCE_COMMIT"), "utf-8")
    .trim();
  const head = execFileSync("git", ["-C", referenceDir, "rev-parse", "HEAD"], {
    encoding: "utf-8",
  }).trim();
  if (!/^[0-9a-f]{7,40}$/.test(pinned) || !head.startsWith(pinned))
    throw new Error(
      `the reference is at ${head}, not at REFERENCE_COMMIT ${pinned}: run scripts/reference.sh`,
    );
  return pinned;
}

function read(dir, name) {
  return fs.readFileSync(path.join(dir, name), "utf-8");
}

// --- tokens ---------------------------------------------------------------------------------------------------------------

function tokenize(source) {
  const tokens = [];
  let i = 0;
  while (i < source.length) {
    const c = source[i];
    if (/\s/.test(c)) {
      i++;
    } else if (source.startsWith("//", i)) {
      const end = source.indexOf("\n", i);
      i = end < 0 ? source.length : end;
    } else if (source.startsWith("/*", i)) {
      const end = source.indexOf("*/", i + 2);
      if (end < 0) fail("an unterminated comment");
      i = end + 2;
    } else if (c === '"') {
      const end = source.indexOf('"', i + 1);
      if (end < 0) fail("an unterminated string");
      const text = source.slice(i + 1, end);
      if (text.includes("\\") || text.includes("$") || text.includes("\n"))
        fail(`an escape or template in the string "${text}"`);
      tokens.push({ type: "string", value: text });
      i = end + 1;
    } else if (/[0-9]/.test(c)) {
      const m = /^[0-9][0-9_]*/.exec(source.slice(i));
      tokens.push({ type: "int", value: Number(m[0].replace(/_/g, "")) });
      i += m[0].length;
    } else if (/[A-Za-z_]/.test(c)) {
      const m = /^[A-Za-z_][A-Za-z0-9_]*/.exec(source.slice(i));
      tokens.push({ type: "name", value: m[0] });
      i += m[0].length;
    } else {
      tokens.push({ type: "punct", value: c });
      i++;
    }
  }
  return tokens;
}

// --- a parser that evaluates --------------------------------------------------------------------------------------------

class Reader {
  // `env` maps a name to a value; `functions` maps a name to (positional, named) => value.
  constructor(tokens, env, functions, genres) {
    this.tokens = tokens;
    this.at = 0;
    this.env = env;
    this.functions = functions;
    this.genres = genres;
  }

  peek(offset = 0) {
    return this.tokens[this.at + offset];
  }

  isPunct(value, offset = 0) {
    const t = this.peek(offset);
    return t !== undefined && t.type === "punct" && t.value === value;
  }

  take() {
    const t = this.tokens[this.at];
    if (t === undefined) fail("the source ended inside an expression");
    this.at++;
    return t;
  }

  expectPunct(value) {
    const t = this.take();
    if (t.type !== "punct" || t.value !== value)
      fail(`expected ${value} but found ${t.value}`);
  }

  expectName(value) {
    const t = this.take();
    if (t.type !== "name" || t.value !== value)
      fail(`expected ${value} but found ${t.value}`);
  }

  // Moves to the first token of the value of `val name ... =`.
  seek(name) {
    for (let i = 0; i + 1 < this.tokens.length; i++) {
      if (this.tokens[i].value === "val" && this.tokens[i + 1].value === name) {
        let j = i + 2;
        while (!this.isPunctAt(j, "=")) {
          j++;
          if (j >= this.tokens.length) fail(`no value for ${name}`);
        }
        this.at = j + 1;
        return;
      }
    }
    fail(`${name} not found`);
  }

  isPunctAt(index, value) {
    const t = this.tokens[index];
    return t !== undefined && t.type === "punct" && t.value === value;
  }

  // sum := term ('+' term)*
  expression() {
    let value = this.term();
    while (this.isPunct("+")) {
      this.take();
      const right = this.term();
      if (!Array.isArray(value) || !Array.isArray(right))
        fail("a + that is not a list join");
      value = [...value, ...right];
    }
    return value;
  }

  term() {
    const t = this.take();
    if (t.type === "string" || t.type === "int") return t.value;
    if (t.type !== "name") fail(`unexpected ${t.value}`);
    if (t.value === "true") return true;
    if (t.value === "false") return false;
    if (t.value === "null") return null;
    if (this.isPunct("(")) return this.call(t.value);
    if (this.isPunct(".")) return this.qualified(t.value);
    if (!(t.value in this.env)) fail(`unknown name ${t.value}`);
    return this.env[t.value];
  }

  // Enum.Entry, and TMDB_GENRES.filter { it !in setOf("a", "b") }.
  qualified(head) {
    this.expectPunct(".");
    const member = this.take();
    if (
      head === "Source" &&
      ["Genre", "Tag", "Studio"].includes(member.value)
    ) {
      const args = this.arguments();
      const [name] = args.positional;
      if (args.positional.length !== 1 || typeof name !== "string")
        fail(`a Source.${member.value} that is not one string`);
      return { kind: member.value.toLowerCase(), name };
    }
    if (head === "TMDB_GENRES" && member.value === "filter") {
      for (const word of ["{", "it", "!", "in", "setOf"]) {
        const t = this.take();
        if (t.value !== word)
          fail(
            `a TMDB_GENRES.filter that is not "it !in setOf": found ${t.value}`,
          );
      }
      const names = this.arguments();
      this.expectPunct("}");
      if (
        names.positional.some((n) => typeof n !== "string") ||
        names.named.size !== 0
      )
        fail("a TMDB_GENRES.filter with something but strings");
      return this.genres.filter((g) => !names.positional.includes(g));
    }
    if (
      ![
        "Band",
        "FilterKind",
        "FormatPromise",
        "OrderingMode",
        "QualifyingBar",
        "Season",
      ].includes(head)
    )
      fail(`unknown qualified name ${head}.${member.value}`);
    return { enum: head, entry: member.value };
  }

  // `(` args `)`, as { positional: [], named: Map }. A named argument is `name = expression`.
  arguments() {
    this.expectPunct("(");
    const positional = [];
    const named = new Map();
    while (!this.isPunct(")")) {
      if (
        this.peek().type === "name" &&
        this.isPunct("=", 1) &&
        !this.isPunct("=", 2)
      ) {
        const name = this.take().value;
        this.take();
        if (named.has(name)) fail(`argument ${name} twice`);
        named.set(name, this.expression());
      } else {
        if (named.size > 0) fail("a positional argument after a named one");
        positional.push(this.expression());
      }
      if (this.isPunct(",")) this.take();
      else if (!this.isPunct(")"))
        fail(`expected , or ) but found ${this.peek()?.value}`);
    }
    this.expectPunct(")");
    return { positional, named };
  }

  call(name) {
    const fn = this.functions[name];
    if (fn === undefined) fail(`unknown function ${name}`);
    const args = this.arguments();
    return fn(args.positional, args.named);
  }
}

// A named-argument helper: the value of `name`, or `fallback`; refuses an argument the function does not know.
function named(named, known) {
  for (const key of named.keys())
    if (!known.includes(key)) fail(`unknown argument ${key}`);
  return (name, fallback) => (named.has(name) ? named.get(name) : fallback);
}

function enumName(value, kind) {
  if (value === null) return null;
  if (typeof value !== "object" || value.enum !== kind) fail(`not a ${kind}`);
  return value.entry;
}

function lowerFirst(text) {
  return text[0].toLowerCase() + text.slice(1);
}

// The functions both catalog files use. Sources are { kind, name } or { kind: "yearRange", from, to }; a matcher is
// { kind: "exact"|"prefix"|"contains"|"word", name }; an anchor is { kind, matcher }.
function commonFunctions() {
  const strings = (args, what) => {
    if (args.some((a) => typeof a !== "string"))
      fail(`${what} with something but strings`);
    return args;
  };
  const matcher = (kind) => (positional, args) => {
    if (
      positional.length !== 1 ||
      args.size !== 0 ||
      typeof positional[0] !== "string"
    )
      fail(`a ${kind} matcher that is not one string`);
    return { kind, name: positional[0] };
  };
  const anchors = (kind) => (positional) =>
    positional.map((m) => {
      if (
        typeof m !== "object" ||
        !["exact", "prefix", "contains", "word"].includes(m.kind)
      )
        fail("an anchor of something that is not a matcher");
      return { kind, matcher: m };
    });
  return {
    genres: (p) =>
      strings(p, "genres").map((name) => ({ kind: "genre", name })),
    tags: (p) => strings(p, "tags").map((name) => ({ kind: "tag", name })),
    years: (p, n) => {
      const get = named(n, ["from", "to"]);
      if (
        p.length !== 0 ||
        typeof get("from") !== "number" ||
        typeof get("to") !== "number"
      )
        fail("years() that is not from = , to = ");
      return [{ kind: "yearRange", from: get("from"), to: get("to") }];
    },
    listOf: (p, n) => {
      if (n.size !== 0) fail("listOf with named arguments");
      return p;
    },
    emptyList: () => [],
    setOf: (p) => p,
    emptySet: () => [],
    collections: anchors("collection"),
    titles: anchors("title"),
    studios: anchors("studio"),
    Exact: matcher("exact"),
    Prefix: matcher("prefix"),
    Contains: matcher("contains"),
    Word: matcher("word"),
  };
}

// --- the Kotlin functions this port does by hand, checked ------------------------------------------------------------------

// The Kotlin's `recipe(...)` helper and the exclusion lists are not generated: StarterCatalog.bs (CatalogExclusionsOf) ports the
// `exclusions` rule by hand and reads the kids' genres from KidHold.bs. This fails the run when the Kotlin text is not the text
// that was ported, so a changed rule cannot slip by. Whitespace does not matter.
function requireText(source, fragments) {
  const squash = (t) => t.replace(/\s+/g, " ").trim();
  const whole = squash(source);
  for (const fragment of fragments)
    if (!whole.includes(squash(fragment)))
      fail(
        `the Kotlin text StarterCatalog.bs ports has changed: ${squash(fragment)}`,
      );
}

const KIDS_GENRES_LINE =
  "private val KIDS_GENRE_EXCLUSIONS: List<Source> = KidHold.KIDS_GENRES.map { Source.Genre(it) }";

const V3_PORTED = [
  KIDS_GENRES_LINE,
  'private val ANIME_EXCLUSIONS: List<Source> = listOf(Source.Genre("Anime"), Source.Tag("anime"))',
  `Recipe(
        key = key,
        name = name,
        personality = says,
        band = band,
        number = n,
        optIn = optIn,
        sources = sources,
        exclusions =
            when {
                band == Band.Kids || plain -> emptyList()
                animeOnly || optIn -> KIDS_GENRE_EXCLUSIONS
                else -> KIDS_GENRE_EXCLUSIONS + ANIME_EXCLUSIONS
            } + alsoOut,
        maxRating = rating,
        ordering = OrderingMode.Curated,
        collectionHints = emptyList(),
        filters = filters,
        theme = Theme(anchors, themeStudios, format, animeOnly, adultSignalOnGenreEntry, keepOutTitles),
        qualifyingBar = bar,
        season = season,
    )`,
  // The helper's parameters up to the bar: if the default ever became Niche, or the helper stopped passing the bar on, this fails
  // instead of generating standard recipes without a word.
  `    filters: Filters? = null,
    format: FormatPromise? = null,
    animeOnly: Boolean = false,
    adultSignalOnGenreEntry: Boolean = false,
    keepOutTitles: List<NameMatcher> = emptyList(),
    bar: QualifyingBar = QualifyingBar.Standard,
    plain: Boolean = false,
    season: Season? = null,
    alsoOut: List<Source> = emptyList(),
): Recipe =
    Recipe(`,
  `private fun filters(
    genres: List<String>? = null,
    notGenres: List<String>? = null,
    kind: FilterKind? = null,
    maxRuntime: Int? = null,
): Filters =
    Filters(
        genres = genres,
        yearFrom = null,
        yearTo = null,
        minRuntimeMinutes = null,
        maxRuntimeMinutes = maxRuntime,
        kind = kind,
        notGenres = notGenres,
    )`,
];

const V2_PORTED = [
  KIDS_GENRES_LINE,
  `Recipe(
        key = key,
        name = name,
        personality = says,
        // Catalog 2's Kids band was 1 to 99; since catalog 8 a number from 34 on is in the Family or Teen band.
        band = if (band == Band.Kids) checkNotNull(Band.of(n)) else band,
        number = n,
        optIn = optIn,
        sources = sources,
        exclusions = if (band == Band.Kids) emptyList() else KIDS_GENRE_EXCLUSIONS,
        maxRating = rating,
        ordering = order,
        collectionHints = hints,
    )`,
];

// --- catalog 3 --------------------------------------------------------------------------------------------------------------

const RECIPE_FIELDS_V3 = [
  "n",
  "key",
  "name",
  "says",
  "sources",
  "rating",
  "optIn",
  "anchors",
  "themeStudios",
  "filters",
  "format",
  "animeOnly",
  "bar",
  "adultSignalOnGenreEntry",
  "keepOutTitles",
  "plain",
  "season",
  "alsoOut",
];
const RECIPE_FIELDS_V2 = [
  "n",
  "key",
  "name",
  "says",
  "sources",
  "rating",
  "hints",
  "order",
  "optIn",
];

function recipeFunction(fields, version) {
  return (positional, args) => {
    const get = named(args, fields);
    if (positional.length !== 1) fail("recipe( without a band first");
    const spec = { band: enumName(positional[0], "Band") };
    for (const field of ["n", "key", "name", "says"]) {
      if (get(field) === undefined) fail(`a recipe without ${field}`);
      spec[field] = get(field);
    }
    if (typeof spec.n !== "number")
      fail("a recipe number that is not a number");
    for (const field of ["key", "name", "says"])
      if (typeof spec[field] !== "string")
        fail(`a recipe ${field} that is not text`);
    if (!Array.isArray(get("sources"))) fail("a recipe without sources");
    spec.sources = get("sources");
    spec.rating = get("rating", null);
    spec.optIn = get("optIn", false);
    if (spec.rating !== null && typeof spec.rating !== "string")
      fail("a rating that is not text");
    if (typeof spec.optIn !== "boolean")
      fail("an optIn that is not true or false");
    if (version === 3) {
      spec.anchors = get("anchors", []);
      spec.themeStudios = get("themeStudios", []);
      spec.filters = get("filters", null);
      spec.format = enumName(get("format", null), "FormatPromise");
      spec.animeOnly = get("animeOnly", false);
      if (typeof spec.animeOnly !== "boolean")
        fail("an animeOnly that is not true or false");
      // Catalog 5: the qualifying bar, "standard" unless the catalog names the recipe the single lane of a niche theme.
      spec.bar = enumName(get("bar", null), "QualifyingBar");
      if (spec.bar !== null && spec.bar !== "Niche")
        fail("a qualifying bar that is neither Standard nor Niche");
      spec.adultSignalOnGenreEntry = get("adultSignalOnGenreEntry", false);
      spec.plain = get("plain", false);
      for (const field of ["adultSignalOnGenreEntry", "plain"])
        if (typeof spec[field] !== "boolean")
          fail(`a ${field} that is not true or false`);
      spec.keepOutTitles = get("keepOutTitles", []);
      spec.alsoOut = get("alsoOut", []);
      spec.season = enumName(get("season", null), "Season");
    } else {
      spec.hints = get("hints", []);
      spec.order = enumName(get("order", null), "OrderingMode");
    }
    return spec;
  };
}

function filtersFunction() {
  return (positional, args) => {
    const get = named(args, ["genres", "notGenres", "kind", "maxRuntime"]);
    if (positional.length !== 0) fail("filters( with a positional argument");
    return {
      genres: get("genres", null),
      notGenres: get("notGenres", null),
      kind: enumName(get("kind", null), "FilterKind"),
      maxRuntime: get("maxRuntime", null),
    };
  };
}

// The catalog's data: { version, parts: [{ name, specs }], leftovers, retiredKidSafeKeys, ... }.
function readCatalogV3() {
  const catalogSource = read(lineupDir, "CatalogV3Recipes.kt");
  const starterSource = read(lineupDir, "StarterCatalog.kt");
  const genres = kotlinStrings(
    read(lineupDir, "TmdbGenres.kt"),
    "val TMDB_GENRES",
    "linkedSetOf",
  );
  requireText(catalogSource, V3_PORTED);

  const functions = {
    ...commonFunctions(),
    filters: filtersFunction(),
    recipe: recipeFunction(RECIPE_FIELDS_V3, 3),
  };
  const env = {};
  const reader = new Reader(tokenize(catalogSource), env, functions, genres);
  const partNames = [
    "kidsBand",
    "familyBand",
    "teenBand",
    "generalBand",
    "dramaBand",
    "genreBand",
    "worldBand",
    "premiumBand",
  ];
  // Catalog 5's shared genre lists, named once in the Kotlin (Laugh Track and Comedy County read them).
  for (const name of [
    "COMEDY_TWIST_GENRES",
    "NOT_A_SITCOM_GENRES",
    "BRITISH_STUDIOS",
    "RIFF_TITLES",
  ]) {
    reader.seek(name);
    env[name] = reader.expression();
  }
  // The one list made from another in the Kotlin: a title anchor for each riff title.
  requireText(catalogSource, [
    "private val RIFF_ANCHORS: List<Anchor> = RIFF_TITLES.map { Anchor(AnchorKind.Title, it) }",
  ]);
  env.RIFF_ANCHORS = functions.titles(env.RIFF_TITLES, new Map());
  for (const name of partNames) {
    reader.seek(name);
    env[name] = reader.expression();
  }
  reader.seek("CATALOG_V3_RECIPES");
  const order = [];
  for (;;) {
    const t = reader.take();
    if (t.type !== "name" || !partNames.includes(t.value))
      fail("CATALOG_V3_RECIPES is not a sum of the bands");
    order.push(t.value);
    if (!reader.isPunct("+")) break;
    reader.take();
  }
  if (order.join() !== partNames.join())
    fail("the order of the bands in CATALOG_V3_RECIPES");
  const parts = order.map((name) => ({ name, specs: env[name] }));

  const starter = new Reader(
    tokenize(starterSource),
    {},
    {
      ...commonFunctions(),
      LeftoversRecipe: (p, n) => {
        const get = named(n, [
          "key",
          "name",
          "personality",
          "number",
          "maxRating",
        ]);
        if (p.length !== 0) fail("LeftoversRecipe( with a positional argument");
        return {
          key: get("key"),
          name: get("name"),
          personality: get("personality"),
          number: get("number"),
          maxRating: get("maxRating", null),
        };
      },
    },
    genres,
  );
  const number = (name) => {
    const t = starterSource.match(
      new RegExp(`const val ${name}(?:: Int)? = (\\d+)\\s*$`, "m"),
    );
    if (t === null) fail(`${name} not found`);
    return Number(t[1]);
  };
  const lists = {};
  for (const name of [
    "leftovers",
    "retiredKidSafeKeys",
    "retiredNumbers",
    "retiredKeys",
    "KIDS_KEYS_NOW_FAMILY",
  ]) {
    starter.seek(name);
    lists[name] = starter.expression();
  }
  // The catalog's version number reaches the planner and the manifests: it must be what the Kotlin says.
  return {
    version: number("VERSION"),
    parts,
    ...lists,
  };
}

// catalog 2, which the tests keep (CatalogV2Recipes.kt is test code in the reference).
function readCatalogV2() {
  const source = read(lineupTestDir, "CatalogV2Recipes.kt");
  requireText(source, V2_PORTED);
  const reader = new Reader(
    tokenize(source),
    {},
    { ...commonFunctions(), recipe: recipeFunction(RECIPE_FIELDS_V2, 2) },
    [],
  );
  for (const m of source.matchAll(/private const val (\w+) = "([^"\\$]*)"/g))
    reader.env[m[1]] = m[2];
  const partNames = [
    "kidsBand",
    "generalBand",
    "dramaBand",
    "genreBand",
    "worldBand",
    "premiumBand",
  ];
  for (const name of partNames) {
    if (!new RegExp(`private val ${name}: List<Recipe> =`).test(source))
      fail(`catalog 2's ${name}`);
    reader.seek(name);
    reader.env[name] = reader.expression();
  }
  reader.seek("CATALOG_V2_RECIPES");
  const specs = [];
  for (;;) {
    const t = reader.take();
    if (t.type !== "name" || !partNames.includes(t.value))
      fail("CATALOG_V2_RECIPES is not a sum of the bands");
    specs.push(...reader.env[t.value]);
    if (!reader.isPunct("+")) break;
    reader.take();
  }
  // The Kotlin's Band.of: catalog 2's Kids band was 1 to 99.
  for (const spec of specs)
    if (spec.band === "Kids" && spec.n > 33) {
      spec.band = spec.n <= 66 ? "Family" : "Teen";
      spec.kidsAtTwo = true;
    }
  return specs;
}

// --- BrightScript out ------------------------------------------------------------------------------------------------------

const listOfText = (names) => `[${names.map(bs).join(", ")}]`;

function sourceText(source) {
  if (source.kind === "yearRange")
    return `["yearRange", ${whole(source.from)}, ${whole(source.to)}]`;
  return `[${bs(source.kind)}, ${bs(source.name)}]`;
}

function filtersText(f) {
  const fields = [];
  if (f.genres !== null) fields.push(`genres: ${listOfText(f.genres)}`);
  if (f.notGenres !== null)
    fields.push(`notGenres: ${listOfText(f.notGenres)}`);
  if (f.kind !== null) fields.push(`kind: ${bs(lowerFirst(f.kind))}`);
  if (f.maxRuntime !== null) fields.push(`maxRuntime: ${whole(f.maxRuntime)}`);
  return `{ ${fields.join(", ")} }`;
}

// One recipe's spec, as the AA StarterCatalog.bs reads. An absent part is left out (an AA lookup gives invalid).
function specText(spec, indent) {
  const pad = " ".repeat(indent);
  const lines = [
    `band: ${bs(lowerFirst(spec.band))}, number: ${whole(spec.n)}, key: ${bs(spec.key)}`,
    `name: ${bs(spec.name)}`,
    `says: ${bs(spec.says)}`,
    `sources: [${spec.sources.map(sourceText).join(", ")}]`,
  ];
  if (spec.rating !== null) lines.push(`rating: ${bs(spec.rating)}`);
  if (spec.optIn) lines.push("optIn: true");
  if (spec.kidsAtTwo === true) lines.push("kidsAtTwo: true");
  if (spec.hints !== undefined && spec.hints.length > 0)
    lines.push(`hints: ${listOfText(spec.hints)}`);
  if (spec.order !== undefined && spec.order !== null)
    lines.push(`ordering: ${bs(lowerFirst(spec.order))}`);
  if (spec.anchors !== undefined && spec.anchors.length > 0)
    lines.push(
      `anchors: [${spec.anchors.map((a) => `[${bs(a.kind)}, ${bs(a.matcher.kind)}, ${bs(a.matcher.name)}]`).join(", ")}]`,
    );
  if (spec.themeStudios !== undefined && spec.themeStudios.length > 0)
    lines.push(
      `studios: [${spec.themeStudios.map((m) => `[${bs(m.kind)}, ${bs(m.name)}]`).join(", ")}]`,
    );
  if (spec.filters !== undefined && spec.filters !== null)
    lines.push(`filters: ${filtersText(spec.filters)}`);
  if (spec.format !== undefined && spec.format !== null)
    lines.push(`format: ${bs(lowerFirst(spec.format))}`);
  if (spec.animeOnly === true) lines.push("animeOnly: true");
  if (spec.plain === true) lines.push("plain: true");
  if (spec.alsoOut !== undefined && spec.alsoOut.length > 0)
    lines.push(`alsoOut: [${spec.alsoOut.map(sourceText).join(", ")}]`);
  if (spec.adultSignalOnGenreEntry === true)
    lines.push("adultSignalOnGenreEntry: true");
  if (spec.keepOutTitles !== undefined && spec.keepOutTitles.length > 0)
    lines.push(
      `keepOutTitles: [${spec.keepOutTitles.map((m) => `[${bs(m.kind)}, ${bs(m.name)}]`).join(", ")}]`,
    );
  if (spec.season !== undefined && spec.season !== null)
    lines.push(`season: ${bs(lowerFirst(spec.season))}`);
  if (spec.bar !== undefined && spec.bar !== null)
    lines.push(`bar: ${bs(lowerFirst(spec.bar))}`);
  return `${pad}{\n${lines.map((l) => `${pad}    ${l}`).join(",\n")}\n${pad}}`;
}

function arrayFunction(name, items) {
  return [
    `function ${name}() as object`,
    `    return [${items.join(", ")}]`,
    "end function",
  ];
}

function specsFunction(name, specs) {
  return [
    `function ${name}() as object`,
    "    return [",
    specs.map((s) => specText(s, 8)).join(",\n"),
    "    ]",
    "end function",
  ];
}

function capital(text) {
  return text[0].toUpperCase() + text.slice(1);
}

function leftoversText(l) {
  const fields = [
    `key: ${bs(l.key)}`,
    `name: ${bs(l.name)}`,
    `says: ${bs(l.personality)}`,
    `number: ${whole(l.number)}`,
  ];
  if (l.maxRating !== null) fields.push(`rating: ${bs(l.maxRating)}`);
  return `        { ${fields.join(", ")} }`;
}

// The committed file's text.
function generateCatalog() {
  const commit = referenceCommit();
  const catalog = readCatalogV3();
  for (const name of [
    "retiredKidSafeKeys",
    "retiredKeys",
    "KIDS_KEYS_NOW_FAMILY",
  ])
    if (catalog[name].some((x) => typeof x !== "string"))
      fail(`${name} is not text`);
  if (catalog.retiredNumbers.some((x) => typeof x !== "number"))
    fail("retiredNumbers is not whole numbers");
  const lines = [
    "' GENERATED by scripts/gen-catalog.js from the reference's StarterCatalog.kt and CatalogV3Recipes.kt. Do not edit by hand:",
    "' change the reference, then run `node scripts/gen-catalog.js`. scripts/test-runner.js fails when this file is not what a",
    "' fresh generation gives.",
    `' Reference commit: ${commit}`,
    "'",
    "' The catalog's data only: StarterCatalog.bs builds it with the checked constructors (RecipeNew, LeftoversRecipeNew, ThemeNew).",
    "' A recipe is an associative array { band, number, key, name, says, sources, rating?, optIn?, anchors?, studios?, filters?,",
    '\' format?, animeOnly?, bar?, plain?, alsoOut?, adultSignalOnGenreEntry?, keepOutTitles?, season? }; a source is [kind, name] or ["yearRange", from, to]; an anchor is [kind, matcherKind, name]; a theme',
    "' studio is [matcherKind, name]; filters are { genres?, notGenres?, kind?, maxRuntime? }. An absent part is left out.",
    "",
    "function CatalogDataVersion() as integer",
    `    return ${whole(catalog.version)}`,
    "end function",
    "",
  ];
  for (const part of catalog.parts) {
    lines.push(
      ...specsFunction(`CatalogData${capital(part.name)}`, part.specs),
      "",
    );
  }
  lines.push(
    "' The recipes in catalog order: the bands above, joined.",
    "function CatalogDataRecipes() as object",
    "    recipes = []",
    `    for each part in [${catalog.parts.map((p) => `CatalogData${capital(p.name)}()`).join(", ")}]`,
    "        for each spec in part",
    "            recipes.push(spec)",
    "        end for",
    "    end for",
    "    return recipes",
    "end function",
    "",
    "function CatalogDataLeftovers() as object",
    "    return [",
    catalog.leftovers.map(leftoversText).join(",\n"),
    "    ]",
    "end function",
    "",
    ...arrayFunction(
      "CatalogDataRetiredKidSafeKeys",
      catalog.retiredKidSafeKeys.map(bs),
    ),
    "",
    ...arrayFunction("CatalogDataRetiredKeys", catalog.retiredKeys.map(bs)),
    "",
    ...arrayFunction(
      "CatalogDataKidsKeysNowFamily",
      catalog.KIDS_KEYS_NOW_FAMILY.map(bs),
    ),
    "",
    ...arrayFunction(
      "CatalogDataRetiredNumbers",
      catalog.retiredNumbers.map(whole),
    ),
  );
  return {
    text: lines.join("\n") + "\n",
    recipes: catalog.parts.flatMap((p) => p.specs),
    catalog,
  };
}

// --- what the tests read -------------------------------------------------------------------------------------------------

// The reference's frozen manifests (CatalogManifestV1 to V32.kt), as { version, recipes: [[key, number, band, optIn, rating,
// fingerprint]], leftovers: [[key, number, rating]] }. A line that does not match throws, and so does a count that is off.
function readManifest(version) {
  const source = read(lineupTestDir, `CatalogManifestV${version}.kt`);
  const recipes = [];
  const leftovers = [];
  const rating = String.raw`(null|"[^"\\$]*")`;
  const recipeLine = new RegExp(
    String.raw`^\s*"([a-z0-9-]+)" to ManifestRecipe\((\d+), Band\.(\w+), (true|false), ${rating}, "([0-9a-f]{16})"\),$`,
  );
  const leftoversLine = new RegExp(
    String.raw`^\s*"([a-z0-9-]+)" to ManifestLeftovers\((\d+), ${rating}\),$`,
  );
  const unquote = (r) => (r === "null" ? null : r.slice(1, -1));
  let seen = 0;
  for (const line of source.split("\n")) {
    if (line.includes("ManifestRecipe(") && !line.includes("class")) {
      seen++;
      const m = recipeLine.exec(line);
      if (m === null) fail(`a manifest line: ${line}`);
      recipes.push([
        m[1],
        Number(m[2]),
        lowerFirst(m[3]),
        m[4] === "true",
        unquote(m[5]),
        m[6],
      ]);
    } else if (line.includes("ManifestLeftovers(")) {
      const m = leftoversLine.exec(line);
      if (m === null) fail(`a manifest line: ${line}`);
      leftovers.push([m[1], Number(m[2]), unquote(m[3])]);
    }
  }
  if (
    recipes.length === 0 ||
    recipes.length !== seen ||
    leftovers.length !== (version < 8 ? 2 : 4)
  )
    fail(`manifest ${version} is not read`);
  if (new RegExp(`version = ${version},`).test(source) === false)
    fail(`manifest ${version}'s version`);
  return { version, recipes, leftovers };
}

// ANCHOR_PINS and STUDIO_PINS of CatalogV3Test.kt: key -> pin text.
function readPins() {
  const source = read(lineupTestDir, "CatalogV3Test.kt");
  const pins = {};
  for (const name of ["ANCHOR_PINS", "STUDIO_PINS"]) {
    const at = source.indexOf(`val ${name}: Map<String, String> =`);
    if (at < 0) fail(`${name} not found`);
    const end = source.indexOf("\n            )\n", at);
    const body = source.slice(at, end);
    const entries = [
      ...body.matchAll(/^\s*"([a-z0-9-]+)" to "([^"\\$]*)",$/gm),
    ].map((m) => [m[1], m[2]]);
    if (
      entries.length === 0 ||
      (body.match(/ to "/g) ?? []).length !== entries.length
    )
      fail(`${name} is not read`);
    pins[name] = entries;
  }
  return pins;
}

// The two worked fingerprints of CatalogManifestTest.theFingerprintIsAFixedFunctionOfTheCanonicalText.
function readWorkedFingerprints() {
  const source = read(lineupTestDir, "CatalogManifestTest.kt");
  const plain =
    /assertEquals\("([0-9a-f]{16})", fingerprintOf\(recipe\)\)/.exec(source);
  const shuffled =
    /assertEquals\("([0-9a-f]{16})", fingerprintOf\(recipe\.copy\(ordering = OrderingMode\.Shuffle\)\)\)/.exec(
      source,
    );
  if (plain === null || shuffled === null) fail("the worked fingerprints");
  if (
    !source.includes(
      `recipeOf("alpha", 110, hints = listOf("Kaiju"), sources = sources)`,
    )
  )
    fail("the worked recipe");
  if (
    !source.includes(
      `Source.Genre("Sci-Fi"), Source.Tag("caf\u00e9"), Source.YearRange(1980, 1989)`,
    )
  )
    fail("the worked sources");
  return { plain: plain[1], shuffled: shuffled[1] };
}

// The test data as BrightScript: catalog 2's recipes, the three manifests, the pins and the worked fingerprints. Generated into
// out/ for a run and never committed.
function generateCatalogTests() {
  const v2 = readCatalogV2();
  const kotlinCatalog = readCatalogV3();
  const manifests = Array.from({ length: kotlinCatalog.version }, (_, i) =>
    readManifest(i + 1),
  );
  const pins = readPins();
  const worked = readWorkedFingerprints();
  const lines = [
    "' Generated by scripts/gen-catalog.js from the reference's Kotlin. Do not edit; do not commit.",
    ...specsFunction("RefCatalogV2Specs", v2),
    "",
  ];
  const list = (items) => items.map((i) => `        ${i}`).join(",\n");
  for (const m of manifests) {
    lines.push(
      `function RefManifestV${m.version}() as object`,
      "    return {",
      `        version: ${whole(m.version)},`,
      "        recipes: [",
      list(
        m.recipes.map(
          ([key, number, band, optIn, rating, fp]) =>
            `{ key: ${bs(key)}, number: ${whole(number)}, band: ${bs(band)}, optIn: ${optIn}, maxRating: ${rating === null ? "invalid" : bs(rating)}, fingerprint: ${bs(fp)} }`,
        ),
      ),
      "        ],",
      "        leftovers: [",
      list(
        m.leftovers.map(
          ([key, number, rating]) =>
            `{ key: ${bs(key)}, number: ${whole(number)}, maxRating: ${rating === null ? "invalid" : bs(rating)} }`,
        ),
      ),
      "        ]",
      "    }",
      "end function",
      "",
    );
  }
  lines.push(
    "' Every manifest, oldest first.",
    "function RefManifests() as object",
    `    return [${manifests.map((m) => `RefManifestV${m.version}()`).join(", ")}]`,
    "end function",
    "",
  );
  for (const [fn, entries] of [
    ["RefAnchorPins", pins.ANCHOR_PINS],
    ["RefStudioPins", pins.STUDIO_PINS],
  ])
    lines.push(
      `function ${fn}() as object`,
      "    return [",
      list(entries.map(([key, pin]) => `{ key: ${bs(key)}, pin: ${bs(pin)} }`)),
      "    ]",
      "end function",
      "",
    );
  lines.push(
    "function RefWorkedFingerprint() as string",
    `    return ${bs(worked.plain)}`,
    "end function",
    "",
    "function RefWorkedFingerprintShuffle() as string",
    `    return ${bs(worked.shuffled)}`,
    "end function",
    "",
    "function RefCatalogVersion() as integer",
    `    return ${whole(kotlinCatalog.version)}`,
    "end function",
  );
  return {
    text: lines.join("\n") + "\n",
    facts: {
      v2: v2.length,
      manifests: manifests.map((m) => m.recipes.length),
      anchorPins: pins.ANCHOR_PINS.length,
      studioPins: pins.STUDIO_PINS.length,
    },
  };
}

// The check the test runner makes: the committed data is a fresh generation's.
function checkCatalogData() {
  const fresh = generateCatalog();
  const committed = fs.readFileSync(dataFile, "utf-8");
  return {
    same: committed === fresh.text,
    recipes: fresh.recipes.length,
    text: fresh.text,
  };
}

module.exports = {
  generateCatalog,
  generateCatalogTests,
  checkCatalogData,
  dataFile,
};

if (require.main === module) {
  if (process.argv.includes("--check")) {
    const r = checkCatalogData();
    if (!r.same) {
      console.error(
        `${path.relative(root, dataFile)} is not what a fresh generation gives`,
      );
      process.exit(1);
    }
    console.log(
      `${path.relative(root, dataFile)} is current (${r.recipes} recipes)`,
    );
  } else {
    fs.writeFileSync(dataFile, generateCatalog().text);
    console.log(`wrote ${path.relative(root, dataFile)}`);
  }
}
