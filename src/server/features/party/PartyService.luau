--!strict
--[[
	Server-authoritative Party service of the Lobby place (`plans/gdd/systems.md`, `plans/roadmap.md HS-25`).

	Owns `PartyRules` state and publishes each player's party membership cleanly onto `Player`
	attributes (`PartyId`, `PartyRole`, `PartyPrivacy`, `PartyDifficulty`, `PartyLocked`,
	`PartyOrder`) so every client in the Hub sees live open parties and their own squad roster
	without custom replication boilerplate. What the group will play with is `GroupProtocols`'.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attr = require(Shared.core.Attr)
local Config = require(Shared.core.Config)
local Difficulty = require(Shared.core.Difficulty)
local PartyRules = require(Shared.features.party.PartyRules)
local ProtocolNotice = require(Shared.features.party.ProtocolNotice)
local Remotes = require(Shared.core.Net.Remotes)
local Reunion = require(Shared.features.party.Reunion)

local GroupProtocols = require(script.Parent.GroupProtocols)
local Telemetry = require(script.Parent.Parent.Parent.core.Net.Telemetry)

local PartyService = {}

type Record = (string, string, string, { [string]: any }?) -> ()

local state: PartyRules.State = PartyRules.new()
local soloDifficulty: { [Player]: string } = {}
-- What a player without a party chose; it goes with them into the party they open.
local soloProtocols: { [Player]: { string } } = {}
-- `workspace.World`, which carries the week of the trial.
local world: Instance = nil :: any
local onLaunchRequest: ((PartyRules.LaunchPayload) -> (boolean, string?))? = nil
local record: Record? = nil
-- False while starting runs is switched off (`PARTY_TELEPORT`).
local canLaunch: (Player) -> boolean = nil :: any

local function now(): number
	return workspace:GetServerTimeNow()
end

local function notify(player: Player, kind: string, payload: { [string]: any })
	if player.Parent then
		Remotes.PartyEvent:FireClient(player, kind, payload)
	end
end

local function syncPlayerAttributes(player: Player)
	local party = PartyRules.getPlayerParty(state, player.UserId)
	if not party then
		player:SetAttribute(Attr.Player.PartyId, "")
		player:SetAttribute(Attr.Player.PartyRole, "")
		player:SetAttribute(Attr.Player.PartyPrivacy, "")
		player:SetAttribute(Attr.Player.PartyDifficulty, soloDifficulty[player] or Config.DEFAULT_DIFFICULTY)
		player:SetAttribute(Attr.Player.PartyLocked, false)
		player:SetAttribute(Attr.Player.PartyOrder, 0)
		return
	end
	local order = table.find(party.members, player.UserId) or 1
	player:SetAttribute(Attr.Player.PartyId, party.id)
	player:SetAttribute(Attr.Player.PartyRole, if party.leaderId == player.UserId then "leader" else "member")
	player:SetAttribute(Attr.Player.PartyPrivacy, party.privacy)
	player:SetAttribute(Attr.Player.PartyDifficulty, party.difficulty)
	player:SetAttribute(Attr.Player.PartyLocked, party.locked)
	player:SetAttribute(Attr.Player.PartyOrder, order)
end

local function groupKey(player: Player): string
	local party = PartyRules.getPlayerParty(state, player.UserId)
	return if party then party.id else ProtocolNotice.soloKey(player.UserId)
end

-- After anything that can change what a group will play with: who is in it, what its leader chose, the
-- difficulty, somebody's profile or the week.
local function syncProtocols()
	local groups: { GroupProtocols.Group } = {}
	local byKey: { [string]: GroupProtocols.Group } = {}
	for _, player in ipairs(Players:GetPlayers()) do
		local key = groupKey(player)
		local known = byKey[key]
		if known then
			table.insert(known.members, player)
		else
			local party = PartyRules.getPlayerParty(state, player.UserId)
			local group: GroupProtocols.Group = {
				key = key,
				leaderId = if party then party.leaderId else player.UserId,
				members = { player },
				difficulty = PartyService.getDifficultyFor(player),
				asked = if party then party.protocols else soloProtocols[player] or {},
			}
			byKey[key] = group
			table.insert(groups, group)
		end
	end
	GroupProtocols.sync(world, groups, function(player: Player, text: string)
		notify(player, "notice", { tone = "warn", text = text })
	end)
end

local function syncAllPlayers()
	for _, player in ipairs(Players:GetPlayers()) do
		syncPlayerAttributes(player)
	end
	syncProtocols()
end

function PartyService.getDifficultyFor(player: Player): string
	local party = PartyRules.getPlayerParty(state, player.UserId)
	if party then
		return party.difficulty
	end
	return soloDifficulty[player] or Config.DEFAULT_DIFFICULTY
end

function PartyService.setDifficulty(player: Player, diffId: string): boolean
	if not Difficulty.isValid(diffId) then
		return false
	end
	local party = PartyRules.getPlayerParty(state, player.UserId)
	if not party then
		soloDifficulty[player] = diffId
		syncAllPlayers()
		return true
	end
	local ok, err = PartyRules.setDifficulty(state, player.UserId, diffId)
	if not ok then
		notify(player, "notice", {
			tone = "warn",
			text = if err == "not_leader"
				then "Solo el líder puede cambiar la dificultad."
				else "No se pudo cambiar la dificultad.",
		})
		return false
	end
	syncAllPlayers()
	return true
end

-- Remote "SetProtocols(ids)": the whole choice, comma-separated, "" for none. A malformed one is
-- refused. What is chosen is kept even while the group may not use it.
function PartyService.setProtocols(player: Player, text: string)
	local ids = PartyRules.readProtocols(text)
	if not ids then
		return
	end
	if not PartyRules.getPlayerParty(state, player.UserId) then
		soloProtocols[player] = ids
		syncProtocols()
		return
	end
	local ok, err = PartyRules.setProtocols(state, player.UserId, ids)
	if not ok then
		notify(player, "notice", {
			tone = "warn",
			text = if err == "not_leader"
				then "Solo el líder puede elegir los protocolos."
				else "No se pudieron cambiar los protocolos.",
		})
		return
	end
	syncProtocols()
end

function PartyService.createParty(player: Player, privacy: string)
	local resolvedPrivacy = if PartyRules.isValidPrivacy(privacy) then privacy else "open"
	local party, err = PartyRules.createParty(
		state,
		player.UserId,
		resolvedPrivacy,
		soloDifficulty[player] or Config.DEFAULT_DIFFICULTY,
		soloProtocols[player]
	)
	if not party then
		notify(player, "notice", {
			tone = "warn",
			text = if err == "party_locked" then "El grupo está iniciando una run." else "No se pudo crear el grupo.",
		})
		return
	end
	syncAllPlayers()
end

function PartyService.setPartyPrivacy(player: Player, privacy: string)
	local ok, err = PartyRules.setPrivacy(state, player.UserId, privacy)
	if not ok then
		if err == "not_in_party" then
			PartyService.createParty(player, privacy)
			return
		end
		notify(player, "notice", {
			tone = "warn",
			text = if err == "not_leader"
				then "Solo el líder puede cambiar la privacidad."
				else "No se pudo actualizar el grupo.",
		})
		return
	end
	syncAllPlayers()
end

function PartyService.joinParty(player: Player, partyId: string)
	local ok, err = PartyRules.joinOpen(state, player.UserId, partyId)
	if not ok then
		local text = "No se pudo unir al grupo."
		if err == "party_full" then
			text = "El grupo ya está completo (4/4)."
		elseif err == "party_private" then
			text = "Ese grupo es privado (requiere invitación)."
		elseif err == "party_locked" then
			text = "Ese grupo ya está entrando en una run."
		elseif err == "kicked" then
			text = "Te expulsaron de ese grupo. Solo puedes volver con una invitación."
		end
		notify(player, "notice", { tone = "warn", text = text })
		return
	end
	syncAllPlayers()
end

function PartyService.invitePlayer(player: Player, targetUserId: number)
	local target = Players:GetPlayerByUserId(math.floor(targetUserId))
	if not target then
		notify(player, "notice", { tone = "warn", text = "Ese jugador ya no está en el Hub." })
		return
	end
	-- A solo player gets a private party for it, so inviting is 1 click.
	local invite, err = PartyRules.inviteWithParty(
		state,
		player.UserId,
		target.UserId,
		soloDifficulty[player] or Config.DEFAULT_DIFFICULTY,
		now(),
		soloProtocols[player]
	)
	if not invite then
		local text = "No se pudo enviar la invitación."
		if err == "not_leader" then
			text = "Solo el líder puede invitar jugadores."
		elseif err == "party_full" then
			text = "Tu grupo ya está lleno (4/4)."
		elseif err == "already_in_party" then
			text = "Ese jugador ya está en tu grupo."
		elseif err == "already_invited" then
			text = "Ya invitaste a ese jugador. Espera unos segundos."
		end
		notify(player, "notice", { tone = "warn", text = text })
		return
	end
	syncAllPlayers()
	notify(target, "invite", {
		partyId = invite.partyId,
		fromUserId = player.UserId,
		fromName = player.DisplayName,
		expiresAt = invite.expiresAt,
	})
	notify(player, "notice", { tone = "info", text = `Invitación enviada a {target.DisplayName}.` })
end

function PartyService.respondInvite(player: Player, partyId: string, accept: boolean)
	local ok, res = PartyRules.respondInvite(state, player.UserId, partyId, accept, now())
	notify(player, "inviteCleared", { partyId = partyId })
	if not ok then
		local text = if res == "invite_expired"
			then "La invitación expiró."
			elseif res == "party_full" then "El grupo se llenó antes de aceptar."
			else "No se pudo responder a la invitación."
		notify(player, "notice", { tone = "warn", text = text })
		return
	end
	-- Before the sync: a client shows one notice, and why the protocols went off matters more.
	if res == "joined" then
		notify(player, "notice", { tone = "info", text = "Te uniste al grupo." })
	end
	syncAllPlayers()
end

function PartyService.leaveParty(player: Player)
	local party = PartyRules.getPlayerParty(state, player.UserId)
	if party and party.locked then
		return
	end
	local ok, _, newLeaderId = PartyRules.leave(state, player.UserId)
	if ok then
		syncAllPlayers()
		if newLeaderId then
			local newLeader = Players:GetPlayerByUserId(newLeaderId)
			if newLeader then
				notify(newLeader, "notice", { tone = "info", text = "Ahora eres el líder del grupo." })
			end
		end
	end
end

function PartyService.kickMember(player: Player, targetUserId: number)
	local targetId = math.floor(targetUserId)
	local ok, err = PartyRules.kick(state, player.UserId, targetId)
	if not ok then
		if err == "not_leader" then
			notify(player, "notice", { tone = "warn", text = "Solo el líder puede expulsar miembros." })
		end
		return
	end
	syncAllPlayers()
	local kicked = Players:GetPlayerByUserId(targetId)
	if kicked then
		notify(kicked, "notice", { tone = "warn", text = "Fuiste expulsado del grupo." })
	end
end

-- Regroups a player who came back from a run with `ticket` with the companions who are already here
-- (`Reunion.reunite`). Alone for now, they keep the run's difficulty as their own.
function PartyService.reunite(player: Player, ticket: PartyRules.Ticket)
	local party, how = Reunion.reunite(state, player.UserId, ticket, now())
	if not party then
		if (how == "waiting" or how == "party_full") and Difficulty.isValid(ticket.difficulty) then
			soloDifficulty[player] = ticket.difficulty
			syncAllPlayers()
		end
		return
	end
	if how == "formed" then
		-- The leader may have chosen some while they waited alone.
		local leader = Players:GetPlayerByUserId(party.leaderId)
		PartyRules.setProtocols(state, party.leaderId, if leader then soloProtocols[leader] or {} else {})
	end
	if record then
		record("party", "reunited", `party {how}`, { runId = ticket.runId, count = #party.members })
	end
	-- Each member hears it once: everyone when the party forms, then only whoever joins it. Before the
	-- sync, as in `respondInvite`.
	local told = if how == "formed" then party.members else { player.UserId }
	for _, userId in ipairs(told) do
		local member = Players:GetPlayerByUserId(userId)
		if member then
			notify(member, "notice", { tone = "info", text = "Tu grupo sigue junto." })
		end
	end
	syncAllPlayers()
end

-- Remote "StartRun()" as the Lobby serves it: lock the party and send it to a Run.
function PartyService.requestLaunch(player: Player)
	-- Before anything is locked, so there is nothing to undo.
	if not canLaunch(player) then
		Telemetry.reject(player, "StartRun", "paused")
		notify(player, "launchFailed", {
			reason = "paused",
			text = "Las runs están en pausa por mantenimiento. Prueba en unos minutos.",
		})
		return
	end
	local payload, err =
		PartyRules.lockForRun(state, player.UserId, soloDifficulty[player] or Config.DEFAULT_DIFFICULTY)
	if not payload then
		local text = if err == "not_leader"
			then "Solo el líder del grupo puede iniciar la run."
			elseif err == "party_locked" then "La run ya se está iniciando..."
			else "No se pudo iniciar la run."
		notify(player, "notice", { tone = "warn", text = text })
		return
	end
	syncAllPlayers()
	-- What the panel shows, not all that was asked for: otherwise somebody's first win in that run would
	-- turn the rest on, unannounced, in the next one.
	payload.protocols = GroupProtocols.launchText(groupKey(player))
	local held = GroupProtocols.heldNotice(groupKey(player))
	if held then
		for _, userId in ipairs(payload.members) do
			local member = Players:GetPlayerByUserId(userId)
			if member then
				notify(member, "notice", { tone = "warn", text = held })
			end
		end
	end
	if onLaunchRequest then
		local ok, reason = onLaunchRequest(payload)
		if not ok then
			PartyRules.unlockParty(state, payload.partyId)
			syncAllPlayers()
			local msg = if reason == "teleport_cooldown"
				then "Espera un par de segundos antes de volver a iniciar."
				elseif reason == "unavailable" then "Este lobby no tiene un place de Run publicado al que ir."
				else "No se pudo iniciar el teletransporte a la run. Intenta nuevamente."
			notify(player, "launchFailed", {
				reason = reason or "error",
				text = msg,
			})
		end
	end
end

function PartyService.unlockPlayerParty(player: Player, errorText: string?)
	local party = PartyRules.getPlayerParty(state, player.UserId)
	if party then
		PartyRules.unlockParty(state, party.id)
		syncAllPlayers()
	end
	notify(player, "launchFailed", {
		reason = "teleport_failed",
		text = errorText or "El teletransporte falló. El grupo fue desbloqueado.",
	})
end

function PartyService.forget(player: Player)
	soloDifficulty[player] = nil
	soloProtocols[player] = nil
	local _, newLeaderId = PartyRules.removePlayer(state, player.UserId)
	syncAllPlayers()
	if newLeaderId then
		local newLeader = Players:GetPlayerByUserId(newLeaderId)
		if newLeader then
			notify(
				newLeader,
				"notice",
				{ tone = "info", text = "El líder anterior salió. Ahora eres líder del grupo." }
			)
		end
	end
end

function PartyService.start(deps: {
	onLaunchRequest: ((PartyRules.LaunchPayload) -> (boolean, string?))?,
	record: Record?,
	world: Instance,
	hasProtocols: (Player) -> boolean,
	canLaunch: (Player) -> boolean,
})
	onLaunchRequest = deps.onLaunchRequest
	record = deps.record
	canLaunch = deps.canLaunch
	world = deps.world
	GroupProtocols.start({ hasProtocols = deps.hasProtocols })

	local function onPlayer(player: Player)
		-- Kept if set: `reunite` hears about the same join, and may have run first.
		soloDifficulty[player] = soloDifficulty[player] or Config.DEFAULT_DIFFICULTY
		-- Their profile turned ready, will not load, or stopped being ready.
		player:GetAttributeChangedSignal(Attr.Player.ProfileStatus):Connect(syncProtocols)
		syncAllPlayers()
	end
	Players.PlayerAdded:Connect(onPlayer)
	for _, player in ipairs(Players:GetPlayers()) do
		onPlayer(player)
	end

	-- Every couple of seconds: a new week, and the expired private invites, so that clients clear stale
	-- toasts cleanly.
	task.spawn(function()
		while true do
			task.wait(2)
			if GroupProtocols.isStale(world) then
				syncProtocols()
			end
			local expired = PartyRules.pruneExpiredInvites(state, now())
			for _, inv in ipairs(expired) do
				local target = Players:GetPlayerByUserId(inv.targetId)
				if target then
					notify(target, "inviteCleared", { partyId = inv.partyId })
				end
			end
		end
	end)
end

return PartyService
