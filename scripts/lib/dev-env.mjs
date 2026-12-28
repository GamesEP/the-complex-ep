/**
 * Credentials and place ids for the Open Cloud scripts (publish-dev, place-version, the smoke
 * test), in one place so they cannot disagree about where an id comes from.
 *
 * Credentials: the environment, then `.env` in the repo root (gitignored; ENV_FILE=<path> names
 * another file, for a worktree that has none of its own). Never printed.
 *
 * Ids: the environment (the names publish.yml uses), then the development row of
 * `Config.ENV_IDS`. Reading the Luau source is deliberate: those two ids are written down once,
 * where the game reads them, and a copy here would be a second place to forget.
 */
import { existsSync, readFileSync } from "node:fs";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";

export const ROOT = resolve(dirname(fileURLToPath(import.meta.url)), "..", "..");

export function loadEnv(file = process.env.ENV_FILE || join(ROOT, ".env")) {
  if (!existsSync(file)) return false;
  for (const raw of readFileSync(file, "utf8").split(/\r?\n/)) {
    const line = raw.trim();
    if (!line || line.startsWith("#")) continue;
    const match = /^(?:export\s+)?([A-Za-z_][A-Za-z0-9_]*)=(.*)$/.exec(line);
    if (!match) continue;
    let value = match[2].trim();
    if (/^(['"]).*\1$/.test(value)) value = value.slice(1, -1);
    // The real environment wins, like make's `?=`.
    if (process.env[match[1]] === undefined) process.env[match[1]] = value;
  }
  return true;
}

function environmentsSource() {
  return readFileSync(join(ROOT, "src/shared/core/Config/Environments.luau"), "utf8")
    .split("\n")
    .filter((line) => !line.trim().startsWith("--"))
    .join("\n");
}

// Which place each id in Config.ENV_IDS is, in every environment: `{ [placeId]: "lobby" | "run" }`.
export function knownPlaces() {
  const known = {};
  for (const [, name, id] of environmentsSource().matchAll(/\b(LOBBY|RUN)_PLACE_ID\s*=\s*(\d+)/g)) {
    if (id !== "0") known[id] = name.toLowerCase();
  }
  return known;
}

// `{ universeId, lobbyPlaceId, runPlaceId }` as numbers-in-strings, from Config/Environments.luau.
export function developmentRow() {
  const source = environmentsSource();
  const universe = /\[(\d+)\]\s*=\s*Config\.ENV_DEVELOPMENT/.exec(source);
  const row = /\[Config\.ENV_DEVELOPMENT\]\s*=\s*\{([^}]*)\}/.exec(source);
  const lobby = row && /LOBBY_PLACE_ID\s*=\s*(\d+)/.exec(row[1]);
  const run = row && /RUN_PLACE_ID\s*=\s*(\d+)/.exec(row[1]);
  if (!universe || !lobby || !run) {
    throw new Error("could not read the development row of Config.ENV_IDS in Config/Environments.luau");
  }
  return { universeId: universe[1], lobbyPlaceId: lobby[1], runPlaceId: run[1] };
}

// What the scripts publish to when nobody says otherwise: the environment, else the dev row.
export function targetIds() {
  const dev = developmentRow();
  return {
    dev,
    universeId: process.env.ROBLOX_UNIVERSE_ID || dev.universeId,
    lobbyPlaceId: process.env.ROBLOX_PLACE_ID || dev.lobbyPlaceId,
    runPlaceId: process.env.ROBLOX_RUN_PLACE_ID || dev.runPlaceId,
  };
}

// The place id for `lobby` | `run` in the universe the environment names, or null when it is not
// the development universe and the environment gave no id (production's Run is not published).
export function placeIdFor(place) {
  const { dev, universeId, lobbyPlaceId, runPlaceId } = targetIds();
  const envGiven = place === "lobby" ? process.env.ROBLOX_PLACE_ID : process.env.ROBLOX_RUN_PLACE_ID;
  if (envGiven) return envGiven;
  if (universeId !== dev.universeId) return null;
  return place === "lobby" ? lobbyPlaceId : runPlaceId;
}
