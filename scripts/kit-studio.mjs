#!/usr/bin/env node
/**
 * The two kit steps that go through a running Roblox Studio (docs/kits.md).
 *
 *   node scripts/kit-studio.mjs fetch <assetId> <out.rbxm>   download what Roblox built from an upload
 *   node scripts/kit-studio.mjs refresh                       swap stale placed copies in the open place
 *
 * `fetch` is the fallback for an API key without the `legacy-asset:manage` scope, which the
 * headless download needs: Studio loads the asset with its own login and serializes it.
 * Both need a place open in Studio (any place: `fetch` changes nothing in it).
 */
import { writeFileSync } from "node:fs";
import { StudioMcpClient } from "./lib/studio-mcp-client.mjs";

const FETCH = (assetId) => `
local model = game:GetService("InsertService"):LoadAsset(${assetId})
local content = model:GetChildren()
local bytes = game:GetService("SerializationService"):SerializeInstancesAsync(content)
model:Destroy()
return buffer.tostring(game:GetService("EncodingService"):Base64Encode(bytes))
`;

// The same swap KitResolver does on a server, run in the Edit datamodel so the place file holds
// current copies too — otherwise Studio shows the old mesh until the next Play. Needs
// \`make serve\` connected, which is what puts the current kits in ReplicatedStorage.Kits.
const REFRESH = `
local ok, resolver = pcall(require, game:GetService("ServerScriptService").Server.features.kits.KitResolver)
if not ok then
	return "ERROR: KitResolver not found in ServerScriptService — is \`make serve\` connected? " .. tostring(resolver)
end
local kept = {}
local report = resolver.resolve(workspace, game:GetService("ReplicatedStorage"):FindFirstChild("Kits"), function(_, code, _, fields)
	if code == "additions-homeless" then
		table.insert(kept, fields.path .. " (" .. fields.parts .. ")")
	end
end)
local text = string.format("refreshed %d, current %d, missing %d, kept %d", report.refreshed, report.current, report.missing, report.kept)
return if #kept > 0 then text .. "\\nkept as they were, because a part the asset lost holds something added in Studio:\\n  " .. table.concat(kept, "\\n  ") else text
`;

const [command, ...rest] = process.argv.slice(2);
const client = new StudioMcpClient({ timeoutMs: 120_000 });
try {
  await client.connectWithRetry();
  if (command === "fetch" && rest.length === 2 && /^\d+$/.test(rest[0])) {
    const text = (await client.execLuau("Edit", FETCH(rest[0]))).trim();
    if (!/^[A-Za-z0-9+/=]+$/.test(text)) {
      throw new Error(`Studio could not load asset ${rest[0]}: ${text.slice(0, 500)}`);
    }
    writeFileSync(rest[1], Buffer.from(text, "base64"));
  } else if (command === "refresh" && rest.length === 0) {
    const text = await client.execLuau("Edit", REFRESH);
    console.log(text);
    if (text.startsWith("ERROR")) process.exitCode = 1;
  } else {
    console.error("usage: node scripts/kit-studio.mjs fetch <assetId> <out.rbxm> | refresh");
    process.exitCode = 1;
  }
} catch (error) {
  console.error(`kit-studio: ${error.message}`);
  process.exitCode = 1;
} finally {
  client.close();
}
