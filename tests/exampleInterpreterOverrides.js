// Example files whose verdict differs in the headless brs interpreter, and why. The interpreter keeps strings as UTF-16
// units, so a character beyond the BMP counts twice in len(); a Roku keeps whole code points and counts it once. Each
// entry gives what the interpreter must say instead, so the case is still checked; the device verdict is the
// reference's (tests/exampleResults.js), confirmed on a device run (docs/spikes).
module.exports = {
  // 100 supplementary-plane characters: 100 code points on a Roku (ok), 200 UTF-16 units in the interpreter.
  "name-100-code-points.json": "invalid|name must be 1 to 100 characters",
};
