#!/usr/bin/env node
/**
 * Publishes one place by hand (`make upload PLACE=lobby|run`), in any universe. Prefer pushing to
 * staging/main, or `make publish-dev`. See docs/places.md.
 *
 *   node scripts/upload-place.mjs lobby|run    FORCE=1 overwrites even when the guard objects
 *   node scripts/upload-place.mjs --self-test
 *
 * ROBLOX_PLACE_ID is the Lobby and ROBLOX_RUN_PLACE_ID the Run, as in publish.yml and publish-dev.
 * It used to mean "whichever place this is" here alone, so with CI's ids in the shell a bare
 * `make upload` put the Run over the Lobby. An id that Config.ENV_IDS gives to the other place is
 * refused as well, whichever variable it came in.
 *
 * The key and the universe come from the environment only, never from .env: this is live at once.
 */
import { spawnSync } from "node:child_process";
import { developmentRow, knownPlaces, ROOT } from "./lib/dev-env.mjs";
import { checkPlace, recordPlace } from "./lib/place-versions.mjs";

const VARIABLE = { lobby: "ROBLOX_PLACE_ID", run: "ROBLOX_RUN_PLACE_ID" };

/** `{ placeId }`, or `{ problem }` saying why this must not be published. */
export function target(place, env, dev, known) {
  const variable = VARIABLE[place];
  if (!variable) return { problem: "usage: make upload PLACE=lobby|run" };
  const other = place === "lobby" ? "run" : "lobby";
  const fallback = env.ROBLOX_UNIVERSE_ID === dev.universeId ? dev[`${place}PlaceId`] : undefined;
  const placeId = env[variable] || fallback;
  if (!placeId) return { problem: `${variable} is not set: it is the id of the ${place} place in universe ${env.ROBLOX_UNIVERSE_ID}` };
  if (known[placeId] === other || placeId === env[VARIABLE[other]]) {
    return { problem: `refusing: ${placeId} is the ${other} place, and this is the ${place}. Check ${variable} and ${VARIABLE[other]}.` };
  }
  return { placeId };
}

function selfTest() {
  const dev = { universeId: "1", lobbyPlaceId: "10", runPlaceId: "11" };
  const known = { 10: "lobby", 11: "run" };
  const of = (place, env) => target(place, { ROBLOX_UNIVERSE_ID: "1", ...env }, dev, known);
  const check = (ok, what) => {
    if (!ok) throw new Error(what);
  };
  check(of("run", { ROBLOX_PLACE_ID: "10" }).placeId === "11", "CI's Lobby id never receives the Run");
  check(of("run", { ROBLOX_UNIVERSE_ID: "2", ROBLOX_PLACE_ID: "20" }).problem, "nor in a universe Config does not know");
  check(of("run", { ROBLOX_RUN_PLACE_ID: "10" }).problem, "the Lobby's id in the Run's variable is refused");
  check(of("lobby", { ROBLOX_UNIVERSE_ID: "2", ROBLOX_PLACE_ID: "21", ROBLOX_RUN_PLACE_ID: "21" }).problem, "one id for both is refused");
  check(of("lobby", { ROBLOX_UNIVERSE_ID: "2", ROBLOX_PLACE_ID: "20" }).placeId === "20", "another universe's Lobby");
  console.log("upload-place: self test passed");
}

function die(message) {
  console.error(`upload: ${message}`);
  process.exit(1);
}

async function main(place) {
  const { ROBLOX_API_KEY: apiKey, ROBLOX_UNIVERSE_ID: universeId } = process.env;
  if (!apiKey) die("ROBLOX_API_KEY is not set");
  if (!universeId) die("ROBLOX_UNIVERSE_ID is not set");
  const { placeId, problem } = target(place, process.env, developmentRow(), knownPlaces());
  if (problem) die(problem);

  const force = ["1", "true", "on"].includes(String(process.env.FORCE ?? "").toLowerCase());
  const { proceed } = await checkPlace({ apiKey, universeId, placeId, label: place, force });
  if (!proceed) process.exit(3);
  console.log(`About to publish the ${place} LIVE to place ${placeId} (universe ${universeId}). Ctrl-C within 5s to abort.`);
  await new Promise((done) => setTimeout(done, 5000));
  const result = spawnSync(
    "rojo",
    ["upload", `${place}.project.json`, "--api_key", apiKey, "--universe_id", universeId, "--asset_id", placeId],
    { cwd: ROOT, stdio: "inherit" },
  );
  if (result.status !== 0) die(`Roblox did not take the ${place}`);
  await recordPlace({ apiKey, universeId, placeId, label: place, via: "publish" });
}

if (process.argv[2] === "--self-test") selfTest();
else await main(process.argv[2]);
