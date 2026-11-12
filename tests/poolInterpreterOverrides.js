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
};
