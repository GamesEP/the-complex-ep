/**
 * Protects Studio edits nobody has pulled from being silently overwritten by a publish.
 *
 * A publish (`rojo upload`) replaces the published place with the repo's. If somebody saved or
 * published that place from Studio since this clone last looked at it, their world is gone and
 * nothing says so. So each clone remembers the live version of each place it has pulled or
 * published, and a publish refuses when the live version has moved on. See docs/places.md.
 *
 * "Live version" is the place asset's `revisionId` (Open Cloud Assets API, `GET
 * /assets/v1/assets/{placeId}`, needs the key's `asset:read`): the newest revision *including
 * unpublished saves*, which is what Studio's "Save to Roblox" leaves behind.
 *
 * The state is per clone, not per checkout, and never committed: it is a fact about the remote
 * place as this developer last saw it, so it lives in the git common dir (shared by every
 * worktree of the clone) and a commit of it would be wrong the moment anybody else published.
 * PLACE_STATE_FILE=<path> overrides it.
 */
import { execFileSync } from "node:child_process";
import { existsSync, mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { dirname, isAbsolute, join } from "node:path";
import { ROOT } from "./dev-env.mjs";

export function stateFile() {
  if (process.env.PLACE_STATE_FILE) return process.env.PLACE_STATE_FILE;
  try {
    const common = execFileSync("git", ["rev-parse", "--git-common-dir"], {
      cwd: ROOT,
      encoding: "utf8",
      stdio: ["ignore", "pipe", "ignore"],
    }).trim();
    return join(isAbsolute(common) ? common : join(ROOT, common), "the-complex-place-versions.json");
  } catch {
    return join(ROOT, ".place-versions.json");
  }
}

export function readState() {
  const file = stateFile();
  if (!existsSync(file)) return {};
  try {
    return JSON.parse(readFileSync(file, "utf8"));
  } catch {
    return {};
  }
}

const keyFor = (universeId, placeId) => `${universeId}/${placeId}`;

export function recordedFor(universeId, placeId) {
  return readState()[keyFor(universeId, placeId)] ?? null;
}

export function writeRecord(universeId, placeId, entry) {
  const state = readState();
  state[keyFor(universeId, placeId)] = entry;
  const file = stateFile();
  mkdirSync(dirname(file), { recursive: true });
  writeFileSync(file, JSON.stringify(state, null, 2) + "\n");
}

/** The place's newest revision, or `{ ok: false, reason }` when this key cannot read it. */
export async function liveRevision(apiKey, placeId) {
  if (!apiKey) return { ok: false, reason: "no ROBLOX_API_KEY in the environment or .env" };
  let response;
  try {
    response = await fetch(`https://apis.roblox.com/assets/v1/assets/${placeId}`, {
      headers: { "x-api-key": apiKey },
      signal: AbortSignal.timeout(20_000),
    });
  } catch (error) {
    return { ok: false, reason: `Open Cloud did not answer (${error.message})` };
  }
  if (!response.ok) {
    const hint =
      response.status === 401 ? " - the key was rejected" : response.status === 403 ? " - the key needs the asset:read scope on this place" : "";
    return { ok: false, reason: `Open Cloud answered ${response.status}${hint}` };
  }
  const body = await response.json();
  const revision = Number(body.revisionId);
  if (!Number.isInteger(revision)) return { ok: false, reason: "Open Cloud sent no revisionId" };
  return { ok: true, revision, createTime: body.revisionCreateTime, isPublished: body.isPublished === true };
}

/**
 * The rule, with no I/O. `recorded` is the stored entry or null, `live` is `liveRevision`'s
 * answer. `blocked` is the only verdict that stops a publish; everything this cannot judge
 * (no baseline yet, a key that cannot read) warns and lets it through, because a guard that
 * fails closed on a missing scope would just get switched off.
 */
export function decide({ recorded, live, force }) {
  if (!live.ok) return { verdict: "unreadable", detail: live.reason };
  if (!recorded) return { verdict: "no-baseline", detail: `live revision is ${live.revision}` };
  if (live.revision === recorded.revision) return { verdict: "ok", detail: `live revision ${live.revision}` };
  if (live.revision < recorded.revision) {
    return { verdict: "rolled-back", detail: `live revision ${live.revision} is older than the recorded ${recorded.revision}` };
  }
  const detail = `live revision ${live.revision} (${live.createTime ?? "?"}) is newer than the ${recorded.revision} this clone last saw (${recorded.via} at ${recorded.at})`;
  return { verdict: force ? "forced" : "blocked", detail };
}

export function selfTest() {
  const rec = { revision: 10, via: "publish", at: "t" };
  const live = (revision) => ({ ok: true, revision, createTime: "x" });
  const eq = (got, want, what) => {
    if (got !== want) throw new Error(`${what}: expected ${want}, got ${got}`);
  };
  eq(decide({ recorded: rec, live: live(10), force: false }).verdict, "ok", "unchanged");
  eq(decide({ recorded: rec, live: live(11), force: false }).verdict, "blocked", "newer blocks");
  eq(decide({ recorded: rec, live: live(11), force: true }).verdict, "forced", "FORCE overrides");
  eq(decide({ recorded: rec, live: live(9), force: false }).verdict, "rolled-back", "older warns");
  eq(decide({ recorded: null, live: live(11), force: false }).verdict, "no-baseline", "first use warns");
  eq(decide({ recorded: rec, live: { ok: false, reason: "403" }, force: false }).verdict, "unreadable", "unreadable degrades");
  eq(decide({ recorded: null, live: { ok: false, reason: "403" }, force: false }).verdict, "unreadable", "unreadable beats no-baseline");
}

/**
 * Prints what it found and returns `{ proceed, verdict }`. `label` names the place for people
 * ("run", "lobby"). Never throws on a network failure: degrading is the contract.
 */
export async function checkPlace({ apiKey, universeId, placeId, label, force }) {
  const live = await liveRevision(apiKey, placeId);
  const result = decide({ recorded: recordedFor(universeId, placeId), live, force });
  const name = `${label} (place ${placeId})`;
  switch (result.verdict) {
    case "ok":
      console.log(`place-version: ${name} unchanged since this clone last saw it - ${result.detail}`);
      break;
    case "no-baseline":
      console.warn(
        `place-version: WARNING ${name} has no recorded baseline on this clone, so unpulled Studio edits cannot be detected (${result.detail}).\n` +
          `               Continuing; the live version is recorded after the publish. To be safe, 'make pull PLACE=${label}' from the live place first.`,
      );
      break;
    case "unreadable":
      console.warn(`place-version: WARNING could not read the live version of ${name}: ${result.detail}. Publishing without the Studio-edit guard.`);
      break;
    case "rolled-back":
      console.warn(`place-version: WARNING ${name}: ${result.detail} (a rollback in Creator Hub?). Continuing.`);
      break;
    case "forced":
      console.warn(`place-version: FORCE=1 - overwriting ${name}: ${result.detail}`);
      break;
    case "blocked":
      console.error(
        `place-version: REFUSING to publish over ${name}.\n` +
          `  ${result.detail}.\n` +
          `  Somebody saved or published to it since. If that was Studio work, bring it in first:\n` +
          `      save it from Studio, then  make pull PLACE=${label}\n` +
          `  If it was a CI publish of a commit you already have, or the work is disposable,\n` +
          `  rerun with FORCE=1.`,
      );
      break;
  }
  return { proceed: result.verdict !== "blocked", verdict: result.verdict };
}

/** Remembers the live revision as the one this clone has now seen. Returns false when unreadable. */
export async function recordPlace({ apiKey, universeId, placeId, label, via }) {
  const live = await liveRevision(apiKey, placeId);
  if (!live.ok) {
    console.warn(`place-version: ${label} (place ${placeId}) version not recorded: ${live.reason}`);
    return false;
  }
  writeRecord(universeId, placeId, { revision: live.revision, via, at: new Date().toISOString(), label });
  console.log(`place-version: recorded ${label} (place ${placeId}) at revision ${live.revision} (${via})`);
  return true;
}
