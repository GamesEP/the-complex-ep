/**
 * What `scripts/studio-mcp.mjs` changes between an MCP client and StudioMCP.exe. Everything else
 * passes through byte for byte. Two faults in Roblox's server, both seen as "the Studio MCP will
 * not connect"; see docs/testing.md ("When the Studio MCP will not connect").
 *
 *  1. Once it has seen a `server/discover` probe it answers every later `initialize` with
 *     2026-07-28, whatever version was asked for. A client that probes, gives up while Wine is
 *     still starting and falls back to `initialize` then rejects the server. So the probe never
 *     reaches it: "method not found" is how a server says "use initialize", and that path works.
 *  2. With no Studio open it holds `tools/list` for 10 s, longer than clients wait (5 to 10 s).
 *     So an empty list goes out first, and a `list_changed` follows if tools turn up.
 */
export const TOOLS_DEADLINE_MS = 4_000;

const METHOD_NOT_FOUND = -32601;

function parse(line) {
  try {
    return JSON.parse(line);
  } catch {
    return null;
  }
}

/** `toClient` and `toServer` each take one line without its newline. `timers` is for the test. */
export function createBridge({ toClient, toServer, timers = globalThis, deadlineMs = TOOLS_DEADLINE_MS }) {
  const waiting = new Map(); // tools/list id -> its timer
  const answered = new Set(); // tools/list ids already given an empty list
  const send = (message) => toClient(JSON.stringify({ jsonrpc: "2.0", ...message }));

  const settle = (id) => {
    timers.clearTimeout(waiting.get(id));
    return waiting.delete(id);
  };

  return {
    fromClient(line) {
      const message = parse(line);
      if (message?.method === "server/discover" && message.id != null) {
        send({ id: message.id, error: { code: METHOD_NOT_FOUND, message: "server/discover" } });
        return;
      }
      if (message?.method === "tools/list" && message.id != null) {
        const { id } = message;
        waiting.set(id, timers.setTimeout(() => {
          waiting.delete(id);
          answered.add(id);
          send({ id, result: { tools: [] } });
        }, deadlineMs));
      } else if (message?.method === "notifications/cancelled") {
        settle(message.params?.requestId);
      }
      toServer(line);
    },

    fromServer(line) {
      const message = parse(line);
      if (message?.id != null && message.method === undefined) {
        settle(message.id);
        // Already answered: a second reply to one id is a protocol error, so only say "ask again".
        if (answered.delete(message.id)) {
          if (message.result?.tools?.length) send({ method: "notifications/tools/list_changed" });
          return;
        }
      }
      toClient(line);
    },

    close() {
      for (const id of [...waiting.keys()]) settle(id);
    },
  };
}

export function selfTest() {
  const run = (script) => {
    const client = [];
    const server = [];
    const pending = new Map();
    let next = 1;
    const bridge = createBridge({
      toClient: (line) => client.push(line),
      toServer: (line) => server.push(line),
      timers: {
        setTimeout: (fn) => (pending.set(next, fn), next++),
        clearTimeout: (handle) => pending.delete(handle),
      },
    });
    script(bridge, () => {
      for (const [handle, fn] of [...pending]) {
        pending.delete(handle);
        fn();
      }
    });
    return { client, server };
  };
  const eq = (got, want, what) => {
    const [a, b] = [JSON.stringify(got), JSON.stringify(want)];
    if (a !== b) throw new Error(`${what}: expected ${b}, got ${a}`);
  };
  const list = '{"jsonrpc":"2.0","id":0,"method":"tools/list"}';
  const empty = '{"jsonrpc":"2.0","id":0,"result":{"tools":[]}}';
  const full = '{"jsonrpc":"2.0","id":0,"result":{"tools":[{"name":"script_read"}]}}';
  const changed = '{"jsonrpc":"2.0","method":"notifications/tools/list_changed"}';

  const probe = run((b) => b.fromClient('{"jsonrpc":"2.0","id":"p","method":"server/discover"}'));
  eq(probe.server, [], "the probe never reaches the server");
  eq(JSON.parse(probe.client[0]).error.code, METHOD_NOT_FOUND, "the probe is refused");

  const init = '{ "id":1, "method":"initialize" }';
  eq(run((b) => b.fromClient(init)).server, [init], "anything else passes through untouched");

  const prompt = run((b, expire) => (b.fromClient(list), b.fromServer(full), expire()));
  eq(prompt, { client: [full], server: [list] }, "a prompt tools/list is the server's own");

  const late = run((b, expire) => (b.fromClient(list), expire(), b.fromServer(full)));
  eq(late.client, [empty, changed], "late tools become list_changed, never a second reply");

  const none = run((b, expire) => (b.fromClient(list), expire(), b.fromServer(empty)));
  eq(none.client, [empty], "a late empty list says nothing");

  const cancel = '{"jsonrpc":"2.0","method":"notifications/cancelled","params":{"requestId":0}}';
  const cancelled = run((b, expire) => (b.fromClient(list), b.fromClient(cancel), expire()));
  eq(cancelled.client, [], "a cancelled request gets no reply");
}
