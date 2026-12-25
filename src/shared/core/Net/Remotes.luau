--[[
	Every RemoteEvent in the game, created by the server and waited for by the client, so no
	module does `WaitForChild("SomeRemote")` by hand and no two disagree about the name.

	Adding a client->server remote is two lines: one here, one in `Contract.luau`. The second is
	not optional — the Dispatcher will not connect without it. See docs/net-contract.md.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local function remote(name: string): RemoteEvent
	if RunService:IsServer() then
		local existing = ReplicatedStorage:FindFirstChild(name)
		if existing then
			return existing :: RemoteEvent
		end
		local event = Instance.new("RemoteEvent")
		event.Name = name
		event.Parent = ReplicatedStorage
		return event
	end
	return ReplicatedStorage:WaitForChild(name) :: RemoteEvent
end

return {
	-- The player's kit (docs/combat.md). Each is an *event* — "I swung", "I dashed" — and the
	-- results come back as state: enemy health on the enemy, cooldowns and health as attributes
	-- on the player. None of them waits for a reply.
	Attack = remote("Attack"),
	HeavyCharge = remote("HeavyCharge"),
	HeavyAttack = remote("HeavyAttack"),
	Dash = remote("Dash"),
	Spin = remote("Spin"),
	Stinger = remote("Stinger"),
	OverDrive = remote("OverDrive"),
	Block = remote("Block"),
	GrabEscape = remote("GrabEscape"),

	-- Run start, retry, difficulty, return-to-hub, wipe surrender, and active ability dispatch.
	ChooseDifficulty = remote("ChooseDifficulty"),
	StartRun = remote("StartRun"),
	RetryRun = remote("RetryRun"),
	ReturnToHub = remote("ReturnToHub"),
	SurrenderWipe = remote("SurrenderWipe"),
	ReviveWindow = remote("ReviveWindow"),
	UseGroupRevive = remote("UseGroupRevive"),
	-- Server -> one client: a line of news to show once during a run. No Contract entry: server ->
	-- client only (docs/net-contract.md).
	RunNotice = remote("RunNotice"),
	UseAbility = remote("UseAbility"),
	Overcharge = remote("Overcharge"),

	-- Hub & Co-op Party lifecycle (docs/hub-and-party.md, plans/roadmap.md HS-25).
	CreateParty = remote("CreateParty"),
	SetPartyPrivacy = remote("SetPartyPrivacy"),
	JoinParty = remote("JoinParty"),
	InvitePlayer = remote("InvitePlayer"),
	RespondInvite = remote("RespondInvite"),
	LeaveParty = remote("LeaveParty"),
	KickMember = remote("KickMember"),
	SetProtocols = remote("SetProtocols"),
	-- Server -> one client push for private party invites, expirations, and launch/party notices.
	-- No Contract entry: server -> client only (docs/net-contract.md).
	PartyEvent = remote("PartyEvent"),

	-- Permanent unlocks, bought in the Lobby (docs/progression.md).
	BuyTreeNode = remote("BuyTreeNode"),
	BuyUnlockable = remote("BuyUnlockable"),
	BuyPerk = remote("BuyPerk"),
	-- Prepares a group blessing for the next run (docs/monetization.md).
	ArmBlessing = remote("ArmBlessing"),

	-- Zero-pause 1-of-3 run upgrades: client picks a card (or replaces slot 1..3) or rerolls the
	-- offer; server pushes active offer, queue depth and rerolls left to the owning player via
	-- `UpgradeOffer`.
	PickUpgrade = remote("PickUpgrade"),
	ReplaceAbility = remote("ReplaceAbility"),
	RerollUpgrade = remote("RerollUpgrade"),
	UpgradeOffer = remote("UpgradeOffer"),

	-- Server -> client combat sound cues (enemy attacks, explosions, hit confirms, co-op swings).
	-- No Contract entry: the contract governs what a client is allowed to send, not server
	-- broadcasts (docs/net-contract.md).
	CombatSfx = remote("CombatSfx"),

	-- Server -> client combat VFX cues (Over Drive ranged energy slash waves, co-op Stinger
	-- bursts). No Contract entry: server broadcast only (docs/net-contract.md).
	CombatVfx = remote("CombatVfx"),

	-- Server -> client combat animation cues for co-op teammates (attack, dash, spin). The local
	-- player animates immediately on input; jump is driven from each character's replicated
	-- HumanoidStateType and needs no remote. No Contract entry for the same reason as CombatSfx.
	CombatAnim = remote("CombatAnim"),

	-- Server -> client enemy animation events (strike follow-through and death collapse clones).
	-- No Contract entry: server broadcast only (docs/net-contract.md).
	EnemyAnim = remote("EnemyAnim"),

	-- Server -> one client: fling this player (the grabber's rush). The client owns its
	-- character's physics, so a velocity set on the server would be overwritten by the next
	-- physics update from the client; the client applies it itself. No Contract entry: server
	-- -> client only (docs/net-contract.md).
	Knockback = remote("Knockback"),

	-- Player control-scheme preferences (docs/controls.md). Persisted server-side and replicated
	-- back as attributes on the Player (`Attr.Player.ControlScheme` et al.).
	SetControlSettings = remote("SetControlSettings"),

	-- Faults a client saw and the server could not. Client -> server, and the one remote whose
	-- payload outlives the session, so it is validated twice — once by the contract and once
	-- field by field in LogSink.
	Diagnostic = remote("Diagnostic"),

	-- In-game admin dev/debug toolset. `AdminCommand` is client -> server (locked in Contract with
	-- `admin = true` plus DebugService's production kill switch); `DebugEvent` is server -> admin
	-- client only for command feedback, preset UI hints, and the rolling combat math log.
	AdminCommand = remote("AdminCommand"),
	DebugEvent = remote("DebugEvent"),
}
