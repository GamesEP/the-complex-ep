#!/usr/bin/env python3
"""Reads the diagnostics ring buffer out of a published game. Run through scripts/fetch-logs.sh,
which owns the usage text and loads .env; see docs/telemetry.md.

A server's entry carries no age in the key list, so "newest" cannot be read off the listing:
every candidate entry is fetched (8 at a time) and ordered by when its server last wrote it - the
payload's own `wrote`, else the entry's version-created header. That is one request per server
kept under the key prefix, and it is the price of an answer that is actually the newest one.
"""
import argparse
import concurrent.futures
import datetime
import json
import os
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

API = "https://apis.roblox.com/datastores/v1/universes"


def fail(message, hint=None):
    print(f"error: {message}", file=sys.stderr)
    if hint:
        print(f"hint: {hint}", file=sys.stderr)
    sys.exit(1)


class Client:
    def __init__(self, key, universe, store):
        self.key, self.universe, self.store = key, universe, store

    # Open Cloud answers 403 for both "wrong key" and "right key, missing scope", so the message
    # says which one to check rather than guessing.
    def get(self, path, params):
        url = f"{API}/{self.universe}/standard-datastores/datastore/{path}?{urllib.parse.urlencode(params)}"
        request = urllib.request.Request(url, headers={"x-api-key": self.key})
        for attempt in range(3):
            try:
                with urllib.request.urlopen(request, timeout=30) as response:
                    return response.read(), response.headers
            except urllib.error.HTTPError as error:
                body = error.read().decode("utf-8", "replace")
                if error.code == 429 and attempt < 2:
                    time.sleep(2 * (attempt + 1))
                    continue
                print(body, file=sys.stderr)
                hint = None
                if error.code == 403:
                    hint = f"the key needs the universe-datastores:read scope on universe {self.universe}"
                elif error.code == 404:
                    hint = (
                        f"no '{self.store}' datastore yet - nothing has faulted, or the place has not "
                        "run since LogSink shipped"
                    )
                fail(f"Open Cloud returned {error.code}", hint)
            except urllib.error.URLError as error:
                fail(f"could not reach Open Cloud: {error.reason}")

    # Follows `nextPageCursor`: Open Cloud hands back a short first page and a cursor long before
    # `limit` is reached, so one request lists a fraction of the servers and says nothing about it.
    def keys(self, prefix):
        found, cursor = [], ""
        while True:
            params = {"datastoreName": self.store, "prefix": prefix, "limit": 100}
            if cursor:
                params["cursor"] = cursor
            body, _ = self.get("entries", params)
            page = json.loads(body)
            found += [k["key"] for k in page.get("keys", [])]
            cursor = page.get("nextPageCursor") or ""
            if not cursor:
                return found

    def entry(self, key):
        body, headers = self.get("entries/entry", {"datastoreName": self.store, "entryKey": key})
        data = json.loads(body)
        when = data.get("wrote")
        if not when:
            stamp = headers.get("roblox-entry-version-created-time", "")[:19]
            try:
                when = datetime.datetime.fromisoformat(stamp).replace(tzinfo=datetime.timezone.utc).timestamp()
            except ValueError:
                when = 0
        return {"key": key, "raw": body.decode("utf-8"), "data": data, "when": when}


def stamp(t):
    return datetime.datetime.fromtimestamp(t).strftime("%Y-%m-%d %H:%M:%S") if t else "?"


def has_area(data, area):
    return any(c.get("key", "").startswith(area + "/") for c in data.get("causes") or []) or any(
        e.get("kind") == "fault" and e.get("area") == area for e in data.get("tail") or []
    )


def render(item, area):
    d, key = item["data"], item["key"]
    print(f"\n=== {key} " + "=" * max(0, 60 - len(key)))
    print(f"  place {d.get('place')} v{d.get('version')}  studio={d.get('studio')}  players={d.get('players')}")
    # Which universe and which commit. PlaceVersion counts publishes and maps to no source, so
    # these are what tie a fault to a diff - see docs/environments.md.
    print(f"  {d.get('environment', '?')}  {d.get('branch', '?')} {d.get('commit', '?')}")
    print(f"  up since {stamp(d.get('started'))}, written {stamp(d.get('wrote'))}")
    if area:
        print(f"  (area '{area}' only)")

    causes = [c for c in d.get("causes") or [] if not area or c.get("key", "").startswith(area + "/")]
    if causes:
        print(f"\n  distinct causes ({len(causes)}), worst first:")
        for c in sorted(causes, key=lambda c: -c.get("count", 0)):
            print(f"    {c.get('count'):>7} x  {c.get('key')}")
            if c.get("fields"):
                print(f"              {c['fields']}")
            if c.get("detail"):
                print(f"              {c['detail']}")
    else:
        print("\n  no faults recorded")

    # Under --area only faults carry an area; the warnings and errors LogSink mirrors from the
    # console have none, so they are hidden rather than guessed at.
    tail = [e for e in d.get("tail") or [] if not area or (e.get("kind") == "fault" and e.get("area") == area)]
    if tail:
        print(f"\n  tail ({len(tail)} newest):")
        for e in tail:
            mark = {"error": "E", "warn": "W", "fault": "F"}.get(e.get("kind"), "?")
            label = f"{e.get('area')}/{e.get('code')}" if e.get("kind") == "fault" else ""
            n = f" (x{e['count']})" if e.get("count", 1) > 1 else ""
            print(f"    {stamp(e.get('t'))} {mark} {label}{n} {e.get('detail', '')}")
            if e.get("fields"):
                print(f"        {e['fields']}")


def main():
    ap = argparse.ArgumentParser(add_help=False)
    mode = ap.add_mutually_exclusive_group()
    mode.add_argument("--list", action="store_true")
    mode.add_argument("--all", action="store_true")
    mode.add_argument("--key")
    ap.add_argument("--raw", action="store_true")
    ap.add_argument("--since", type=float, metavar="MINUTES")
    ap.add_argument("--area")
    args = ap.parse_args()

    api_key, universe = os.environ.get("ROBLOX_API_KEY"), os.environ.get("ROBLOX_UNIVERSE_ID")
    missing = [n for n, v in (("ROBLOX_API_KEY", api_key), ("ROBLOX_UNIVERSE_ID", universe)) if not v]
    if missing:
        print(f"error: missing in the environment: {' '.join(missing)}", file=sys.stderr)
        print("       export them, or put them in .env (gitignored). The key needs the", file=sys.stderr)
        print("       universe-datastores:read scope - the publish key only has places:write.", file=sys.stderr)
        sys.exit(1)

    prefix = os.environ.get("DIAG_PREFIX", "server_")
    client = Client(api_key, universe, os.environ.get("DIAG_STORE", "Diagnostics"))

    if args.key:
        items = [client.entry(args.key)]
    else:
        keys = client.keys(prefix)
        if not keys:
            print(f"no diagnostics keys under '{prefix}' - nothing has faulted yet")
            return
        if len(keys) > 20:
            print(f"reading {len(keys)} servers to find the newest...", file=sys.stderr)
        with concurrent.futures.ThreadPoolExecutor(max_workers=8) as pool:
            items = list(pool.map(client.entry, keys))
        items.sort(key=lambda i: i["when"], reverse=True)
        if args.since is not None:
            cutoff = time.time() - args.since * 60
            items = [i for i in items if i["when"] >= cutoff]
        if args.area:
            items = [i for i in items if has_area(i["data"], args.area)]
        if not items:
            wanted = " and ".join(
                part
                for part in (
                    f"written in the last {args.since:g} min" if args.since is not None else "",
                    f"with a '{args.area}' record" if args.area else "",
                )
                if part
            )
            print(f"no server {wanted or 'found'}")
            return
        if not (args.list or args.all):
            items = items[:1]

    for item in items:
        if args.list:
            d = item["data"]
            print(
                f"{item['key']}  written {stamp(item['when'])}  place {d.get('place')}  "
                f"{d.get('environment', '?')} {d.get('commit', '?')}  players={d.get('players')}"
            )
        elif args.raw:
            print(item["raw"])
        else:
            render(item, args.area)


if __name__ == "__main__":
    main()
