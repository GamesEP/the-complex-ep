#!/usr/bin/env bash
# Pulls the diagnostics ring buffer out of a published game and prints it.
#
# Roblox gives you no server log file. A published server's `print` and `warn` never reach any
# player's log — the server runs on Roblox's machines — and F9 only shows you what is happening
# while you happen to be standing in the game. So the server keeps its own ring buffer in a
# DataStore (src/server/features/telemetry/LogSink.luau) and this reads it back out through
# Open Cloud, which is the one door into a live universe that does not involve being in it.
#
# One key per server, so listing the keys is listing the servers that have faulted.
#
#   make logs                  the newest server's buffer
#   make logs ARGS="--list"    every server key, newest first, with when it last wrote
#   make logs ARGS="--all"     every server's buffer, newest first
#   make logs ARGS="--key server_abc123"
#   make logs ARGS="--raw"     the JSON, for jq
#   make logs ARGS="--since 30"        only servers that wrote in the last 30 minutes
#   make logs ARGS="--area travel"     only servers with a travel/* record, and only those records
#
# Filters narrow the set of servers first, so "newest" is the newest server that matches them.
# "Newest" is by when each server last wrote its buffer, read from the entries themselves: the key
# list has no timestamps, so every server's entry is fetched (8 at a time) to order them.
#
# Credentials come from the environment, the same two the publish workflow uses:
#
#   ROBLOX_API_KEY        an Open Cloud key with **universe-datastores:read**
#   ROBLOX_UNIVERSE_ID    the universe the place belongs to
#
# The publish key is scoped `universe-places:write` and will get a 403 here — add the datastore
# read scope to it, or make a second key. Keep it out of the repo: export it from your shell, or
# put it in .env, which is gitignored and sourced below if present.
set -euo pipefail

cd "$(dirname "$0")/.."
# ENV_FILE=<path> names another credentials file (a worktree has no .env of its own).
ENV_FILE="${ENV_FILE:-.env}"
[ -f "$ENV_FILE" ] && set -a && . "$ENV_FILE" && set +a

case "${1:-}" in
	-h|--help) sed -n '2,/^set -euo/p' "$0" | sed '$d' | sed 's/^# \{0,1\}//'; exit 0 ;;
esac

# The work is in Python (urllib, a thread pool, argparse): the newest-first ordering needs one
# request per server and a few lines of date handling that are not worth doing in bash.
exec python3 scripts/lib/fetch_logs.py "$@"
