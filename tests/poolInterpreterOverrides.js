// Pool vector cases whose result differs in the headless brs interpreter, and why. The strict JSON reader turns a surrogate
// pair escape in the rules text into ONE character with Chr(code point); the interpreter's Chr() keeps only 16 bits of a code
// point above U+FFFF, so a source name holding an emoji decodes to a different character there, while on a Roku (whole code
// points) it is the emoji. The item's own tags are written to the test as a surrogate pair, as for every other vector. An
// entry gives the pool the interpreter must give instead, so the case is still checked; the device verdict is the reference's
// (the vector file), the same arrangement as tests/exampleInterpreterOverrides.js. Each entry is keyed by file, then case name.
module.exports = {
  "pool.json": {
    // The source "FUN <U+1F600>" decodes to a different last character, so it matches no item.
    "string matching: a tag with an emoji (a surrogate pair in the file) matches by its code points":
      [],
  },
  // Read as format 3 (fold 1, expectedV3). Item ...0110 has the studio "Walt Dis<U+E0002>ney": a Roku holds U+E0002 whole and fold 1
  // keeps it (no match), but the interpreter holds it as two surrogate halves, which NameCleanStudio drops one by one, so there it
  // cleans to "walt disney" and matches. Fold 2 (the same cases read as 4) drops U+E0002 on both and is checked unchanged.
  "pool-v4.json (as 3)": {
    "studio source: look-alikes of the name match under fold 2 (4), only the fold 1 twins under fold 1 (3)":
      [
        "00000000000000000000000000000101",
        "00000000000000000000000000000102",
        "00000000000000000000000000000110",
        "00000000000000000000000000000114",
      ],
    "studio exclusion: look-alikes are excluded under fold 2 (4), only the fold 1 twins under fold 1 (3)":
      [
        "00000000000000000000000000000103",
        "00000000000000000000000000000104",
        "00000000000000000000000000000105",
        "00000000000000000000000000000106",
        "00000000000000000000000000000107",
        "00000000000000000000000000000108",
        "00000000000000000000000000000109",
        "0000000000000000000000000000010a",
        "0000000000000000000000000000010b",
        "0000000000000000000000000000010c",
        "0000000000000000000000000000010d",
        "0000000000000000000000000000010e",
        "0000000000000000000000000000010f",
        "00000000000000000000000000000111",
        "00000000000000000000000000000112",
        "00000000000000000000000000000113",
        "00000000000000000000000000000115",
        "00000000000000000000000000000116",
      ],
    "filters studios: look-alikes pass under fold 2 (4), only the fold 1 twins under fold 1 (3)":
      [
        "00000000000000000000000000000101",
        "00000000000000000000000000000102",
        "00000000000000000000000000000110",
        "00000000000000000000000000000114",
      ],
  },
};
