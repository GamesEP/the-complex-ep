#!/usr/bin/env node
/**
 * Calls one tool on the Roblox Studio MCP from the shell — `make studio TOOL=<tool> ARGS='<json>'`.
 *
 *   node scripts/studio.mjs tools                          list the tools and their arguments
 *   node scripts/studio.mjs execute_luau '{"datamodel_type":"Edit","code":"return 1"}'
 *   node scripts/studio.mjs execute_luau @args.json        arguments from a file
 *
 * `"code": "@file.luau"` inside the arguments reads the code from a file. Image results are
 * written under temp/ and their paths printed. Exists because an agent's own MCP connection to
 * Studio can refuse Studio's protocol version while this client, pinned to an older one, works.
 */
import { mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { StudioMcpClient } from "./lib/studio-mcp-client.mjs";

const [tool, argText, timeout] = process.argv.slice(2);
if (!tool) {
  console.error("usage: node scripts/studio.mjs <tool|tools> ['<json>'|@file.json] [timeoutMs]");
  process.exit(1);
}

const client = new StudioMcpClient({ timeoutMs: Number(timeout ?? 120_000) });
try {
  if (tool === "tools") {
    await client.rpc("initialize", {
      protocolVersion: "2024-11-05",
      capabilities: {},
      clientInfo: { name: "the-complex-studio", version: "1.0.0" },
    });
    const listed = await client.rpc("tools/list", {});
    for (const t of listed.tools) {
      console.log(`${t.name} ${JSON.stringify(Object.keys(t.inputSchema?.properties ?? {}))}`);
    }
  } else {
    await client.connectWithRetry();
    const args = argText?.startsWith("@")
      ? JSON.parse(readFileSync(argText.slice(1), "utf8"))
      : JSON.parse(argText ?? "{}");
    if (typeof args.code === "string" && args.code.startsWith("@")) {
      args.code = readFileSync(args.code.slice(1), "utf8");
    }
    const result = await client.call(tool, args, Number(timeout ?? 120_000));
    let n = 0;
    for (const item of result.content ?? []) {
      if (item.type === "image") {
        mkdirSync("temp", { recursive: true });
        const file = `temp/studio-${Date.now()}-${n++}.png`;
        writeFileSync(file, Buffer.from(item.data, "base64"));
        console.log(`IMAGE ${file}`);
      } else {
        console.log(item.text ?? JSON.stringify(item));
      }
    }
  }
} catch (error) {
  console.error(`ERROR: ${error.message}`);
  process.exitCode = 1;
} finally {
  client.close();
}

