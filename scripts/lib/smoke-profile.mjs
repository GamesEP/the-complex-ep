/**
 * What the servers' records say about the saved profile during a smoke trip (docs/places.md,
 * "The smoke test"). Pure: it takes the diagnostics payloads already read and answers checks.
 *
 * "Before" and "after" are places in a server's tail, not times: records only have whole seconds.
 *
 * Each leg raises the profile's `revision` by 1 without saving, so the next server only sees it if
 * the save made on leaving arrived: n in the first Lobby, n+1 in the Run, n+2 in the final Lobby.
 */

export const field = (entry, name) => new RegExp(`(?:^|\\s)${name}=(\\S+)`).exec(entry?.fields ?? "")?.[1];

/** The faults of one area in a server's tail, leaving out those older than this run. */
export function faults(server, area, sinceSec) {
  return (server?.tail ?? []).filter((e) => e.kind === "fault" && e.area === area && e.t >= sinceSec);
}

const isAnswer = (e) => e.area === "persistence" && (e.code === "loaded" || e.code === "load-failed");

/** `departure` is the code recorded as the player is sent on; the final Lobby has none. */
function visit(label, records, departure) {
  const last = (match) => records.findLast(match);
  const lostAt = records.findIndex((e) => e.area === "persistence" && e.code === "session-lost");
  const departedAt = records.findLastIndex((e) => e.area === "travel" && e.code === departure);
  return {
    label,
    answer: last(isAnswer),
    lost: records[lostAt],
    lostLeaving: departedAt >= 0 && lostAt > departedAt,
    raise: last((e) => e.area === "travel" && /^smoke-(not-)?raised$/.test(e.code)),
  };
}

/**
 * The three visits of the player who made this trip. `servers` is { lobby1, run, lobby2 }, payloads
 * or null. Returns null when no record says who that player is.
 */
export function profileTrail(servers, sinceSec) {
  // The Run server is private to this trip; other people, and other smoke tests, share the Lobby.
  const armed =
    faults(servers.run, "travel", sinceSec).findLast((e) => e.code === "smoke-run-armed") ??
    faults(servers.lobby1, "travel", sinceSec).findLast((e) => e.code === "smoke-armed");
  const userId = field(armed, "userId");
  if (!userId) return null;

  const recordsOf = (server) =>
    (server?.tail ?? []).filter(
      (e) => e.kind === "fault" && (e.area === "travel" || e.area === "persistence") && e.t >= sinceSec && field(e, "userId") === userId,
    );
  let first = recordsOf(servers.lobby1);
  let final = recordsOf(servers.lobby2);
  if (servers.lobby1 && servers.lobby1.job === servers.lobby2?.job) {
    // Both visits in one server: the second starts at the profile answer that follows the launch.
    const all = final;
    const launch = all.findLastIndex((e) => e.code === "smoke-launch");
    const back = launch < 0 ? -1 : all.findLastIndex((e, i) => i > launch && isAnswer(e));
    first = back < 0 ? all : all.slice(0, back);
    final = back < 0 ? [] : all.slice(back);
  }
  return {
    userId,
    visits: [
      visit("first Lobby", first, "smoke-launch"),
      visit("Run", recordsOf(servers.run), "smoke-return"),
      visit("final Lobby", final),
    ],
  };
}

const revisionOf = (v) => (v.answer?.code === "loaded" ? Number(field(v.answer, "revision")) : NaN);
const loadMsOf = (v) => (v.answer?.code === "loaded" ? field(v.answer, "loadMs") : undefined);

/** `{ checks: [{ name, ok, detail }], loads: [text per visit] }` for a trail from `profileTrail`. */
export function profileReport(trail) {
  if (!trail) {
    const detail = "no smoke-armed record says which player to look for";
    return { checks: [{ name: "Saved profile followed the player", ok: false, detail }], loads: [] };
  }
  const checks = [];
  const loads = [];
  const add = (name, ok, detail = "") => checks.push({ name, ok, detail });
  const { userId, visits } = trail;

  // Whether the server after `visits[i]` loaded the change made in it.
  const carried = (i) => visits[i].raise?.code === "smoke-raised" && revisionOf(visits[i + 1]) === revisionOf(visits[i]) + 1;

  for (const [i, v] of visits.entries()) {
    const revision = revisionOf(v);
    let detail = `revision ${revision}, loadMs=${loadMsOf(v)}`;
    if (!v.answer) detail = `no persistence/loaded for user ${userId} in that server`;
    else if (v.answer.code === "load-failed") detail = `load-failed (${field(v.answer, "reason")}): ${v.answer.detail}`;
    else if (!Number.isFinite(revision)) detail = "persistence/loaded has no revision";
    add(`${v.label} loaded the saved profile`, Number.isFinite(revision), detail);
    // The next server may ask for the profile before this one sees the player leave. This one then
    // saves, releases and records `session-lost`: a normal handover, if the change arrived.
    const handedOver = v.lostLeaving && carried(i);
    if (v.lost && !handedOver) {
      const when = v.lostLeaving ? "while leaving, and the change did not arrive" : "while the player was still there";
      add(`${v.label} kept the profile`, false, `session-lost ${when}: ${v.lost.detail}`);
    }
    loads.push(`${v.label} ${loadMsOf(v) ?? "n/a"}${v.lost && handedOver ? " (released on request)" : ""}`);
  }

  for (const i of [0, 1]) {
    const [from, to] = [visits[i], visits[i + 1]];
    const raised = from.raise?.code === "smoke-raised";
    const why = from.raise ? from.raise.detail : "no travel/smoke-raised record";
    add(`${from.label} changed the profile before leaving`, raised, raised ? "" : why);

    const [before, after] = [revisionOf(from), revisionOf(to)];
    if (!raised || !Number.isFinite(before) || !Number.isFinite(after)) continue; // already failed above
    const ok = carried(i);
    add(
      `${from.label} -> ${to.label} carried the change`,
      ok,
      ok
        ? `revision ${before} -> ${after}`
        : `the ${to.label} loaded revision ${after}, expected ${before + 1}: ` +
            (after === before ? `the save made on leaving the ${from.label} did not arrive` : "something else wrote the profile, or an older save came back"),
    );
  }
  return { checks, loads };
}
