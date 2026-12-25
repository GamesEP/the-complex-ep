#!/usr/bin/env node
/**
 * The teleport smoke test, end to end, on the develop universe (docs/places.md#the-smoke-test).
 *
 *   make smoke-teleport              (after `make publish-dev`: it tests what is published)
 *
 * Launches a real Roblox client (Sober, Linux only) at the dev Lobby with the smoke launch data.
 * The published Lobby launches that player's solo party after a delay, the Run it lands in sends
 * them back after another (src/server/features/travel/SmokeService.luau), and this script:
 *
 *   1. reads Sober's stdout for the Lobby join, the teleport, the Run join, the teleport back,
 *      and the second Lobby join, each with its own timeout - a stage that never happens fails
 *      the run instead of hanging it;
 *   2. reads the `travel/*` and `persistence/*` records of those exact servers back out of the
 *      diagnostics DataStore (scripts/fetch-logs.sh). After a complete trip the client stays in the
 *      final Lobby meanwhile: leaving before the profile has loaded would cancel the load;
 *   3. kills Sober, always, including on Ctrl+C;
 *   4. prints a pass/fail summary with the trip time, and whether the saved profile crossed both
 *      teleports (scripts/lib/smoke-profile.mjs).
 *
 * Exit 0 only when every check passed. Needs ROBLOX_API_KEY with universe-datastores:read in the
 * environment or .env, and a graphical session Sober can open a window in. If Sober shows an
 * OS permission prompt (KDE "Remote Control") nobody is there to approve it: the first stage
 * times out and says so.
 */
import { execFileSync, spawn, spawnSync } from "node:child_process";
import { join } from "node:path";
import { ROOT, developmentRow, loadEnv } from "./lib/dev-env.mjs";
import { faults, field, profileReport, profileTrail } from "./lib/smoke-profile.mjs";

// SMOKE_TIMEOUT_SCALE=0.05 shrinks every timeout, to watch the failure path without waiting for it.
const SECONDS = 1000 * (Number(process.env.SMOKE_TIMEOUT_SCALE) || 1);
// Per stage, measured from the previous one. The Lobby launches `SMOKE_LAUNCH_DELAY` (12 s)
// after the join and the Run returns `SMOKE_RETURN_DELAY` (20 s) after arrival, or later if the
// profile is still loading (60 s from the join at most, `PROFILE_LOAD_SECONDS`); the rest is
// Roblox starting servers, the client loading, and slack.
const STAGE_TIMEOUT = {
  lobbyJoin: 240 * SECONDS, // includes Sober starting and the client downloading
  toRun: 90 * SECONDS,
  runJoin: 120 * SECONDS,
  toLobby: 90 * SECONDS,
  lobbyBack: 120 * SECONDS,
};
const LOG_TIMEOUT = 150 * SECONDS; // servers flush on shutdown; the Run's lasts until the player left
const FLUSH_WAIT = 30 * SECONDS; // DIAG_FLUSH_SECONDS (20 s) and slack
const SOBER = "org.vinegarhq.Sober";
const LAUNCH_DATA = "smoke-teleport"; // SmokePlan.LAUNCH_DATA

if (process.platform !== "linux") {
  console.error("smoke-teleport: Linux only - it drives Sober, the Roblox client for Linux.");
  process.exit(1);
}

loadEnv();
const dev = developmentRow();
const universeId = process.env.ROBLOX_UNIVERSE_ID || dev.universeId;
if (universeId !== dev.universeId) {
  console.error(`smoke-teleport: universe ${universeId} is not the development universe (${dev.universeId}); this test never runs against anything else.`);
  process.exit(1);
}
if (!process.env.ROBLOX_API_KEY) {
  console.error("smoke-teleport: ROBLOX_API_KEY is not set (environment or .env); it is needed to read the servers' records back.");
  process.exit(1);
}
if (spawnSync("flatpak", ["info", SOBER], { stdio: "ignore" }).status !== 0) {
  console.error(`smoke-teleport: ${SOBER} is not installed (flatpak info failed).`);
  process.exit(1);
}

const lobbyPlace = dev.lobbyPlaceId;
const runPlace = dev.runPlaceId;
const t0 = Date.now();
const stamp = () => `[+${((Date.now() - t0) / 1000).toFixed(1).padStart(6)}s]`;
const events = []; // { kind: "join" | "teleport", t, jobId?, placeId?, line }
const waiters = [];
let soberExit = null;

function kill() {
  spawnSync("flatpak", ["kill", SOBER], { stdio: "ignore" });
}
process.on("SIGINT", () => {
  kill();
  process.exit(130);
});

// Sober prints three `doTeleport:` lines (url, ticket, joinScriptUrl) for one teleport, and the
// last carries the player's name and join ticket: count the burst once and never echo the lines.
const TELEPORT_BURST_MS = 3000;

function onLine(line) {
  const join = /Joining game '([0-9a-fA-F-]{36})' place (\d+)/.exec(line);
  const teleport = /doTeleport/.test(line);
  if (!join && !teleport) return;
  const now = Date.now();
  if (teleport && events.some((e) => e.kind === "teleport" && now - e.t < TELEPORT_BURST_MS)) return;
  const event = join
    ? { kind: "join", t: now, jobId: join[1], placeId: join[2] }
    : { kind: "teleport", t: now };
  events.push(event);
  console.log(`${stamp()} client: ${join ? `joined place ${event.placeId}, server ${event.jobId}` : "teleporting (doTeleport)"}`);
  for (const waiter of [...waiters]) waiter.check();
}

/** Resolves with the first event after `after` that `match` accepts, or null on timeout/exit. */
function waitFor(match, after, timeoutMs) {
  return new Promise((resolve) => {
    const check = () => {
      const found = events.find((e) => e.t > after && match(e));
      if (found) return done(found);
      if (soberExit !== null) return done(null);
      return false;
    };
    const timer = setTimeout(() => done(null), timeoutMs);
    const waiter = { check };
    function done(value) {
      clearTimeout(timer);
      waiters.splice(waiters.indexOf(waiter), 1);
      resolve(value);
      return true;
    }
    waiters.push(waiter);
    check();
  });
}

function startSober() {
  const uid = process.getuid?.() ?? 1000;
  const env = {
    ...process.env,
    // Without these Sober crashes on start (docs: vinegar-studio-file-sandbox memory).
    WAYLAND_DISPLAY: process.env.WAYLAND_DISPLAY || "wayland-1",
    DISPLAY: process.env.DISPLAY || ":0",
    XDG_RUNTIME_DIR: process.env.XDG_RUNTIME_DIR || `/run/user/${uid}`,
    XDG_SESSION_TYPE: process.env.XDG_SESSION_TYPE || "wayland",
  };
  const url = `roblox://experiences/start?placeId=${lobbyPlace}&launchData=${LAUNCH_DATA}`;
  console.log(`${stamp()} launching ${SOBER} at ${url}`);
  const child = spawn("flatpak", ["run", SOBER, url], { env, stdio: ["ignore", "pipe", "pipe"] });
  for (const stream of [child.stdout, child.stderr]) {
    let pending = "";
    stream.on("data", (chunk) => {
      pending += chunk.toString();
      const lines = pending.split("\n");
      pending = lines.pop();
      lines.forEach(onLine);
    });
  }
  child.on("exit", (code) => {
    soberExit = code ?? -1;
    waiters.forEach((w) => w.check());
  });
  return child;
}

const checks = []; // { name, ok, detail }
const check = (name, ok, detail = "") => checks.push({ name, ok, detail });

async function driveClient() {
  const isPlace = (id) => (e) => e.kind === "join" && e.placeId === id;
  const lobby1 = await waitFor(isPlace(lobbyPlace), 0, STAGE_TIMEOUT.lobbyJoin);
  check("client joined the Lobby", !!lobby1, lobby1 ? `job ${lobby1.jobId}` : "no join within the timeout - if a KDE permission prompt (Remote Control) is open, a person has to approve it");
  if (!lobby1) return {};

  const tp1 = await waitFor((e) => e.kind === "teleport", lobby1.t, STAGE_TIMEOUT.toRun);
  check("Lobby launched the party (client sent to teleport)", !!tp1, tp1 ? "" : "no teleport - is the Lobby with SmokeService published? (make publish-dev)");
  if (!tp1) return { lobby1 };

  const run = await waitFor(isPlace(runPlace), tp1.t, STAGE_TIMEOUT.runJoin);
  check("client joined the Run", !!run, run ? `job ${run.jobId}` : "no Run join after the teleport");
  if (!run) return { lobby1, tp1 };

  const tp2 = await waitFor((e) => e.kind === "teleport", run.t, STAGE_TIMEOUT.toLobby);
  check("Run sent the party back (client sent to teleport)", !!tp2, tp2 ? "" : "no return teleport");
  if (!tp2) return { lobby1, tp1, run };

  const lobby2 = await waitFor(isPlace(lobbyPlace), tp2.t, STAGE_TIMEOUT.lobbyBack);
  check("client rejoined the Lobby", !!lobby2, lobby2 ? `job ${lobby2.jobId}${lobby2.jobId === lobby1.jobId ? " (same server as the first)" : ""}` : "no Lobby join after the return");
  return { lobby1, tp1, run, tp2, lobby2 };
}

function readServer(jobId) {
  try {
    const out = execFileSync(join(ROOT, "scripts/fetch-logs.sh"), ["--key", `server_${jobId}`, "--raw"], {
      encoding: "utf8",
      stdio: ["ignore", "pipe", "ignore"],
    });
    return JSON.parse(out);
  } catch {
    return null;
  }
}

// Every travel record this server made during this run, from the tail (which keeps each
// occurrence and its fields) - the cause list only keeps the newest fields per code. Lobby servers
// are reused between runs, so a record older than this script's start is somebody else's pass.
const startedAtSec = Math.floor(t0 / 1000) - 5;
const travelRecords = (server) => faults(server, "travel", startedAtSec);
const hasTravel = (wanted) => (server) => wanted.every((code) => travelRecords(server).some((e) => e.code === code));

/** Reads a server's entry until `ready(server)`, or until LOG_TIMEOUT. */
async function recordsFor(jobId, ready) {
  const deadline = Date.now() + LOG_TIMEOUT;
  let server = null;
  while (Date.now() < deadline) {
    server = readServer(jobId) ?? server;
    if (server && ready(server)) return server;
    await new Promise((r) => setTimeout(r, 5 * SECONDS));
  }
  return server; // whatever there is: the checks below say what is missing
}

const LOBBY_CODES = ["smoke-armed", "smoke-launch"];
const RUN_CODES = ["arrived", "smoke-run-armed", "smoke-return"];

async function readServers({ lobby1, run, tp2, lobby2 }) {
  const servers = { lobby1: null, run: null, lobby2: null };
  if (!lobby1) return servers;
  console.log(`${stamp()} reading the servers' records (up to ${LOG_TIMEOUT / SECONDS}s each)...`);
  servers.lobby1 = await recordsFor(lobby1.jobId, hasTravel(LOBBY_CODES));
  if (run) servers.run = await recordsFor(run.jobId, hasTravel(RUN_CODES));
  if (!lobby2) return servers;

  const sameLobby = lobby2.jobId === lobby1.jobId;
  servers.lobby2 = await recordsFor(lobby2.jobId, (server) => {
    const trail = profileTrail({ ...servers, lobby1: sameLobby ? server : servers.lobby1, lobby2: server }, startedAtSec);
    return !trail || !!trail.visits[2].answer; // no trail: nobody to wait for
  });
  // Read the first two again: what a server recorded as the player left it is flushed later.
  await new Promise((r) => setTimeout(r, Math.max(0, tp2.t + FLUSH_WAIT - Date.now())));
  servers.lobby1 = (sameLobby ? servers.lobby2 : readServer(lobby1.jobId)) ?? servers.lobby1;
  servers.run = readServer(run.jobId) ?? servers.run;
  return servers;
}

// `retried`: a failed trip that a later attempt made good is the retry doing its job, so it is
// reported and passes.
function checkServer(label, jobId, server, wanted, retried = false) {
  const records = travelRecords(server);
  const codes = records.map((e) => e.code);
  for (const code of wanted) {
    check(`${label} server recorded travel/${code}`, codes.includes(code), server ? "" : `no diagnostics entry for server_${jobId} (it flushes on shutdown)`);
  }
  const bad = records.filter((e) => /failed/.test(e.code));
  const what = bad.map((e) => `${e.code}: ${e.detail}`).join("; ");
  check(`${label} server recorded no travel failure`, bad.length === 0 || retried, bad.length > 0 && retried ? `worked after a retry - ${what}` : what);
  return records;
}

console.log(`${stamp()} smoke-teleport: dev universe ${universeId}, Lobby ${lobbyPlace}, Run ${runPlace}`);
kill(); // a Sober left running would take the deep link into its own state
const sober = startSober();
let outcome = {};
let servers = {};
try {
  outcome = await driveClient();
  if (!outcome.lobby2) kill();
  servers = await readServers(outcome);
} finally {
  kill();
  await new Promise((resolve) => (soberExit !== null ? resolve() : (sober.once("exit", resolve), setTimeout(resolve, 10 * SECONDS))));
  console.log(`${stamp()} Sober closed`);
}

let tripMs = null;
let profile = { checks: [], loads: [] };
if (outcome.lobby1) checkServer("Lobby", outcome.lobby1.jobId, servers.lobby1, LOBBY_CODES);
if (outcome.run) {
  const records = checkServer("Run", outcome.run.jobId, servers.run, RUN_CODES, !!outcome.lobby2);
  tripMs = Number(field(records.find((e) => e.code === "arrived"), "tripMs"));
  if (!Number.isFinite(tripMs)) tripMs = null;
  check("Run measured the trip (tripMs)", tripMs !== null, tripMs === null ? "no travel/arrived with a tripMs" : `${tripMs} ms`);
}
if (outcome.lobby2) {
  profile = profileReport(profileTrail(servers, startedAtSec));
  checks.push(...profile.checks);
}

console.log("\nsmoke-teleport summary");
for (const c of checks) console.log(`  ${c.ok ? "PASS" : "FAIL"}  ${c.name}${c.detail ? `  - ${c.detail}` : ""}`);

const { lobby1, tp1, run, tp2, lobby2 } = outcome;
const leg = (from, to) => (from && to ? `${((to.t - from.t) / 1000).toFixed(1)} s` : "n/a");
// Sober prints the teleport line as the join begins, so "teleport -> join" is ~0 by construction;
// the legs that mean something are the dwell times, and the trip itself is the server's tripMs.
console.log("\nclient-observed timings (Sober stdout; the teleport line is printed as the join starts)");
console.log(`  Lobby join -> teleport      ${leg(lobby1, tp1)}   (launch delay + the Lobby->Run trip)`);
console.log(`  Run join -> return teleport ${leg(run, tp2)}   (return delay + the Run->Lobby trip)`);
console.log(`  server-measured Lobby->Run  ${tripMs === null ? "n/a" : `tripMs=${tripMs}`}   (Lobby send to Run join, the real trip)`);
console.log(`  profile loadMs              ${profile.loads.join(", ") || "n/a"}`);
console.log(`  jobs: lobby ${lobby1?.jobId ?? "-"}  run ${run?.jobId ?? "-"}  lobby again ${lobby2?.jobId ?? "-"}`);

const failed = checks.filter((c) => !c.ok);
console.log(failed.length === 0 ? "\nPASS - Lobby -> Run -> Lobby teleported, and the saved profile followed." : `\nFAIL - ${failed.length} of ${checks.length} checks failed.`);
process.exit(failed.length === 0 ? 0 : 1);
