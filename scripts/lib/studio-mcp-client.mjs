#!/usr/bin/env node
/**
 * Zero-dependency Node ESM JSON-RPC client wrapping `scripts/studio-mcp.mjs`.
 *
 * Enforces the Rojo sync protocol from `docs/testing.md`:
 *   1. Stop Play (`start_stop_play(false)`)
 *   2. Confirm the Edit DataModel holds the expected synced script marker (`script_grep`)
 *   3. Start Play (`start_stop_play(true)`) and wait for Client + Server DataModels
 */
import { spawn } from "node:child_process";

const DEFAULT_TIMEOUT_MS = 30_000;

export function extractText(result) {
  if (!result) return "";
  if (Array.isArray(result.content)) {
    return result.content
      .map((item) => (typeof item?.text === "string" ? item.text : JSON.stringify(item)))
      .join("\n");
  }
  return typeof result === "string" ? result : JSON.stringify(result);
}

function sleep(ms) {
  return new Promise((resolve) => setTimeout(resolve, ms));
}

export class StudioMcpClient {
  constructor(options = {}) {
    this.nextId = 1;
    this.pending = new Map();
    this.studioId = null;
    this.timeoutMs = options.timeoutMs ?? DEFAULT_TIMEOUT_MS;
    this.proc = spawn("node", ["scripts/studio-mcp.mjs"], {
      stdio: ["pipe", "pipe", "inherit"],
    });

    let buf = "";
    this.proc.stdout.on("data", (chunk) => {
      buf += chunk.toString("utf8");
      const lines = buf.split("\n");
      buf = lines.pop() ?? "";
      for (const line of lines) {
        if (!line.trim()) continue;
        let msg;
        try {
          msg = JSON.parse(line);
        } catch {
          continue;
        }
        if (msg.id == null) continue;
        const entry = this.pending.get(msg.id);
        if (!entry) continue;
        clearTimeout(entry.timer);
        this.pending.delete(msg.id);
        if (msg.error) {
          entry.reject(new Error(msg.error.message || JSON.stringify(msg.error)));
        } else {
          entry.resolve(msg.result);
        }
      }
    });

    this.proc.on("exit", (code, signal) => {
      const reason = new Error(`studio-mcp exited unexpectedly (code=${code}, signal=${signal})`);
      for (const [, entry] of this.pending) {
        clearTimeout(entry.timer);
        entry.reject(reason);
      }
      this.pending.clear();
    });
  }

  rpc(method, params, timeoutMs = this.timeoutMs) {
    const id = this.nextId++;
    const payload = JSON.stringify({ jsonrpc: "2.0", id, method, params }) + "\n";
    return new Promise((resolve, reject) => {
      const timer = setTimeout(() => {
        this.pending.delete(id);
        reject(new Error(`MCP RPC "${method}" timed out after ${timeoutMs} ms`));
      }, timeoutMs);
      this.pending.set(id, { resolve, reject, timer });
      this.proc.stdin.write(payload);
    });
  }

  async connect() {
    await this.rpc("initialize", {
      protocolVersion: "2024-11-05",
      capabilities: {},
      clientInfo: { name: "the-complex-studio-probes", version: "1.0.0" },
    });
    this.proc.stdin.write(
      JSON.stringify({ jsonrpc: "2.0", method: "notifications/initialized" }) + "\n",
    );

    const res = await this.callRaw("list_roblox_studios", {});
    const text = extractText(res);
    let parsed;
    try {
      parsed = JSON.parse(text);
    } catch {
      throw new Error(`Unexpected list_roblox_studios response: ${text}`);
    }
    const studios = parsed.studios ?? parsed;
    if (!Array.isArray(studios) || studios.length === 0) {
      throw new Error(
        "No open Roblox Studio instance found — open the built place (run.rbxl) and connect Rojo (`make serve`) first.",
      );
    }
    this.studioId = studios[0].id;
    return studios[0];
  }

  // Studio's MCP bridge takes a few seconds to accept a client after Studio (re)starts or a place
  // opens; the first attempt failing says nothing about the second.
  async connectWithRetry(attempts = 20) {
    for (let i = 1; ; i++) {
      try {
        return await this.connect();
      } catch (error) {
        if (i >= attempts) throw error;
        await sleep(1000);
      }
    }
  }

  async callRaw(name, args, timeoutMs = this.timeoutMs) {
    const res = await this.rpc("tools/call", { name, arguments: args }, timeoutMs);
    if (res?.isError) {
      throw new Error(`MCP tool "${name}" error: ${extractText(res)}`);
    }
    return res;
  }

  call(name, args = {}, timeoutMs = this.timeoutMs) {
    if (!this.studioId) {
      throw new Error("StudioMcpClient not connected — call connect() first.");
    }
    return this.callRaw(name, { studio_id: this.studioId, ...args }, timeoutMs);
  }

  async stopPlay() {
    await this.call("start_stop_play", { is_start: false });
  }

  async waitForPlayReady(timeoutMs = 20_000) {
    const deadline = Date.now() + timeoutMs;
    while (Date.now() < deadline) {
      const res = await this.call("get_studio_state", {});
      const text = extractText(res);
      if (text.includes("Client") && text.includes("Server")) {
        return text;
      }
      await sleep(300);
    }
    throw new Error(`Timed out waiting for Client + Server DataModels after ${timeoutMs} ms`);
  }

  // Enforces docs/testing.md sync order: Stop -> verify Edit DataModel -> Start Play -> wait ready.
  async startFreshPlay(expectedScriptMarker = "StudioProbeDriver") {
    await this.stopPlay();
    await sleep(400);
    const grep = await this.call("script_grep", { query: expectedScriptMarker });
    const text = extractText(grep);
    if (!text.includes(expectedScriptMarker)) {
      throw new Error(
        `Rojo sync check failed in Edit DataModel: "${expectedScriptMarker}" not found. ` +
          `Connect Rojo (\`make serve\`) while Studio is in Edit mode.`,
      );
    }
    await this.call("start_stop_play", { is_start: true });
    await this.waitForPlayReady();
  }

  async execLuau(datamodelType, code, timeoutMs = this.timeoutMs) {
    const res = await this.call(
      "execute_luau",
      { datamodel_type: datamodelType, code },
      timeoutMs,
    );
    return extractText(res);
  }

  execClient(code, timeoutMs = this.timeoutMs) {
    return this.execLuau("Client", code, timeoutMs);
  }

  execServer(code, timeoutMs = this.timeoutMs) {
    return this.execLuau("Server", code, timeoutMs);
  }

  close() {
    try {
      this.proc.kill("SIGTERM");
    } catch {
      // already exited
    }
  }
}
