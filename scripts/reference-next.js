// The NEXT reference: the Fire commit the engine catch-up is porting to (REFERENCE_COMMIT_NEXT), read through `git cat-file blob` from the same
// read-only checkout that scripts/reference.sh keeps at REFERENCE_COMMIT. Nothing is checked out: the working tree stays at the pin, so the
// checks that read it (version names, the generated catalog, the vectors) go on passing while the engine moves up slice by slice. The last
// slice of the catch-up moves REFERENCE_COMMIT to this commit and deletes this file.
const fs = require("fs");
const path = require("path");
const { execFileSync } = require("child_process");

const root = path.resolve(__dirname, "..");
const referenceDir = path.resolve(root, "..", "stationbreaktv");

function nextCommit() {
  const sha = fs
    .readFileSync(path.join(root, "REFERENCE_COMMIT_NEXT"), "utf-8")
    .trim();
  if (!/^[0-9a-f]{40}$/.test(sha))
    throw new Error("REFERENCE_COMMIT_NEXT is not a full commit hash");
  return sha;
}

// The raw bytes of `file` (a path inside the reference repository) at the next commit. `cat-file blob`, not `show`: no textconv or other filter of the checkout's configuration touches them.
// Fails loudly when the checkout has no history for it, keeping git's own words.
function blobNext(file) {
  const sha = nextCommit();
  try {
    return execFileSync(
      "git",
      ["-C", referenceDir, "cat-file", "blob", `${sha}:${file}`],
      { maxBuffer: 64 * 1024 * 1024, stdio: ["ignore", "pipe", "pipe"] },
    );
  } catch (e) {
    const why = String(e.stderr || e.message).trim();
    throw new Error(
      `reference changed: ${file} is not readable at REFERENCE_COMMIT_NEXT ${sha} (is the checkout a full clone? run scripts/reference.sh): ${why}`,
    );
  }
}

// The text of `file` at the next commit. Fails closed on bytes that are not UTF-8 (a replacement character would read as data).
function showNext(file) {
  try {
    return new TextDecoder("utf-8", { fatal: true }).decode(blobNext(file));
  } catch (e) {
    if (/^reference changed: /.test(e.message)) throw e;
    throw new Error(`reference changed: ${file} is not valid UTF-8`);
  }
}

// The git blob id (the hash of the file's content) of `file` at the next commit: what a generator pins, so a change to the file needs a human look.
function blobIdNext(file) {
  const sha = nextCommit();
  try {
    return execFileSync(
      "git",
      ["-C", referenceDir, "rev-parse", `${sha}:${file}`],
      { encoding: "utf-8", stdio: ["ignore", "pipe", "pipe"] },
    ).trim();
  } catch (e) {
    const why = String(e.stderr || e.message).trim();
    throw new Error(
      `reference changed: ${file} has no blob id at REFERENCE_COMMIT_NEXT ${sha}: ${why}`,
    );
  }
}

module.exports = { nextCommit, showNext, blobIdNext };
