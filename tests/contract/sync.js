// Contract test for the incremental sync (#74) against a throwaway Jellyfin: after each change on the server, a refresh over the kept
// library must give the same library as a full read. Synthetic media only. Needs Docker, ffmpeg and a build:
//   npm run build && node tests/contract/sync.js
"use strict";
const assert = require("node:assert/strict");
const { execFileSync } = require("node:child_process");
const crypto = require("node:crypto");
const fs = require("node:fs");
const os = require("node:os");
const path = require("node:path");

const root = path.join(__dirname, "..", "..");
const image =
  process.env.JELLYFIN_IMAGE || "jellyfin/jellyfin:12.1.20260915-010956";
const port = Number(process.env.JELLYFIN_PORT || 18096);
const base = `http://127.0.0.1:${port}`;
const name = `sb-contract-${process.pid}`;
const work = fs.mkdtempSync(path.join(os.tmpdir(), "sb-contract-"));
const media = path.join(work, "media");
const client =
  'MediaBrowser Client="contract", Device="contract", DeviceId="contract", Version="1.0"';
const sleep = (ms) => new Promise((done) => setTimeout(done, ms));
let auth = client;

async function api(method, route, body) {
  const reply = await fetch(base + route, {
    method,
    headers: { Authorization: auth, "Content-Type": "application/json" },
    body: body === undefined ? undefined : JSON.stringify(body),
  });
  const text = await reply.text();
  assert.ok(reply.ok, `${method} ${route.split("?")[0]}: ${reply.status}`);
  return text.startsWith("{") || text.startsWith("[") ? JSON.parse(text) : text;
}

async function until(what, check) {
  for (let i = 0; i < 180; i++) {
    const found = await check().catch(() => false);
    if (found) return found;
    await sleep(1000);
  }
  throw new Error(`timed out waiting for ${what}`);
}

const idle = () =>
  until("the server's tasks", async () =>
    (await api("GET", "/ScheduledTasks")).every((t) => t.State === "Idle"),
  );

function video(file) {
  fs.mkdirSync(path.dirname(file), { recursive: true });
  execFileSync("ffmpeg", [
    ...["-loglevel", "error", "-y", "-f", "lavfi", "-i"],
    ...["color=c=black:s=64x64:d=1", "-pix_fmt", "yuv420p", file],
  ]);
}
const movie = (title) =>
  video(path.join(media, "movies", `${title} (2001)`, `${title} (2001).mp4`));
const episode = (number) =>
  video(
    path.join(
      ...[media, "shows", "Gamma Show (2002)", "Season 01"],
      `Gamma Show (2002) S01E0${number}.mp4`,
    ),
  );

async function setUp() {
  for (const title of ["Alpha", "Bravo", "Charlie", "Delta", "Echo"])
    movie(title);
  episode(1);
  episode(2);
  for (const dir of ["config", "cache"]) fs.mkdirSync(path.join(work, dir));
  // As this user, so what the server writes can be removed afterwards without root.
  const user = `${process.getuid()}:${process.getgid()}`;
  execFileSync("docker", [
    ...["run", "-d", "--name", name, "--user", user],
    ...["-p", `127.0.0.1:${port}:8096`],
    ...["-v", `${work}/config:/config`, "-v", `${work}/cache:/cache`],
    ...["-v", `${media}:/media`, image],
  ]);
  await until("the server", () => api("GET", "/Startup/Configuration"));
  await api("POST", "/Startup/Configuration", {
    UICulture: "en-US",
    MetadataCountryCode: "US",
    PreferredMetadataLanguage: "en",
  });
  await api("GET", "/Startup/User");
  const password = crypto.randomBytes(18).toString("hex");
  await api("POST", "/Startup/User", { Name: "contract", Password: password });
  await api("POST", "/Startup/Complete");
  const signedIn = await api("POST", "/Users/AuthenticateByName", {
    Username: "contract",
    Pw: password,
  });
  auth = `MediaBrowser Token="${signedIn.AccessToken}"`;
  for (const [library, type, dir] of [
    ["Movies", "movies", "movies"],
    ["Shows", "tvshows", "shows"],
  ])
    await api(
      "POST",
      `/Library/VirtualFolders?name=${library}&collectionType=${type}`,
      {
        LibraryOptions: {
          EnableInternetProviders: false,
          PathInfos: [{ Path: `/media/${dir}` }],
          TypeOptions: ["Movie", "Series", "Season", "Episode"].map((Type) => ({
            Type,
            MetadataFetchers: [],
            ImageFetchers: [],
          })),
        },
      },
    );
  await scan();
  return { token: signedIn.AccessToken, userId: signedIn.User.Id };
}

async function scan() {
  await api("POST", "/Library/Refresh");
  await sleep(2000);
  await idle();
}

// ---- The headless sync core ----

const runner = fs.readFileSync(
  path.join(root, "scripts", "test-runner.js"),
  "utf-8",
);
// The files the snapshot fetch section loads, so the two cannot drift.
const section = /"7l jellyfin snapshot fetch",[^[]*\[([^\]]*)\]/.exec(runner);
const sources = [...section[1].matchAll(/"([^"]+)"/g)].map((m) =>
  path.join(root, "out", ".roku-deploy-staging", "source", `${m[1]}.brs`),
);

const quoted = (text) => `"${String(text).replaceAll('"', '""')}"`;

function generated(signedIn, since, runs) {
  const savedAtMs = since * 1000 + 600000;
  const address = `{ scheme: "http", host: "127.0.0.1", port: ${port}, subpath: "", viaFallback: false }`;
  const answers = runs.flatMap((run, r) =>
    run.answers.map(
      (a, i) =>
        `function Answer_${r}_${i}() as object\n return { status: ${a.status}, body: ${quoted(a.body)} }\nend function`,
    ),
  );
  const list = runs.map(
    (run, r) =>
      `{ refresh: ${run.refresh}, answers: [${run.answers.map((_, i) => `Answer_${r}_${i}()`).join(", ")}] }`,
  );
  return `${answers.join("\n")}
function ContractRuns() as object
 return [${list.join(", ")}]
end function
function ContractSavedAtMs() as double
 return ${savedAtMs}#
end function
function ContractAtMs() as double
 return ${savedAtMs + 1}#
end function
function ContractSession() as object
 address = ${address}
 return { address: address, acknowledgement: address, bound: true, token: ${quoted(signedIn.token)}, userId: ${quoted(signedIn.userId)}, deviceId: "${"d".repeat(32)}", identity: { clientName: "StationBreak", deviceName: "contract", appVersion: "1.0.0" } }
end function
`;
}

// Runs the sync core over `runs`, sending each request it asks for and adding the answer to the last run, until it finishes.
async function drive(signedIn, since, runs) {
  const file = path.join(work, "generated.brs");
  const last = runs[runs.length - 1];
  for (let step = 0; step < 200; step++) {
    fs.writeFileSync(file, generated(signedIn, since, runs));
    const out = execFileSync(
      path.join(root, "node_modules", ".bin", "brs"),
      [...sources, file, path.join(__dirname, "step.brs")],
      { cwd: root, encoding: "utf-8", maxBuffer: 1 << 26 },
    );
    const lines = out.split("\n");
    const asked = lines.find((l) => l.startsWith("NEXT "));
    if (!asked) {
      const texts = lines.filter((l) => l.startsWith("ENC "));
      // Never print `out`: it can hold the token.
      const error = lines.find((l) => l.startsWith("ERROR "));
      assert.ok(!error && texts.length === runs.length, error || "no result");
      return texts[texts.length - 1].slice(4);
    }
    const url = lines.find((l) => l.startsWith("URL ")).slice(4);
    assert.ok(url.startsWith(`${base}/`), "a request left the test server");
    const headers = Object.fromEntries(
      lines
        .filter((l) => l.startsWith("HDR "))
        .map((l) => [
          l.slice(4, l.indexOf(": ")),
          l.slice(l.indexOf(": ") + 2),
        ]),
    );
    const reply = await fetch(url, { method: asked.slice(5), headers });
    last.answers.push({
      url,
      status: reply.status,
      body: await reply.text(),
    });
  }
  throw new Error("the sync did not finish");
}

const count = (body) => JSON.parse(body).Items.length;

async function main() {
  const signedIn = await setUp();
  const find = async (type, matches) => {
    const found = await api(
      "GET",
      `/Items?userId=${signedIn.userId}&recursive=true&includeItemTypes=${type}`,
    );
    const item = found.Items.find(matches);
    assert.ok(item, `a ${type} to change is missing`);
    return item.Id;
  };
  // With no metadata fetchers a movie's name keeps its file's year.
  const film = (title) => find("Movie", (item) => item.Name.startsWith(title));
  const box = await api(
    "POST",
    `/Collections?name=Box&ids=${await film("Alpha")},${await film("Bravo")}`,
  );
  await idle();

  let full = { refresh: false, answers: [] };
  let library = await drive(signedIn, 0, [full]);

  const cases = [
    ["nothing changed", async () => {}],
    [
      "add a movie and an episode",
      async () => {
        movie("Foxtrot");
        episode(3);
        await scan();
      },
    ],
    [
      "edit a title",
      async () => {
        const id = await film("Charlie");
        const item = await api("GET", `/Items/${id}?userId=${signedIn.userId}`);
        await api("POST", `/Items/${id}`, { ...item, Name: "Charlie Edited" });
      },
    ],
    [
      "add to a collection",
      async () =>
        api("POST", `/Collections/${box.Id}/Items?ids=${await film("Delta")}`),
    ],
    [
      "remove from a collection",
      async () =>
        api(
          "DELETE",
          `/Collections/${box.Id}/Items?ids=${await film("Alpha")}`,
        ),
    ],
    [
      "delete a movie in a collection",
      async () => api("DELETE", `/Items/${await film("Bravo")}`),
    ],
    [
      "delete an episode",
      async () =>
        api(
          "DELETE",
          `/Items/${await find("Episode", (item) => item.IndexNumber === 2)}`,
        ),
    ],
  ];

  for (const [title, change] of cases) {
    // Everything saved so far is older than `since`, so the server's changed-since filter is really used.
    await idle();
    await sleep(2000);
    const since = Math.floor(Date.now() / 1000);
    await change();
    await sleep(1000);
    await idle();
    const refresh = { refresh: true, answers: [] };
    const refreshed = await drive(signedIn, since, [full, refresh]);
    full = { refresh: false, answers: [] };
    const read = await drive(signedIn, since, [full]);
    assert.equal(
      refreshed,
      read,
      `${title}: the refresh differs from a full read`,
    );
    if (title !== "nothing changed")
      assert.notEqual(read, library, `${title}: the library did not change`);
    else assert.equal(read, library, `${title}: the library changed`);
    library = read;
    const changed = refresh.answers
      .filter((a) => a.url.toLowerCase().includes("mindatelastsaved"))
      .reduce((sum, a) => sum + count(a.body), 0);
    assert.ok(
      refresh.answers.some((a) =>
        a.url.toLowerCase().includes("mindatelastsaved"),
      ),
      `${title}: the refresh did not ask for changes`,
    );
    console.log(
      `PASS ${title}: ${refresh.answers.length} requests (full read ${full.answers.length}), ${changed} changed entries`,
    );
  }
}

main()
  .catch((e) => {
    console.error(`FAIL ${e.message}`);
    process.exitCode = 1;
  })
  .finally(() => {
    // The server writes as root; it is removed before its files are.
    try {
      execFileSync("docker", ["rm", "-f", name], { stdio: "ignore" });
    } catch {
      // It never started.
    }
    if (!process.env.KEEP) fs.rmSync(work, { recursive: true, force: true });
  });
