--!strict
--[[
	Overhead Enemy Inspector billboards (plain Luau — zero React per-frame overhead).

	Driven by `DebugStore.overlays().enemyInspector`. Watches `workspace.World.Enemies` and
	displays `kind:weapon`, `HP/MaxHP`, `Phase`, and `Daze` stacks above each live enemy.
	Uses `AncestryChanged` for teardown because Roblox does not fire `Destroying` on the client
	when the server destroys a replicated instance (CLAUDE.md).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Packages = ReplicatedStorage:WaitForChild("Packages")
local Charm = require(Packages.charm)

local Attr = require(ReplicatedStorage:WaitForChild("Shared").core.Attr)

local Client = script:FindFirstAncestor("Client")
local Theme = require(Client.ui.theme.Palette)

local DebugStore = require(script.Parent.stores.DebugStore)

local EnemyInspector = {}

-- Real pixels: a billboard is out of the screens' scale.
local ROLE = Theme.TYPE.LABEL
local SIZE = UDim2.fromOffset(200, 2 * ROLE.wideLine + 2 * Theme.SPACE.XS)

type Tracked = {
	gui: BillboardGui,
	conns: { RBXScriptConnection },
}

local enabled = false
local started = false
local enemiesFolderConn: RBXScriptConnection? = nil
local tracked: { [Instance]: Tracked } = {}

-- One line of its text, `index` lines down.
local function line(plate: Frame, name: string, index: number, color: Color3): TextLabel
	local pad = Theme.SPACE.XS
	local label = Instance.new("TextLabel")
	label.Name = name
	label.Size = UDim2.new(1, -2 * pad, 0, ROLE.wideLine)
	label.Position = UDim2.fromOffset(pad, pad + index * ROLE.wideLine)
	label.BackgroundTransparency = 1
	label.Font = ROLE.font
	label.TextSize = ROLE.wide
	label.TextColor3 = color
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextTruncate = Enum.TextTruncate.AtEnd
	label.Parent = plate
	return label
end

local function detach(model: Instance)
	local entry = tracked[model]
	if not entry then
		return
	end
	tracked[model] = nil
	for _, conn in ipairs(entry.conns) do
		conn:Disconnect()
	end
	if entry.gui.Parent then
		entry.gui:Destroy()
	end
end

local function detachAll()
	for model in pairs(tracked) do
		detach(model)
	end
	if enemiesFolderConn then
		enemiesFolderConn:Disconnect()
		enemiesFolderConn = nil
	end
end

local function attach(model: Instance)
	if not enabled or not model:IsA("Model") or tracked[model] then
		return
	end
	local adornee = model.PrimaryPart or model:FindFirstChild("Body")
	if not adornee or not adornee:IsA("BasePart") then
		task.spawn(function()
			local found = model:WaitForChild("Body", 3)
			if enabled and found and found:IsA("BasePart") and model:IsDescendantOf(workspace) then
				attach(model)
			end
		end)
		return
	end

	local gui = Instance.new("BillboardGui")
	gui.Name = "DebugEnemyInspector"
	gui.Adornee = adornee
	gui.AlwaysOnTop = true
	gui.LightInfluence = 0
	gui.Size = SIZE
	gui.StudsOffset = Vector3.new(0, adornee.Size.Y * 0.5 + 3.2, 0)

	local plate = Instance.new("Frame")
	plate.Name = "InspectorPlate"
	plate.Size = UDim2.fromScale(1, 1)
	plate.BackgroundColor3 = Theme.DEV_PANEL
	plate.BackgroundTransparency = 1 - Theme.OPACITY.PLATE
	plate.BorderSizePixel = 0
	plate.Parent = gui
	Theme.round(plate, Theme.CORNER)
	Theme.outline(plate, Theme.HAIRLINE, Theme.DEV_LINE)

	local topLabel = line(plate, "InspectorHead", 0, Theme.DEV_ACCENT)
	local botLabel = line(plate, "InspectorStats", 1, Theme.DEV_TEXT)

	local function refresh()
		local kind = tostring(model:GetAttribute(Attr.Enemy.Kind) or model.Name)
		local weapon = model:GetAttribute(Attr.Enemy.Weapon)
		local isDummy = model:GetAttribute(Attr.Enemy.DebugDummy) == true
		local header = if isDummy
			then "DUMMY (PASSIVE)"
			elseif type(weapon) == "string" and weapon ~= "" then `{kind}:{weapon}`
			else kind
		topLabel.Text = header

		local hp = math.floor(tonumber(model:GetAttribute(Attr.Enemy.Health)) or 0)
		local maxHp = math.floor(tonumber(model:GetAttribute(Attr.Enemy.MaxHealth)) or 0)
		local phase = tostring(model:GetAttribute(Attr.Enemy.Phase) or "?")
		local daze = tonumber(model:GetAttribute(Attr.Enemy.DazeStacks)) or 0
		botLabel.Text = `HP {hp}/{maxHp} · {phase} · D{daze}`
	end

	refresh()
	gui.Parent = adornee

	local conns: { RBXScriptConnection } = {}
	for _, attr in ipairs({
		Attr.Enemy.Health,
		Attr.Enemy.MaxHealth,
		Attr.Enemy.Phase,
		Attr.Enemy.DazeStacks,
		Attr.Enemy.Weapon,
		Attr.Enemy.DebugDummy,
	}) do
		table.insert(conns, model:GetAttributeChangedSignal(attr):Connect(refresh))
	end
	table.insert(
		conns,
		model.AncestryChanged:Connect(function()
			if not model:IsDescendantOf(workspace) then
				detach(model)
			end
		end)
	)
	tracked[model] = { gui = gui, conns = conns }
end

local function enable()
	detachAll()
	local world = workspace:FindFirstChild("World")
	local enemiesFolder = world and world:FindFirstChild("Enemies")
	if not enemiesFolder then
		return
	end
	for _, child in ipairs(enemiesFolder:GetChildren()) do
		attach(child)
	end
	enemiesFolderConn = enemiesFolder.ChildAdded:Connect(attach)
end

function EnemyInspector.start()
	if started then
		return
	end
	started = true

	local function sync(overlays: DebugStore.OverlayFlags)
		local want = overlays.enemyInspector == true
		if want == enabled then
			return
		end
		enabled = want
		if enabled then
			enable()
		else
			detachAll()
		end
	end

	sync(DebugStore.overlays())
	Charm.subscribe(DebugStore.overlays, sync)
end

return EnemyInspector
