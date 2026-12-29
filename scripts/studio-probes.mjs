#!/usr/bin/env node
/**
 * Automated Roblox Studio Play-mode combat feel & telemetry probes via Studio MCP.
 *
 * Usage:
 *   node scripts/studio-probes.mjs
 *   node scripts/studio-probes.mjs --only combo
 *   node scripts/studio-probes.mjs --keep-playing
 *
 * Requires Roblox Studio open on `run.rbxl` (`make place PLACE=run`) and synced via `make serve`.
 * Never invoked by offline `make check`; exposed as `make studio-probe` / `.\make.ps1 studio-probe`.
 */
import { StudioMcpClient, extractText } from "./lib/studio-mcp-client.mjs";

const THRESHOLDS = {
  maxGuiLatencyFrames: 2,
  maxLinearVelocities: 1,
  maxWallReboundVelY: 4.0,
  maxP95Ms: 18.0,
  maxP99Ms: 22.0,
  maxOvershootStuds: 0.45,
};

function parseArgs(argv) {
  let only = null;
  let keepPlaying = false;
  for (let i = 0; i < argv.length; i++) {
    const a = argv[i];
    if (a === "--only" && argv[i + 1]) {
      only = argv[++i];
    } else if (a === "--keep-playing") {
      keepPlaying = true;
    }
  }
  return { only, keepPlaying };
}

function parseJsonFromLuauOutput(raw) {
  const trimmed = (raw ?? "").trim();
  if (!trimmed) return null;
  // StudioMCP execute_luau wraps return strings cleanly, or prefixes with quotes/logs; locate JSON object.
  const firstBrace = trimmed.indexOf("{");
  const lastBrace = trimmed.lastIndexOf("}");
  if (firstBrace === -1 || lastBrace === -1 || lastBrace < firstBrace) {
    throw new Error(`Expected JSON payload from execute_luau, got:\n${trimmed}`);
  }
  return JSON.parse(trimmed.slice(firstBrace, lastBrace + 1));
}

async function probeBootAndSandbox(client) {
  const consoleRes = await client.call("get_console_output", {});
  const consoleText = extractText(consoleRes);
  const errorLines = consoleText
    .split("\n")
    .filter((line) => /\b(error|exception|selfTest failed|assertion failed)\b/i.test(line));

  const setupRaw = await client.execClient(`
    local HttpService = game:GetService("HttpService")
    local Players = game:GetService("Players")
    local ReplicatedStorage = game:GetService("ReplicatedStorage")

    local player = Players.LocalPlayer
    local driver = player:WaitForChild("StudioProbeDriver", 8)
    assert(driver and driver:IsA("BindableEvent"), "StudioProbeDriver missing on LocalPlayer")

    local char = player.Character or player.CharacterAdded:Wait()
    local root = char:WaitForChild("HumanoidRootPart", 8)
    assert(root, "HumanoidRootPart missing")

    local world = workspace:WaitForChild("World", 8)
    assert(world, "workspace.World missing")

    local adminCmd = ReplicatedStorage:WaitForChild("AdminCommand", 8)
    adminCmd:FireServer("setSandbox", { enabled = true })
    adminCmd:FireServer("setGodMode", { enabled = true })
    adminCmd:FireServer("setNoCooldowns", { enabled = true })
    adminCmd:FireServer("killAllEnemies", {})
    adminCmd:FireServer("setAbilitySlot", { slot = 2, abilityId = "stinger", level = 1 })
    task.wait(0.25)
    adminCmd:FireServer("spawnDummy", {})
    task.wait(0.35)

    local pos = root.Position
    return HttpService:JSONEncode({
      hasDriver = true,
      playerPos = { pos.X, pos.Y, pos.Z },
    })
  `);
  const setup = parseJsonFromLuauOutput(setupRaw);

  // Align dummy cleanly 10 studs north (-Z) of the player on Server DataModel for deterministic probes.
  const alignRaw = await client.execServer(`
    local HttpService = game:GetService("HttpService")
    local Players = game:GetService("Players")

    local player = Players:GetPlayers()[1]
    assert(player and player.Character, "Server: LocalPlayer character missing")
    local root = player.Character:FindFirstChild("HumanoidRootPart")
    assert(root and root:IsA("BasePart"), "Server: HumanoidRootPart missing")

    local world = workspace:WaitForChild("World")
    local enemies = world:WaitForChild("Enemies")
    local dummy = nil
    for _, child in ipairs(enemies:GetChildren()) do
      if child:IsA("Model") and child.PrimaryPart then
        dummy = child
        break
      end
    end
    assert(dummy, "Server: DebugDummy not found in World.Enemies")

    local center = Vector3.new(0, root.Position.Y, 6)
    root.CFrame = CFrame.lookAt(center, center + Vector3.new(0, 0, -1))
    dummy:PivotTo(CFrame.lookAt(center + Vector3.new(0, 0, -10), center))
    task.wait(0.15)
    return HttpService:JSONEncode({ dummyName = dummy.Name })
  `);
  const aligned = parseJsonFromLuauOutput(alignRaw);

  const ok = errorLines.length === 0 && setup.hasDriver === true && Boolean(aligned.dummyName);
  return {
    name: "boot-sync",
    ok,
    summary: `errors=${errorLines.length} dummy=${aligned.dummyName}`,
    details: errorLines.length ? errorLines.slice(0, 5) : undefined,
  };
}

async function probeGuiActuatorLatency(client) {
  // Path A: Enable touch actuators so HazardArc mounts clickable GuiButtons inside real Client VM.
  const prepRaw = await client.execClient(`
    local HttpService = game:GetService("HttpService")
    local Players = game:GetService("Players")
    local RunService = game:GetService("RunService")

    local player = Players.LocalPlayer
    player:SetAttribute("LayoutTouch", true)
    task.wait(0.25)

    local hud = player.PlayerGui:WaitForChild("CombatHud", 5)
    assert(hud, "CombatHud ScreenGui missing")
    local attackBtn = hud:FindFirstChild("Attack", true)
    assert(attackBtn and attackBtn:IsA("GuiObject"), "HazardArc Attack actuator missing")

    -- Spawn lightweight observer waiting up to 1.5s for attack click to trigger non-identity Motor6D transform.
    player:SetAttribute("ProbeGuiResult", "")
    local char = player.Character
    local rightShoulder = if char then char:FindFirstChild("RightShoulder", true) else nil

    task.spawn(function()
      local clickFrame = 0
      local firstActiveFrame = -1
      local motorMoved = false
      local conn
      conn = attackBtn.InputBegan:Connect(function()
        clickFrame = 1
      end)
      local frames = 0
      while frames < 90 do
        RunService.RenderStepped:Wait()
        if clickFrame > 0 then
          frames += 1
          if rightShoulder and rightShoulder:IsA("Motor6D") and rightShoulder.Transform ~= CFrame.identity then
            motorMoved = true
            firstActiveFrame = frames
            break
          end
        end
      end
      conn:Disconnect()
      player:SetAttribute("ProbeGuiResult", HttpService:JSONEncode({
        triggered = clickFrame > 0,
        latencyFrames = firstActiveFrame,
        motorMoved = motorMoved,
      }))
    end)

    local pos = attackBtn.AbsolutePosition + attackBtn.AbsoluteSize * 0.5
    return HttpService:JSONEncode({ x = math.floor(pos.X), y = math.floor(pos.Y) })
  `);
  const btn = parseJsonFromLuauOutput(prepRaw);

  await client.call("user_mouse_input", {
    datamodel_type: "Client",
    actions: [
      { action: "moveTo", x: btn.x, y: btn.y },
      { action: "mouseButtonClick", mouse_button: "left" },
    ],
  });

  const resultRaw = await client.execClient(`
    local Players = game:GetService("Players")
    local player = Players.LocalPlayer
    local deadline = os.clock() + 1.5
    local res = ""
    while os.clock() < deadline do
      local v = player:GetAttribute("ProbeGuiResult")
      if type(v) == "string" and v ~= "" then
        res = v
        break
      end
      task.wait(0.05)
    end
    player:SetAttribute("LayoutTouch", nil)
    player:SetAttribute("ProbeGuiResult", nil)
    return if res ~= "" then res else '{"triggered":false,"latencyFrames":-1,"motorMoved":false}'
  `);
  const result = parseJsonFromLuauOutput(resultRaw);
  const ok =
    result.triggered === true &&
    result.motorMoved === true &&
    result.latencyFrames >= 1 &&
    result.latencyFrames <= THRESHOLDS.maxGuiLatencyFrames;

  return {
    name: "gui-latency",
    ok,
    summary: `triggered=${result.triggered} latencyFrames=${result.latencyFrames} motorMoved=${result.motorMoved}`,
  };
}

async function probeComboCadence(client) {
  const raw = await client.execClient(`
    local HttpService = game:GetService("HttpService")
    local Players = game:GetService("Players")
    local RunService = game:GetService("RunService")

    local player = Players.LocalPlayer
    local driver = player:WaitForChild("StudioProbeDriver", 5)
    local char = player.Character or player.CharacterAdded:Wait()
    local root = char:WaitForChild("HumanoidRootPart")

    local enemies = workspace.World:FindFirstChild("Enemies")
    local dummy = if enemies then enemies:GetChildren()[1] else nil
    local dummyZ = if dummy and dummy:IsA("Model") and dummy.PrimaryPart then dummy.PrimaryPart.Position.Z else -4

    local function stepFrames(n)
      for _ = 1, n do
        RunService.RenderStepped:Wait()
      end
    end

    driver:Fire("resetRecorder")
    driver:Fire("moveDir", Vector3.new(1, 0, 0))
    driver:Fire("attackTap")
    stepFrames(12)
    driver:Fire("attackTap")
    stepFrames(15)
    driver:Fire("attackTap")
    stepFrames(24)
    driver:Fire("moveDir", nil)
    driver:Fire("dumpRecorder")
    RunService.RenderStepped:Wait()
    driver:Fire("stopRecorder")

    local dumpJson = player:GetAttribute("DebugFrameDump")
    local dump = if type(dumpJson) == "string" and dumpJson ~= "" then HttpService:JSONDecode(dumpJson) else nil
    local overshoot = dummyZ - root.Position.Z

    return HttpService:JSONEncode({
      overshoot = overshoot,
      summary = if dump then dump.summary else nil,
    })
  `);
  const data = parseJsonFromLuauOutput(raw);
  const s = data.summary ?? {};
  const ok =
    s.count > 30 &&
    s.locomotionLeakFrames === 0 &&
    s.velConflictFrames === 0 &&
    s.poseConflictFrames === 0 &&
    data.overshoot <= THRESHOLDS.maxOvershootStuds;

  return {
    name: "combo-cadence",
    ok,
    summary: `frames=${s.count ?? 0} leaks=${s.locomotionLeakFrames ?? -1} vel=${s.velConflictFrames ?? -1} pose=${s.poseConflictFrames ?? -1} overshoot=${Number(data.overshoot ?? 0).toFixed(2)}st`,
  };
}

async function probeDashCancelVelocityOwner(client) {
  const raw = await client.execClient(`
    local HttpService = game:GetService("HttpService")
    local Players = game:GetService("Players")
    local RunService = game:GetService("RunService")

    local player = Players.LocalPlayer
    local driver = player:WaitForChild("StudioProbeDriver", 5)
    local root = player.Character:WaitForChild("HumanoidRootPart")

    local maxLV = 0
    local function stepFrames(n)
      for _ = 1, n do
        RunService.RenderStepped:Wait()
        local count = 0
        for _, child in ipairs(root:GetChildren()) do
          if child:IsA("LinearVelocity") and child.Enabled then
            count += 1
          end
        end
        if count > maxLV then
          maxLV = count
        end
      end
    end

    driver:Fire("resetRecorder")
    driver:Fire("attackTap")
    stepFrames(10)
    driver:Fire("dash")
    stepFrames(12)
    driver:Fire("attackTap")
    stepFrames(12)
    driver:Fire("castSlot", 2)
    stepFrames(22)
    driver:Fire("dumpRecorder")
    RunService.RenderStepped:Wait()
    driver:Fire("stopRecorder")

    local dumpJson = player:GetAttribute("DebugFrameDump")
    local dump = if type(dumpJson) == "string" and dumpJson ~= "" then HttpService:JSONDecode(dumpJson) else nil

    return HttpService:JSONEncode({
      maxLinearVelocities = maxLV,
      summary = if dump then dump.summary else nil,
    })
  `);
  const data = parseJsonFromLuauOutput(raw);
  const s = data.summary ?? {};
  const ok =
    data.maxLinearVelocities <= THRESHOLDS.maxLinearVelocities &&
    s.velConflictFrames === 0 &&
    s.locomotionLeakFrames === 0;

  return {
    name: "dash-cancel-vel",
    ok,
    summary: `maxLV=${data.maxLinearVelocities} velConflicts=${s.velConflictFrames ?? -1} leaks=${s.locomotionLeakFrames ?? -1}`,
  };
}

async function probeWallImpactRebound(client) {
  // Place player 6 studs facing north perimeter wall on Server DataModel.
  await client.execServer(`
    local Players = game:GetService("Players")
    local player = Players:GetPlayers()[1]
    local root = player.Character:WaitForChild("HumanoidRootPart")
    local floor = workspace.World:FindFirstChild("Floor", true)
    local northZ = if floor and floor:IsA("BasePart")
      then floor.Position.Z - floor.Size.Z * 0.5 + 6
      else -50
    local pos = Vector3.new(0, root.Position.Y, northZ)
    root.CFrame = CFrame.lookAt(pos, pos + Vector3.new(0, 0, -1))
    task.wait(0.1)
    return "ok"
  `);

  const raw = await client.execClient(`
    local HttpService = game:GetService("HttpService")
    local Players = game:GetService("Players")
    local RunService = game:GetService("RunService")

    local player = Players.LocalPlayer
    local driver = player:WaitForChild("StudioProbeDriver", 5)
    local root = player.Character:WaitForChild("HumanoidRootPart")

    local maxVelY = -math.huge
    local function stepFrames(n)
      for _ = 1, n do
        RunService.RenderStepped:Wait()
        if root.AssemblyLinearVelocity.Y > maxVelY then
          maxVelY = root.AssemblyLinearVelocity.Y
        end
      end
    end

    driver:Fire("resetRecorder")
    driver:Fire("dash")
    stepFrames(18)
    driver:Fire("castSlot", 2)
    stepFrames(20)
    driver:Fire("attackTap")
    stepFrames(16)
    driver:Fire("dumpRecorder")
    RunService.RenderStepped:Wait()
    driver:Fire("stopRecorder")

    local dumpJson = player:GetAttribute("DebugFrameDump")
    local dump = if type(dumpJson) == "string" and dumpJson ~= "" then HttpService:JSONDecode(dumpJson) else nil

    return HttpService:JSONEncode({
      maxVelY = maxVelY,
      summary = if dump then dump.summary else nil,
    })
  `);
  const data = parseJsonFromLuauOutput(raw);
  const s = data.summary ?? {};
  const ok = data.maxVelY <= THRESHOLDS.maxWallReboundVelY && (s.reboundSpikeFrames ?? 0) === 0;

  return {
    name: "wall-rebound",
    ok,
    summary: `maxVelY=${Number(data.maxVelY).toFixed(2)}st/s reboundSpikes=${s.reboundSpikeFrames ?? -1}`,
  };
}

async function probePerf25Enemies(client) {
  const raw = await client.execClient(`
    local HttpService = game:GetService("HttpService")
    local Players = game:GetService("Players")
    local ReplicatedStorage = game:GetService("ReplicatedStorage")
    local RunService = game:GetService("RunService")

    local player = Players.LocalPlayer
    local driver = player:WaitForChild("StudioProbeDriver", 5)
    local adminCmd = ReplicatedStorage.AdminCommand

    adminCmd:FireServer("runPreset", { presetId = "perf_25_enemies" })
    adminCmd:FireServer("setGodMode", { enabled = true })
    adminCmd:FireServer("setAiMode", { mode = "normal" })
    task.wait(0.6)

    driver:Fire("resetRecorder")
    for i = 1, 180 do
      if i == 20 or i == 60 or i == 110 then
        driver:Fire("attackTap")
      elseif i == 40 then
        driver:Fire("blockStart")
      elseif i == 55 then
        driver:Fire("blockEnd")
      elseif i == 90 then
        driver:Fire("dash")
      end
      RunService.RenderStepped:Wait()
    end
    driver:Fire("dumpRecorder")
    RunService.RenderStepped:Wait()
    driver:Fire("stopRecorder")

    local dumpJson = player:GetAttribute("DebugFrameDump")
    local dump = if type(dumpJson) == "string" and dumpJson ~= "" then HttpService:JSONDecode(dumpJson) else nil
    return HttpService:JSONEncode({ summary = if dump then dump.summary else nil })
  `);
  const data = parseJsonFromLuauOutput(raw);
  const s = data.summary ?? {};
  const ok =
    s.count >= 170 &&
    s.poseConflictFrames === 0 &&
    s.p95Ms <= THRESHOLDS.maxP95Ms &&
    s.p99Ms <= THRESHOLDS.maxP99Ms;

  return {
    name: "perf-25-enemies",
    ok,
    summary: `p50=${Number(s.p50Ms ?? 0).toFixed(1)}ms p95=${Number(s.p95Ms ?? 0).toFixed(1)}ms p99=${Number(s.p99Ms ?? 0).toFixed(1)}ms poseConflicts=${s.poseConflictFrames ?? -1}`,
  };
}

const PROBES = [
  { id: "boot", fn: probeBootAndSandbox, required: true },
  { id: "gui", fn: probeGuiActuatorLatency },
  { id: "combo", fn: probeComboCadence },
  { id: "dash", fn: probeDashCancelVelocityOwner },
  { id: "wall", fn: probeWallImpactRebound },
  { id: "perf", fn: probePerf25Enemies },
];

async function main() {
  const { only, keepPlaying } = parseArgs(process.argv.slice(2));
  if (only && !PROBES.some((probe) => probe.id === only)) {
    throw new Error(`no probe "${only}" (probes: ${PROBES.map((probe) => probe.id).join(", ")})`);
  }
  const client = new StudioMcpClient();
  const results = [];

  try {
    const studio = await client.connect();
    console.log(`Connected to Roblox Studio (${studio.id}). Starting fresh Play session...`);
    await client.startFreshPlay("StudioProbeDriver");

    for (const probe of PROBES) {
      if (only && !probe.required && probe.id !== only) {
        continue;
      }
      try {
        const res = await probe.fn(client);
        results.push(res);
        console.log(`${res.ok ? "PASS" : "FAIL"}  ${res.name.padEnd(16)} — ${res.summary}`);
        if (res.details?.length) {
          for (const d of res.details) console.log(`      ${d}`);
        }
      } catch (err) {
        results.push({ name: probe.id, ok: false, summary: err.message });
        console.log(`FAIL  ${probe.id.padEnd(16)} — ${err.message}`);
      }
    }
  } finally {
    if (!keepPlaying && client.studioId) {
      try {
        await client.stopPlay();
      } catch {
        // ignore teardown errors
      }
    }
    client.close();
  }

  const failed = results.filter((r) => !r.ok);
  console.log(`\nStudio probes: ${results.length - failed.length}/${results.length} passed.`);
  process.exit(failed.length === 0 ? 0 : 1);
}

main().catch((err) => {
  console.error(`studio-probes failed: ${err.message}`);
  process.exit(1);
});
