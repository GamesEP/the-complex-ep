#!/usr/bin/env node
/**
 * Publishes the Run, then the Lobby, to the develop universe by hand: the same steps as
 * `.github/workflows/publish.yml` ("Stamp the build", "Publish places"), for when a change has
 * to be on a real server now - the teleport smoke test needs one (docs/places.md).
 *
 *   make publish-dev                 FORCE=1 overwrites even when the guard objects
 *   node scripts/publish-dev.mjs --check-only    run the checks and the Studio-edit guard, publish nothing
 *
 *  1. Refuses anything but the development universe. `make upload` is the tool for the rest.
 *  2. The Studio-edit guard (scripts/lib/place-versions.mjs) for both places, before anything
 *     is stamped or uploaded: all or nothing, so a refusal never leaves one place new and the
 *     other old.
 *  3. Stamps the build (scripts/stamp-build.sh), uploads Run then Lobby with the workflow's
 *     retries, and puts the stamped file back - the stamp belongs to a build, not to the source.
 *  4. Records each place's new live version, so the next publish knows what this one left.
 *
 * Credentials and ids: ROBLOX_API_KEY (universe-places:write to publish, asset:read for the
 * guard) in the environment or .env; ids from the environment or Config.ENV_IDS
 * (scripts/lib/dev-env.mjs). The Run goes first so a Lobby never goes live pointing at a Run
 * older than itself.
 */
import { spawnSync } from "node:child_process";
import { readFileSync, writeFileSync } from "node:fs";
import { join } from "node:path";
import { ROOT, loadEnv, targetIds } from "./lib/dev-env.mjs";
import { checkPlace, recordPlace } from "./lib/place-versions.mjs";

const BUILD_INFO = join(ROOT, "src/shared/core/Build/BuildInfo.json");
const ATTEMPTS = 4;
const RETRY_SECONDS = Number(process.env.PUBLISH_RETRY_SECONDS ?? 45);

const checkOnly = process.argv.includes("--check-only");
const force = ["1", "true", "on"].includes(String(process.env.FORCE ?? "").toLowerCase());

loadEnv();
const apiKey = process.env.ROBLOX_API_KEY;
const { dev, universeId, lobbyPlaceId, runPlaceId } = targetIds();

function die(message) {
  console.error(`publish-dev: ${message}`);
  process.exit(1);
}

if (!apiKey) die("ROBLOX_API_KEY is not set (environment or .env)");
// The mistake this target exists to rule out: a production id in the environment, from a shell
// that was last used for `make upload`.
if (universeId !== dev.universeId || lobbyPlaceId !== dev.lobbyPlaceId || runPlaceId !== dev.runPlaceId) {
  die(
    `refusing: universe ${universeId} / places ${lobbyPlaceId}, ${runPlaceId} are not the development row of ` +
      `Config.ENV_IDS (${dev.universeId} / ${dev.lobbyPlaceId}, ${dev.runPlaceId}). 'make upload' publishes elsewhere.`,
  );
}

const places = [
  { label: "run", project: "run.project.json", placeId: runPlaceId },
  { label: "lobby", project: "lobby.project.json", placeId: lobbyPlaceId },
];

// 2. The guard, for both places before anything has a side effect.
let blocked = false;
for (const place of places) {
  const { proceed } = await checkPlace({ apiKey, universeId, placeId: place.placeId, label: place.label, force });
  blocked ||= !proceed;
}
if (blocked) die("nothing was published.");
if (checkOnly) {
  console.log("publish-dev: --check-only, stopping before the stamp and the upload.");
  process.exit(0);
}

const sleep = (seconds) => new Promise((done) => setTimeout(done, seconds * 1000));

async function upload(place) {
  for (let attempt = 1; attempt <= ATTEMPTS; attempt++) {
    const result = spawnSync(
      "rojo",
      ["upload", place.project, "--api_key", apiKey, "--universe_id", universeId, "--asset_id", place.placeId],
      { cwd: ROOT, stdio: "inherit" },
    );
    if (result.status === 0) return;
    // Roblox answers Conflict ("server is busy") often enough that one attempt is not a deploy.
    console.warn(`publish-dev: ${place.project} upload attempt ${attempt} failed${attempt < ATTEMPTS ? `, retrying in ${RETRY_SECONDS}s` : ""}`);
    if (attempt < ATTEMPTS) await sleep(RETRY_SECONDS);
  }
  die(`Roblox rejected the ${place.project} upload after ${ATTEMPTS} attempts`);
}

// 3. Stamp, publish, and put the stamped file back whatever happens: written back byte for byte
// from what was read, not `git checkout`, so a developer's own edit to it is not discarded.
const original = readFileSync(BUILD_INFO);
const restore = () => writeFileSync(BUILD_INFO, original);
// On exit and not in a `finally`: `die` leaves through process.exit, which skips one.
process.on("exit", restore);
process.on("SIGINT", () => process.exit(130));

const stamp = spawnSync(process.env.BASH_EXE || "bash", ["scripts/stamp-build.sh"], { cwd: ROOT, stdio: "inherit" });
if (stamp.status !== 0) die("scripts/stamp-build.sh failed");
for (const place of places) {
  console.log(`publish-dev: publishing ${place.project} to place ${place.placeId} (universe ${universeId})`);
  await upload(place);
  // 4. Straight after, so the record is this publish and not whatever came later. A save by
  // somebody else inside this window would be absorbed - seconds wide, and noted in docs.
  await recordPlace({ apiKey, universeId, placeId: place.placeId, label: place.label, via: "publish" });
}
console.log("publish-dev: done - Run then Lobby are live in the develop universe.");
