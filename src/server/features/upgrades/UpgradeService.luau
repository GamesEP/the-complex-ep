--!strict
--[[
	Server-authoritative 1-of-3 run upgrade service (plans/gdd/systems.md, plans/roadmap.md VS-17).

	Maintains each player's `UpgradePool.PlayerBuild`, replicates active ability slots (`AbilitySlot1..3`),
	levels (`AbilityLevel1..3`), stat modifiers, and movement passives (`HasDoubleJump`, `HasDoubleDash`)
	as Player attributes, and pushes the active 1-of-3 offer + queue depth (`+N`) to the owning client
	via `Remotes.UpgradeOffer`. Never pauses enemies or movement. What the player bought in the Lobby
	is added here too: six stats, the ability pool, the fourth card and the rerolls (roadmap RP-06).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attr = require(Shared.core.Attr)
local Config = require(Shared.core.Config)
local Remotes = require(Shared.core.Net.Remotes)
local PermanentStats = require(Shared.features.progression.PermanentStats)
local Progression = require(Shared.features.progression.Progression)
local UpgradePool = require(Shared.features.upgrades.UpgradePool)

local UpgradeService = {}

local builds: { [Player]: UpgradePool.PlayerBuild } = {}
local receivedStarter: { [Player]: boolean } = {}
local onUpgradesChanged: ((Player, number) -> ())? = nil
-- The player chose a card: those of the offer, and which one.
local onCardPicked: ((Player, { UpgradePool.UpgradeCard }, number) -> ())? = nil
-- Card rarity weights lean rarer on higher floors (CD-06).
local getFloor: (() -> number)? = nil

local function currentFloor(): number?
	return if getFloor then getFloor() else nil
end

local function rollOptions(player: Player): UpgradePool.RollOptions
	return {
		abilities = Progression.abilityPoolFrom(player:GetAttribute(Attr.Player.OwnedAbilities)),
		choices = Config.UPGRADE_CHOICES + PermanentStats.of(player).upgradeChoices,
	}
end

local function serializeOffer(offer: UpgradePool.Offer?): { [string]: any }?
	if not offer then
		return nil
	end
	local cards = {}
	for _, card in ipairs(offer.cards) do
		table.insert(cards, {
			id = card.id,
			kind = card.kind,
			title = card.title,
			effect = card.effect,
			category = card.category,
			abilityId = card.abilityId,
			nextLevel = card.nextLevel,
			color = card.color,
			rarity = card.rarity,
		})
	end
	return {
		offerId = offer.offerId,
		isStarter = offer.isStarter,
		cards = cards,
	}
end

local function syncAttributes(player: Player, build: UpgradePool.PlayerBuild)
	for slot = 1, Config.ABILITY_SLOTS do
		local id = build.slots[slot] or ""
		local level = if id ~= "" then (build.levels[id] or 1) else 0
		player:SetAttribute(Attr.abilitySlot(slot), id)
		player:SetAttribute(Attr.abilityLevel(slot), level)
	end
	for name, value in pairs(PermanentStats.mergedAttributes(build, PermanentStats.of(player))) do
		player:SetAttribute(name, value)
	end
	player:SetAttribute(Attr.Player.UpgradeCooldownMult, build.cooldownMult)
	player:SetAttribute(Attr.Player.UpgradeParryBonus, build.parryBonus)
	player:SetAttribute(Attr.Player.HasDoubleJump, build.hasDoubleJump)
	player:SetAttribute(Attr.Player.HasDoubleDash, build.hasDoubleDash)
	player:SetAttribute(Attr.Player.HasDashBoost, build.hasDashBoost)
	player:SetAttribute(Attr.Player.HasSwiftDash, build.hasSwiftDash)
	-- A Sobrecarga that was replaced takes its meter with it (docs/abilities.md).
	if not UpgradePool.slotOf(build, "overcharge") then
		player:SetAttribute(Attr.Player.OverchargeMeter, 0)
	end
	player:SetAttribute(Attr.Player.InfusionAttack, build.infusions.attack or "")
	player:SetAttribute(Attr.Player.InfusionDash, build.infusions.dash or "")
	player:SetAttribute(Attr.Player.InfusionParry, build.infusions.parry or "")
	local duoIds = {}
	for id in pairs(build.duos) do
		table.insert(duoIds, id)
	end
	table.sort(duoIds)
	player:SetAttribute(Attr.Player.InfusionDuos, table.concat(duoIds, ","))
end

local function pushOffer(player: Player, build: UpgradePool.PlayerBuild)
	local current = UpgradePool.currentOffer(build)
	Remotes.UpgradeOffer:FireClient(player, {
		offer = serializeOffer(current),
		pending = UpgradePool.pendingBehind(build),
		rerolls = UpgradePool.rerollsLeft(build, PermanentStats.of(player).rerolls),
	})
end

local function ensureBuild(player: Player): UpgradePool.PlayerBuild
	local existing = builds[player]
	if existing then
		return existing
	end
	local build = UpgradePool.initial()
	builds[player] = build
	syncAttributes(player, build)
	return build
end

function UpgradeService.resetPlayer(player: Player)
	local build = UpgradePool.initial()
	builds[player] = build
	receivedStarter[player] = nil
	syncAttributes(player, build)
	pushOffer(player, build)
	if onUpgradesChanged then
		onUpgradesChanged(player, 0)
	end
end

function UpgradeService.resetAll()
	table.clear(receivedStarter)
	for _, player in ipairs(Players:GetPlayers()) do
		UpgradeService.resetPlayer(player)
	end
end

function UpgradeService.offerStarterFor(player: Player)
	if receivedStarter[player] then
		return
	end
	local build = ensureBuild(player)
	receivedStarter[player] = true
	local offer = UpgradePool.rollStarter(build, rollOptions(player))
	UpgradePool.enqueue(build, offer)
	pushOffer(player, build)
end

function UpgradeService.offerStarterAll()
	for _, player in ipairs(Players:GetPlayers()) do
		UpgradeService.offerStarterFor(player)
	end
end

function UpgradeService.offerRoomClearAll()
	for _, player in ipairs(Players:GetPlayers()) do
		local build = ensureBuild(player)
		local offer = UpgradePool.rollRoomOffer(build, rollOptions(player), nil, currentFloor())
		UpgradePool.enqueue(build, offer)
		pushOffer(player, build)
	end
end

function UpgradeService.autoResolveAll()
	for _, player in ipairs(Players:GetPlayers()) do
		local build = builds[player]
		if build and #build.queue > 0 then
			local heal = UpgradePool.autoResolveAll(build)
			syncAttributes(player, build)
			pushOffer(player, build)
			if onUpgradesChanged then
				onUpgradesChanged(player, heal)
			end
		end
	end
end

local function handlePick(player: Player, offerId: number, cardIndex: number, replaceSlot: number?)
	local build = builds[player]
	if not build then
		return
	end
	local offer = UpgradePool.currentOffer(build)
	local ok, healDelta = UpgradePool.applyPick(build, offerId, cardIndex, replaceSlot)
	if not ok then
		-- Resync current offer in case client state drifted.
		pushOffer(player, build)
		return
	end
	syncAttributes(player, build)
	pushOffer(player, build)
	if onUpgradesChanged then
		onUpgradesChanged(player, healDelta)
	end
	if onCardPicked and offer then
		onCardPicked(player, offer.cards, cardIndex)
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		Remotes.CombatSfx:FireClient(player, "upgradePick", root.Position)
	end
end

-- Remote "PickUpgrade(offerId, cardIndex)".
function UpgradeService.onPickUpgrade(player: Player, offerId: number, cardIndex: number)
	handlePick(player, offerId, cardIndex, nil)
end

-- Remote "ReplaceAbility(offerId, cardIndex, slotIndex)".
function UpgradeService.onReplaceAbility(player: Player, offerId: number, cardIndex: number, slotIndex: number)
	handlePick(player, offerId, cardIndex, slotIndex)
end

-- Remote "RerollUpgrade(offerId)".
function UpgradeService.onRerollUpgrade(player: Player, offerId: number)
	local build = builds[player]
	if not build then
		return
	end
	UpgradePool.reroll(build, offerId, rollOptions(player), PermanentStats.of(player).rerolls, nil, currentFloor())
	-- Refused or not: a client whose offer drifted gets the right one back.
	pushOffer(player, build)
end

-- The profile can turn ready after the run began, so what it owns is applied when it arrives. The
-- run's blessing can end midway too.
local function onOwnedChanged(player: Player)
	local build = builds[player]
	if not build then
		return
	end
	local before = (player:GetAttribute(Attr.Player.UpgradeMaxHealthBonus) :: number?) or 0
	syncAttributes(player, build)
	pushOffer(player, build)
	if onUpgradesChanged then
		local after = player:GetAttribute(Attr.Player.UpgradeMaxHealthBonus) :: number
		onUpgradesChanged(player, math.max(after - before, 0))
	end
end

local function track(player: Player)
	ensureBuild(player)
	for _, name in ipairs({ Attr.Player.OwnedNodes, Attr.Player.OwnedPerks, Attr.Player.Blessing }) do
		player:GetAttributeChangedSignal(name):Connect(function()
			onOwnedChanged(player)
		end)
	end
	-- Someone joining a run in progress is offered a starter at once, from the free abilities only.
	-- It is dealt again only if they own more, so cards never move under the cursor for nothing.
	player:GetAttributeChangedSignal(Attr.Player.OwnedAbilities):Connect(function()
		local build = builds[player]
		local offer = if build then UpgradePool.currentOffer(build) else nil
		local options = rollOptions(player)
		if build and offer and offer.isStarter and #options.abilities > #Config.FREE_ABILITIES then
			build.queue[1] = UpgradePool.rollStarter(build, options)
			pushOffer(player, build)
		end
	end)
end

function UpgradeService.forget(player: Player)
	builds[player] = nil
	receivedStarter[player] = nil
end

--=============================================================================
-- Admin debug hooks (called only through DebugService)
--=============================================================================

function UpgradeService.debugSetSlot(
	player: Player,
	slot: number,
	abilityId: string,
	level: number?
): (boolean, string?)
	local build = ensureBuild(player)
	if not UpgradePool.setSlot(build, slot, abilityId, level) then
		return false, "invalid slot or abilityId"
	end
	syncAttributes(player, build)
	if onUpgradesChanged then
		onUpgradesChanged(player, 0)
	end
	return true, `Slot {slot} -> {abilityId} Lv.{level or 1}`
end

function UpgradeService.debugClearSlot(player: Player, slot: number): (boolean, string?)
	local build = ensureBuild(player)
	if not UpgradePool.clearSlot(build, slot) then
		return false, "invalid slot"
	end
	syncAttributes(player, build)
	if onUpgradesChanged then
		onUpgradesChanged(player, 0)
	end
	return true, `Cleared slot {slot}`
end

function UpgradeService.debugPushOffer(player: Player, count: number?, isStarter: boolean?): (boolean, string?)
	local build = ensureBuild(player)
	local n = math.clamp(math.floor(count or 1), 1, 10)
	local options = rollOptions(player)
	for _ = 1, n do
		local offer = if isStarter
			then UpgradePool.rollStarter(build, options)
			else UpgradePool.rollRoomOffer(build, options, nil, currentFloor())
		UpgradePool.enqueue(build, offer)
	end
	pushOffer(player, build)
	return true, `Queued +{n} upgrade offer(s)`
end

function UpgradeService.debugApplyStat(player: Player, statId: string, count: number?): (boolean, string?)
	local build = ensureBuild(player)
	local ok, healDelta = UpgradePool.applyStatDirect(build, statId, count)
	if not ok then
		return false, `unknown stat "{statId}"`
	end
	syncAttributes(player, build)
	if onUpgradesChanged then
		onUpgradesChanged(player, healDelta)
	end
	return true, `Applied {statId} x{count or 1}`
end

function UpgradeService.debugSetPassive(player: Player, passiveId: string, enabled: boolean): (boolean, string?)
	local build = ensureBuild(player)
	if not UpgradePool.setPassiveDirect(build, passiveId, enabled) then
		return false, `unknown passive "{passiveId}"`
	end
	syncAttributes(player, build)
	if onUpgradesChanged then
		onUpgradesChanged(player, 0)
	end
	return true, `{passiveId} -> {if enabled then "ON" else "OFF"}`
end

function UpgradeService.debugResetBuild(player: Player): (boolean, string?)
	UpgradeService.resetPlayer(player)
	return true, "Build reset to Pillar 1 baseline"
end

function UpgradeService.start(dependencies: {
	onUpgradesChanged: ((Player, number) -> ())?,
	onCardPicked: ((Player, { UpgradePool.UpgradeCard }, number) -> ())?,
	getFloor: (() -> number)?,
})
	onUpgradesChanged = dependencies.onUpgradesChanged
	onCardPicked = dependencies.onCardPicked
	getFloor = dependencies.getFloor
	Players.PlayerAdded:Connect(track)
	for _, player in ipairs(Players:GetPlayers()) do
		track(player)
	end
end

return UpgradeService
