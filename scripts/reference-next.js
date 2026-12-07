// The NEXT reference: the Fire commit the engine catch-up is porting to (REFERENCE_COMMIT_NEXT), read through `git show` from the same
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

// The text of `file` (a path inside the reference repository) at the next commit. Fails loudly when the checkout has no history for it.
function showNext(file) {
  const sha = nextCommit();
  try {
    // `cat-file blob`, not `show`: the raw bytes of the blob, with no textconv or other filter of the checkout's configuration.
    return execFileSync(
      "git",
      ["-C", referenceDir, "cat-file", "blob", `${sha}:${file}`],
      {
        encoding: "utf-8",
        maxBuffer: 64 * 1024 * 1024,
        stdio: ["ignore", "pipe", "pipe"],
      },
    );
  } catch (e) {
    const why = String(e.stderr ?? e.message).trim();
    throw new Error(
      `reference changed: ${file} is not readable at REFERENCE_COMMIT_NEXT ${sha} (is the checkout a full clone? run scripts/reference.sh): ${why}`,
    );
  }
}

module.exports = { nextCommit, showNext };
