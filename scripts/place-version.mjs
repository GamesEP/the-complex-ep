#!/usr/bin/env node
/**
 * The Studio-edit guard, from the shell (`make place-version ARGS="..."`). See
 * scripts/lib/place-versions.mjs for what it protects and why.
 *
 *   node scripts/place-version.mjs show                     recorded vs live, both places
 *   node scripts/place-version.mjs check  --place lobby|run  exit 3 when a publish would overwrite
 *   node scripts/place-version.mjs record --place lobby|run [--via pull|publish|adopt]
 *
 * `--place-id <id>` and `--universe <id>` override the ids otherwise read from the environment and
 * Config.ENV_IDS: `make upload` publishes one place by an id it was handed, in any universe.
 *   node scripts/place-version.mjs --self-test
 *
 * `record` is what `make pull` runs after bringing a place in, and what you run by hand to say
 * "I have looked at what is live, publish over it" without FORCE=1 on every publish.
 * FORCE=1 turns a refusal into a warning.
 */
import { loadEnv, placeIdFor, targetIds } from "./lib/dev-env.mjs";
import { checkPlace, liveRevision, recordPlace, recordedFor, selfTest, stateFile } from "./lib/place-versions.mjs";

const argv = process.argv.slice(2);
const command = argv[0];
const flag = (name) => {
  const at = argv.indexOf(`--${name}`);
  return at >= 0 ? argv[at + 1] : undefined;
};

if (command === "--self-test") {
  selfTest();
  console.log("place-versions: self test passed");
  process.exit(0);
}

loadEnv();
const apiKey = process.env.ROBLOX_API_KEY;
const universeId = flag("universe") ?? targetIds().universeId;
const force = ["1", "true", "on"].includes(String(process.env.FORCE ?? "").toLowerCase());

function placesFor(selected) {
  const names = selected ? [selected] : ["lobby", "run"];
  return names.map((label) => ({ label, placeId: placeIdFor(label) }));
}

if (command === "show") {
  console.log(`state file: ${stateFile()}`);
  for (const { label, placeId } of placesFor(flag("place"))) {
    if (!placeId) {
      console.log(`${label}: no place id for universe ${universeId}`);
      continue;
    }
    const recorded = recordedFor(universeId, placeId);
    const live = await liveRevision(apiKey, placeId);
    console.log(
      `${label} (place ${placeId}): recorded ${recorded ? `${recorded.revision} (${recorded.via} at ${recorded.at})` : "nothing"}; ` +
        `live ${live.ok ? `${live.revision} (${live.createTime}${live.isPublished ? "" : ", unpublished save"})` : `unreadable: ${live.reason}`}`,
    );
  }
} else if (command === "check" || command === "record") {
  const label = flag("place");
  if (!label) {
    console.error(`usage: place-version.mjs ${command} --place lobby|run`);
    process.exit(2);
  }
  const placeId = flag("place-id") || placeIdFor(label);
  if (!placeId) {
    // Not an error: `make pull` runs this for a universe whose second place does not exist.
    console.warn(`place-version: no ${label} place id for universe ${universeId} - nothing to ${command}`);
    process.exit(0);
  }
  if (command === "check") {
    const { proceed } = await checkPlace({ apiKey, universeId, placeId, label, force });
    process.exit(proceed ? 0 : 3);
  }
  await recordPlace({ apiKey, universeId, placeId, label, via: flag("via") ?? "adopt" });
} else {
  console.error("usage: place-version.mjs show|check|record [--place lobby|run] | --self-test");
  process.exit(2);
}
