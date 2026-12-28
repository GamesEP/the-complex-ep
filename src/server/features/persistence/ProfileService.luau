--!strict
--[[
	One saved profile per player, in both places: loading it under a session lock, changing it, and
	saving it. The only module that touches the ProfileStore library. See docs/persistence.md.

	What a profile is, and when a loaded one must be refused, is `ProfileSchema`'s.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attr = require(Shared.core.Attr)
local Config = require(Shared.core.Config)
local ProfileSchema = require(Shared.features.progression.ProfileSchema)
local ProfileStore = require(ServerScriptService.ServerPackages.profilestore)

local ProfileService = {}

type ProfileData = ProfileSchema.ProfileData
type Record = (string, string, string, { [string]: any }?) -> ()
type Status = "loading" | "ready" | "unsaved"

type Connection = { Disconnect: (Connection) -> () }
type Signal = { Connect: (Signal, () -> ()) -> Connection }

-- The members of the library's profile used here: its own generic types fail --!strict.
type Session = {
	Data: ProfileData,
	LastSavedData: ProfileData,
	OnAfterSave: Signal,
	OnSessionEnd: Signal,
	AddUserId: (Session, number) -> (),
	IsActive: (Session) -> boolean,
	Save: (Session) -> (),
	EndSession: (Session) -> (),
}

type Entry = {
	status: Status,
	session: Session?,
	-- Requests of this profile that failed, and how many of those a later save already covers.
	failures: number,
	covered: number,
	failedAt: number,
}

-- How often to ask who holds a profile whose last save has not landed.
local RELEASE_CHECK_SECONDS = 2

-- The template is what a new player gets: without it their profile is `{}`, which is refused.
local store: any = (ProfileStore :: any).New(Config.PROFILE_STORE, ProfileSchema.empty())

local deps: { record: Record }
local entries: { [Player]: Entry } = {}
-- User ids with a library request still running, which outlives a player who left during it.
local requesting: { [number]: boolean } = {}
-- User ids with an ended session whose last save has not landed. The library repeats that save, but
-- drops it once this server loads the profile again.
local releasing: { [number]: Session } = {}

local function setStatus(player: Player, entry: Entry, status: Status)
	entry.status = status
	player:SetAttribute(Attr.Player.ProfileStatus, status)
end

local function profileKey(userId: number): string
	return `player_{userId}`
end

local function readySession(player: Player): Session?
	local entry = entries[player]
	return if entry and entry.status == "ready" then entry.session else nil
end

local function isSaved(session: Session): boolean
	return ProfileSchema.isSame(session.LastSavedData, session.Data)
end

-- Yields.
local function isHeldHere(userId: number): boolean
	local current = store:GetAsync(profileKey(userId))
	local holder = current and current.Session
	return holder ~= nil and holder.PlaceId == game.PlaceId and holder.JobId == game.JobId
end

-- Makes the next load of this profile wait for the last save of `session`, which has just ended.
local function holdUntilSaved(userId: number, session: Session)
	if isSaved(session) then
		return
	end
	releasing[userId] = session
	local function release()
		if releasing[userId] == session then
			releasing[userId] = nil
		end
	end
	-- Not always the last save: one that was already on its way answers first.
	session.OnAfterSave:Connect(function()
		if isSaved(session) then
			release()
		end
	end)
	-- When another server took the lock, or the profile was erased, that save never lands.
	task.spawn(function()
		repeat
			task.wait(RELEASE_CHECK_SECONDS)
		until releasing[userId] ~= session or not isHeldHere(userId)
		release()
	end)
end

local function load(player: Player, entry: Entry)
	local userId = player.UserId
	local startedAt = os.clock()

	local function isLoading(): boolean
		return entries[player] == entry and entry.status == "loading" and player.Parent ~= nil
	end

	local function fail(reason: string, detail: string)
		if isLoading() then
			setStatus(player, entry, "unsaved")
			deps.record("persistence", "load-failed", detail, { userId = userId, reason = reason })
		end
	end

	-- Ours, because the library reads `Cancel` only between requests: one that never returns would
	-- hold the player in `loading` forever.
	task.delay(Config.PROFILE_LOAD_SECONDS, fail, "timeout", "the profile did not load in time")

	-- A second request for the same key takes over the answer of the first. When the first belongs
	-- to a player who left during it, that answer is a cancelled one and would refuse a rejoin.
	while (requesting[userId] or releasing[userId]) and isLoading() do
		task.wait()
	end
	if not isLoading() then
		return
	end

	requesting[userId] = true
	local ok, result = pcall(function(): Session?
		return store:StartSessionAsync(profileKey(userId), {
			Cancel = function(): boolean
				return not isLoading()
			end,
		})
	end)
	requesting[userId] = nil

	if not ok then
		fail("error", tostring(result))
		return
	end
	local session = result :: Session?
	if not session then
		if not ProfileStore.IsClosing then
			fail("refused", "the profile's session could not be started")
		end
		return
	end
	if not isLoading() then
		session:EndSession()
		return
	end

	local data, fault = ProfileSchema.prepare(session.Data)
	if not data then
		-- Ending a session writes `Data` back, so it stays as loaded: that keeps the saved profile.
		session:EndSession()
		fail(fault or "malformed", "the saved profile cannot be used by this build")
		return
	end

	session.Data = data
	session:AddUserId(userId)
	session.OnSessionEnd:Connect(function()
		holdUntilSaved(userId, session)
		-- `forget` and `supersede` change the entry first, so what is left is another server taking
		-- the lock.
		if entries[player] == entry and entry.status == "ready" and not ProfileStore.IsClosing then
			setStatus(player, entry, "unsaved")
			deps.record("persistence", "session-lost", "another server took the profile", { userId = userId })
		end
	end)
	entry.session = session
	setStatus(player, entry, "ready")
	deps.record("persistence", "loaded", "profile loaded", {
		userId = userId,
		loadMs = math.round((os.clock() - startedAt) * 1000),
		revision = data.revision,
	})
end

-- The same account can join again before the server notices its old connection died, and one
-- server cannot hold a profile twice. Settled first, so its load or its session's end sees it is
-- no longer current; the entry stays until its own `forget`.
local function supersede(userId: number)
	for player, entry in entries do
		if player.UserId == userId and entry.status ~= "unsaved" then
			setStatus(player, entry, "unsaved")
			if entry.session then
				entry.session:EndSession()
			end
		end
	end
end

local function onPlayer(player: Player)
	if entries[player] then
		return
	end
	supersede(player.UserId)
	local entry: Entry = { status = "loading", session = nil, failures = 0, covered = 0, failedAt = 0 }
	entries[player] = entry
	setStatus(player, entry, "loading")
	task.spawn(load, player, entry)
end

-- False while loading, and before we have seen them.
function ProfileService.isSettled(player: Player): boolean
	local entry = entries[player]
	return entry ~= nil and entry.status ~= "loading"
end

-- Nil unless ready. Do not change it: `update` is the only way in.
function ProfileService.read(player: Player): ProfileData?
	local session = readySession(player)
	return if session then session.Data else nil
end

-- All or nothing. False when the profile is not ready, or `change` errored or wrote something the
-- next load would refuse. `change` must not yield.
function ProfileService.update(player: Player, change: (ProfileData) -> ()): boolean
	local session = readySession(player)
	-- An ended session is still `ready` while the server closes, and would save nothing more.
	if not session or not session:IsActive() then
		return false
	end
	local before = session.Data
	local data = ProfileSchema.copy(before)
	local ok, err = pcall(function()
		change(data)
	end)
	local problem: string? = nil
	if not ok then
		problem = tostring(err)
	elseif session.Data ~= before or not session:IsActive() then
		-- `change` yielded: this copy would undo what was written meanwhile, or never be saved.
		problem = "the profile was written, or its session ended, while `change` ran"
	elseif not ProfileSchema.isValid(data) then
		-- Saved, it would lock the player out of their profile on the next load.
		problem = "`change` wrote a value the next load would refuse"
	end
	if problem then
		deps.record("persistence", "update-failed", problem, { userId = player.UserId })
		return false
	end
	session.Data = data
	return true
end

-- The library's `OnError`: one of its data store requests failed.
local function onRequestFailed(_message: string, storeName: string, key: string)
	if storeName ~= Config.PROFILE_STORE then
		return
	end
	for player, entry in entries do
		if profileKey(player.UserId) == key then
			entry.failures += 1
			entry.failedAt = os.clock()
		end
	end
end

-- The library queues the saves of a profile one behind another, so another is asked for only once
-- one has failed: asked for while the last is just slow, they would pile up in front of the player's
-- final save. One covers every failure before it, whoever asks.
local function save(entry: Entry, session: Session)
	entry.covered = entry.failures
	session:Save()
end

-- True once a save holding everything changed so far is confirmed. Yields, and saves again after a
-- failed one; false after PROFILE_SAVE_CONFIRM_SECONDS, or as soon as the session ends.
function ProfileService.saveAsync(player: Player): boolean
	local entry = entries[player]
	local session = readySession(player)
	local raised = ProfileService.update(player, function(data)
		data.revision += 1
	end)
	if not session or not raised then
		return false
	end
	local target = session.Data.revision

	-- Never `OnAfterSave:Wait()`: a failed save does not fire it. Once the session has ended,
	-- LastSavedData may be another server's, whose revision says nothing about ours.
	local confirmed = false
	local function check()
		-- Until our first save it is the copy as loaded, which may lack a `revision`.
		local saved: any = session.LastSavedData.revision
		confirmed = confirmed or (session:IsActive() and type(saved) == "number" and saved >= target)
	end
	local connection = session.OnAfterSave:Connect(check)
	local deadline = os.clock() + Config.PROFILE_SAVE_CONFIRM_SECONDS
	save(entry, session)
	-- The library does not repeat a save that fails while the session is open.
	while not confirmed and session:IsActive() and os.clock() < deadline do
		if entry.failures > entry.covered and os.clock() >= entry.failedAt + Config.PROFILE_SAVE_RETRY_SECONDS then
			save(entry, session)
		end
		task.wait()
	end
	connection:Disconnect()
	check()

	if not confirmed then
		deps.record("persistence", "save-unconfirmed", "a save was not confirmed", {
			userId = player.UserId,
			revision = target,
		})
	end
	return confirmed
end

-- The last save and the release of the lock. Dropped first, so leaving never looks like a lost
-- session; a load still running sees it and releases whatever arrives.
function ProfileService.forget(player: Player)
	local entry = entries[player]
	entries[player] = nil
	if entry and entry.session then
		entry.session:EndSession()
	end
end

function ProfileService.start(dependencies: { record: Record })
	deps = dependencies
	ProfileStore.OnError:Connect(onRequestFailed)
	Players.PlayerAdded:Connect(onPlayer)
	for _, player in Players:GetPlayers() do
		onPlayer(player)
	end
end

return ProfileService
