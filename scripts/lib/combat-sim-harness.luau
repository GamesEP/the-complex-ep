--!strict
--[[
	Deterministic 60 Hz headless combat simulator for `scripts/run-tests.luau` (`combat-sim` suite).
	Loads the real `CombatInput/*` and `PlayerAnimator.luau` modules under an injectable clock,
	task scheduler, Roblox signal bus, and kinematic root integrator so multi-frame cancel chains,
	hitstop synchronization, Dodge Offset, Heavy Charge, single-velocity-owner, wall guards, and
	PlayerAnimator Layer 2 vs Layer 1.5 exclusivity are asserted offline in milliseconds.
]]

local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")

local Sandbox = require("./sandbox")

local Harness = {}

export type FrameSample = {
	frame: number,
	t: number,
	phase: string,
	walkSpeed: number,
	autoRotate: boolean,
	velMask: number,
	velCount: number,
	comboStep: number,
	hasActiveAction: boolean,
	buffered: string,
	anim: string,
	layer15: string,
	hitstop: boolean,
	poseConflict: boolean,
	pos: any,
}

type Conn = { Disconnect: (self: any) -> () }

local function makeSignal(): any
	local listeners: { (...any) -> () } = {}
	return {
		Connect = function(_self: any, fn: (...any) -> ()): Conn
			table.insert(listeners, fn)
			local active = true
			return {
				Disconnect = function()
					if not active then
						return
					end
					active = false
					for idx, f in ipairs(listeners) do
						if f == fn then
							table.remove(listeners, idx)
							break
						end
					end
				end,
			}
		end,
		fire = function(_self: any, ...: any)
			local snapshot = table.clone(listeners)
			for _, fn in ipairs(snapshot) do
				fn(...)
			end
		end,
	}
end

local function makeNode(className: string, name: string?): any
	local attrs: { [string]: any } = {}
	local attrSignals: { [string]: any } = {}
	local children: { any } = {}
	local parent: any = nil
	local node: any
	local childAdded = makeSignal()
	local descendantAdded = makeSignal()
	local ancestryChanged = makeSignal()

	local function notifyDescendantAdded(ancestor: any, desc: any)
		local p = ancestor
		while p do
			if p._descendantAdded then
				p._descendantAdded:fire(desc)
			end
			p = p._parent
		end
	end

	local raw: { [string]: any } = {
		ClassName = className,
		Name = name or className,
		_children = children,
		_parent = nil,
		_attrs = attrs,
		_childAdded = childAdded,
		_descendantAdded = descendantAdded,
		_ancestryChanged = ancestryChanged,
		ChildAdded = childAdded,
		DescendantAdded = descendantAdded,
		AncestryChanged = ancestryChanged,
		Enabled = true,
		Visible = true,
		Active = true,
		Health = 100,
		MaxHealth = 100,
		WalkSpeed = 28,
		JumpPower = 55,
		AutoRotate = true,
		MoveDirection = roblox.Vector3.new(0, 0, 0),
		CFrame = roblox.CFrame.new(0, 3, 0),
		Size = roblox.Vector3.new(2, 2, 1),
		AssemblyMass = 10,
		AssemblyLinearVelocity = roblox.Vector3.new(0, 0, 0),
		LineDirection = roblox.Vector3.new(0, 0, -1),
		LineVelocity = 0,
		MaxForce = 0,
		Transform = roblox.CFrame.identity,
		_state = roblox.Enum.HumanoidStateType.Running,
		StateChanged = makeSignal(),
		CharacterAdded = makeSignal(),
		CharacterRemoving = makeSignal(),
	}

	function raw:IsA(cls: string): boolean
		if cls == className then
			return true
		end
		if cls == "BasePart" and (className == "Part" or className == "MeshPart") then
			return true
		end
		return false
	end

	function raw:GetAttribute(key: string): any
		return attrs[key]
	end

	function raw:SetAttribute(key: string, value: any)
		if attrs[key] ~= value then
			attrs[key] = value
			local sig = attrSignals[key]
			if sig then
				sig:fire()
			end
		end
	end

	function raw:GetAttributeChangedSignal(key: string): any
		local sig = attrSignals[key]
		if not sig then
			sig = makeSignal()
			attrSignals[key] = sig
		end
		return sig
	end

	function raw:GetChildren(): { any }
		return table.clone(children)
	end

	function raw:GetDescendants(): { any }
		local out: { any } = {}
		local function walk(list: { any })
			for _, c in ipairs(list) do
				table.insert(out, c)
				walk(c._children)
			end
		end
		walk(children)
		return out
	end

	function raw:FindFirstChild(childName: string): any
		for _, c in ipairs(children) do
			if c.Name == childName then
				return c
			end
		end
		return nil
	end

	function raw:WaitForChild(childName: string): any
		return raw:FindFirstChild(childName)
	end

	function raw:FindFirstChildOfClass(cls: string): any
		for _, c in ipairs(children) do
			if c.ClassName == cls then
				return c
			end
		end
		return nil
	end

	function raw:IsDescendantOf(ancestor: any): boolean
		local cur = parent
		while cur do
			if cur == ancestor then
				return true
			end
			cur = cur._parent
		end
		return false
	end

	function raw:GetState(): any
		return raw._state
	end

	function raw:ChangeState(nextState: any)
		local prev = raw._state
		raw._state = nextState
		if prev ~= nextState then
			raw.StateChanged:fire(prev, nextState)
		end
	end

	function raw:Destroy()
		node.Parent = nil
	end

	node = setmetatable({}, {
		__index = function(_, key: string): any
			if key == "Parent" then
				return parent
			end
			if key == "Position" then
				return raw.CFrame.Position
			end
			if key == "RootPart" then
				return raw._rootPart
			end
			return raw[key]
		end,
		__newindex = function(_, key: string, value: any)
			if key == "Parent" then
				if parent == value then
					return
				end
				if parent then
					for idx, c in ipairs(parent._children) do
						if c == node then
							table.remove(parent._children, idx)
							break
						end
					end
				end
				parent = value
				raw._parent = value
				if value then
					table.insert(value._children, node)
					value._childAdded:fire(node)
					notifyDescendantAdded(value, node)
				end
				ancestryChanged:fire(node, value)
			elseif key == "Position" then
				local rot = raw.CFrame - raw.CFrame.Position
				raw.CFrame = rot + value
			else
				raw[key] = value
			end
		end,
	})
	return node
end

function Harness.new(sharedLoader: (string) -> any): any
	local sim: any = {
		clock = 10.0,
		serverTime = 100.0,
		frame = 0,
		wallZ = nil :: number?,
		remotesFired = {} :: { { name: string, frame: number, t: number, args: { any } } },
		timers = {} :: { { fireAt: number, fn: (...any) -> (), args: { any } } },
		signals = {
			RenderStepped = makeSignal(),
			Stepped = makeSignal(),
			Heartbeat = makeSignal(),
			JumpRequest = makeSignal(),
		},
	}

	local workspaceNode = makeNode("Workspace", "Workspace")
	local worldNode = makeNode("Folder", "World")
	worldNode:SetAttribute("RunState", "fighting")
	worldNode.Parent = workspaceNode
	local enemiesFolder = makeNode("Folder", "Enemies")
	enemiesFolder.Parent = worldNode

	function workspaceNode:GetServerTimeNow(): number
		return sim.serverTime
	end

	local function rayHitsWall(origin: any, directionVec: any): any
		local wallZ = sim.wallZ
		if not wallZ then
			return nil
		end
		local dz = directionVec.Z
		if math.abs(dz) < 1e-5 then
			return nil
		end
		local tHit = (wallZ - origin.Z) / dz
		if tHit >= 0 and tHit <= 1 then
			return {
				Normal = roblox.Vector3.new(0, 0, if dz < 0 then 1 else -1),
				Position = origin + directionVec * tHit,
			}
		end
		return nil
	end

	function workspaceNode:Raycast(origin: any, directionVec: any): any
		return rayHitsWall(origin, directionVec)
	end

	function workspaceNode:Spherecast(origin: any, radius: number, directionVec: any): any
		local mag = directionVec.Magnitude
		if mag < 1e-5 then
			return nil
		end
		return rayHitsWall(origin, directionVec + directionVec.Unit * radius)
	end

	-- Local player, character, humanoid, root, and R15 joints.
	local player = makeNode("Player", "SimPlayer")
	local character = makeNode("Model", "SimPlayer")
	local root = makeNode("Part", "HumanoidRootPart")
	root.CFrame = roblox.CFrame.new(0, 3, 0)
	root.Parent = character
	local humanoid = makeNode("Humanoid", "Humanoid")
	humanoid._rootPart = root
	humanoid.Parent = character
	for _, jointName in ipairs({
		"Root",
		"Waist",
		"Neck",
		"RightShoulder",
		"RightElbow",
		"LeftShoulder",
		"LeftElbow",
		"RightHip",
		"RightKnee",
		"LeftHip",
		"LeftKnee",
	}) do
		local j = makeNode("Motor6D", jointName)
		j.Parent = character
	end
	character.Parent = workspaceNode
	player.Character = character

	local playersService: any = {
		LocalPlayer = player,
		PlayerAdded = makeSignal(),
		PlayerRemoving = makeSignal(),
		GetPlayers = function()
			return { player }
		end,
	}

	local combatVfxSignal = makeSignal()
	local combatAnimSignal = makeSignal()
	local remotesTable: { [string]: any } = setmetatable({}, {
		__index = function(t: any, name: string): any
			local remote = {
				OnClientEvent = if name == "CombatVfx"
					then combatVfxSignal
					elseif name == "CombatAnim" then combatAnimSignal
					else makeSignal(),
				FireServer = function(_self: any, ...: any)
					table.insert(sim.remotesFired, {
						name = name,
						frame = sim.frame,
						t = sim.clock,
						args = { ... },
					})
				end,
			}
			rawset(t, name, remote)
			return remote
		end,
	})

	local simOs = setmetatable({
		clock = function(): number
			return sim.clock
		end,
	}, { __index = os })

	local simTask = {
		delay = function(delaySec: number, fn: (...any) -> (), ...: any)
			table.insert(sim.timers, {
				fireAt = sim.clock + math.max(delaySec, 0),
				fn = fn,
				args = { ... },
			})
		end,
		spawn = function(fn: (...any) -> (), ...: any)
			fn(...)
		end,
		wait = function() end,
	}

	local simInstance = {
		new = function(className: string): any
			return makeNode(className, className)
		end,
	}

	-- Lune 0.10.5 `@lune/roblox` `CFrame.lookAt` returns an inverted LookVector (`+Z` instead of `-Z`).
	-- Build the right-handed orthonormal basis via `CFrame.fromMatrix` so LookVector matches Roblox.
	local simCFrame = setmetatable({
		lookAt = function(at: any, lookAt: any, upHint: any?): any
			local delta = lookAt - at
			if delta.Magnitude < 1e-5 then
				return roblox.CFrame.new(at)
			end
			local forward = delta.Unit
			local refUp = upHint or roblox.Vector3.new(0, 1, 0)
			local right = forward:Cross(refUp)
			if right.Magnitude < 1e-5 then
				right = roblox.Vector3.new(1, 0, 0)
			else
				right = right.Unit
			end
			local up = right:Cross(forward)
			return roblox.CFrame.fromMatrix(at, right, up)
		end,
	}, { __index = roblox.CFrame })

	local simRaycastParams = {
		new = function(): any
			return { FilterType = nil, RespectCanCollide = false, FilterDescendantsInstances = {} }
		end,
	}

	local moduleCache: { [string]: any } = {}
	local PlayerAnimatorRef: any = nil

	local fakeEffects: any = {
		attackWindup = function(step: number)
			if PlayerAnimatorRef then
				PlayerAnimatorRef.playLocal("attack", step)
			end
		end,
		slash = function(_root: any, _aim: any, step: number, animStarted: boolean?)
			if not animStarted and PlayerAnimatorRef then
				PlayerAnimatorRef.playLocal("attack", step)
			end
		end,
		heavyAttack = function(_root: any, _aim: any, animStarted: boolean?)
			if not animStarted and PlayerAnimatorRef then
				PlayerAnimatorRef.playLocal("heavyAttack")
			end
		end,
		dash = function()
			if PlayerAnimatorRef then
				PlayerAnimatorRef.playLocal("dash")
			end
		end,
		spin = function()
			if PlayerAnimatorRef then
				PlayerAnimatorRef.playLocal("spin")
			end
		end,
		stinger = function()
			if PlayerAnimatorRef then
				PlayerAnimatorRef.playLocal("stinger")
			end
		end,
		doubleJump = function()
			if PlayerAnimatorRef then
				PlayerAnimatorRef.playLocal("doubleJump")
			end
		end,
		sharedAbilityLocal = function(id: string)
			if PlayerAnimatorRef then
				PlayerAnimatorRef.playLocal(id)
			end
		end,
		hitSpark = function() end,
		parryFlash = function() end,
		perfectDodgeFlash = function() end,
		startCharge = function() end,
		stopCharge = function() end,
		updateLockIndicator = function() end,
	}

	local currentSlot = 1
	local fakeAbilityStore = {
		current = function(): number
			return currentSlot
		end,
		select = function(slot: number)
			currentSlot = slot
		end,
		cycle = function(delta: number)
			currentSlot = ((currentSlot - 1 + delta) % 3) + 1
		end,
		reset = function()
			currentSlot = 1
		end,
	}

	local function makePathNode(path: string): any
		return setmetatable({ __simPath = path }, {
			__index = function(t: any, key: string): any
				if key == "Parent" then
					return makePathNode((t.__simPath:gsub("/?[^/]*$", "")))
				end
				if key == "WaitForChild" then
					return function(_self: any, name: string): any
						return makePathNode(if t.__simPath == "" then name else `{t.__simPath}/{name}`)
					end
				end
				if key == "FindFirstAncestor" then
					-- Every module of the simulator hangs from the one root it asks for.
					return function(_self: any, name: string): any
						return makePathNode(name)
					end
				end
				return makePathNode(if t.__simPath == "" then key else `{t.__simPath}/{key}`)
			end,
		})
	end

	local fakeGame = {
		GetService = function(_self: any, name: string): any
			if name == "Players" then
				return playersService
			elseif name == "RunService" then
				return sim.signals
			elseif name == "ReplicatedStorage" then
				return makePathNode("ReplicatedStorage")
			elseif name == "ContextActionService" then
				return { BindActionAtPriority = function() end }
			elseif name == "UserInputService" then
				return { JumpRequest = sim.signals.JumpRequest }
			end
			return Sandbox.service(name)
		end,
	}

	local function simRequire(target: any): any
		local p: string = target.__simPath
		if p == "ReplicatedStorage/Shared/core/Net/Remotes" then
			return remotesTable
		end
		if p == "ReplicatedStorage/Shared/core/Environment" then
			return {
				isStudio = function(): boolean
					return false
				end,
				isProduction = function(): boolean
					return false
				end,
			}
		end
		local sharedRel = string.match(p, "^ReplicatedStorage/Shared/(.+)$")
		if sharedRel then
			return sharedLoader(sharedRel)
		end
		if p == "Client/features/combat/Effects" then
			return fakeEffects
		end
		if p == "Client/features/combat/stores/AbilityStore" then
			return fakeAbilityStore
		end
		if p == "Client/ui/MenuFocus" then
			-- React, and no key reaches the simulator.
			return {}
		end
		if moduleCache[p] ~= nil then
			return moduleCache[p]
		end

		local rel = string.gsub(p, "^Client/", "src/client/")
		local filePath = if fs.isFile(`{rel}.luau`) then `{rel}.luau` else `{rel}/init.luau`
		local scriptPath = if fs.isFile(`{rel}.luau`) then p else p
		local mod = luau.load(fs.readFile(filePath), {
			debugName = filePath,
			environment = Sandbox.environment({
				game = fakeGame,
				workspace = workspaceNode,
				os = simOs,
				task = simTask,
				CFrame = simCFrame,
				Instance = simInstance,
				RaycastParams = simRaycastParams,
				require = simRequire,
				script = makePathNode(scriptPath),
			}),
		})()
		moduleCache[p] = mod
		return mod
	end

	PlayerAnimatorRef = simRequire(makePathNode("Client/features/combat/PlayerAnimator"))
	PlayerAnimatorRef.start()
	local CombatInput = simRequire(makePathNode("Client/features/combat/CombatInput"))
	CombatInput.start()

	sim.player = player
	sim.character = character
	sim.root = root
	sim.humanoid = humanoid
	sim.world = worldNode
	sim.enemies = enemiesFolder
	sim.CombatInput = CombatInput
	sim.PlayerAnimator = PlayerAnimatorRef
	sim.combatVfxSignal = combatVfxSignal
	sim.combatAnimSignal = combatAnimSignal

	function sim:setEnemy(spec: { name: string?, pos: any, radius: number? }): any
		local model = makeNode("Model", spec.name or "Dummy")
		local bodyPart = makeNode("Part", "Body")
		local r = spec.radius or 1.5
		bodyPart.Size = roblox.Vector3.new(r * 2, 4, r * 2)
		bodyPart.CFrame = roblox.CFrame.new(spec.pos)
		bodyPart.Parent = model
		model.Parent = enemiesFolder
		return model
	end

	function sim:clearEnemies()
		for _, e in ipairs(enemiesFolder:GetChildren()) do
			e:Destroy()
		end
	end

	function sim:setMoveDirection(dir: any)
		humanoid.MoveDirection = dir
	end

	function sim:fireCombatVfx(kind: string, ...: any)
		combatVfxSignal:fire(kind, ...)
	end

	function sim:liveLinearVelocities(): { any }
		local list: { any } = {}
		for _, child in ipairs(root:GetChildren()) do
			if child.ClassName == "LinearVelocity" and child.Enabled then
				table.insert(list, child)
			end
		end
		return list
	end

	local combatSnap = {
		phase = "locomotion",
		comboStep = 0,
		velMask = 0,
		buffered = "-",
		hasActiveAction = false,
	}
	local animSnap = {
		anim = "-",
		layer15 = "-",
		hitstop = false,
		poseConflict = false,
	}

	function sim:stepFrames(count: number, assertInvariants: boolean?): { FrameSample }
		local check = assertInvariants ~= false
		local log: { FrameSample } = table.create(count)
		local dt = 1 / 60
		for _ = 1, count do
			sim.frame += 1
			sim.clock += dt
			sim.serverTime += dt

			-- Flush due timers deterministically.
			local due: { { fireAt: number, fn: (...any) -> (), args: { any } } } = {}
			local keep: { { fireAt: number, fn: (...any) -> (), args: { any } } } = {}
			for _, timer in ipairs(sim.timers) do
				if timer.fireAt <= sim.clock + 1e-9 then
					table.insert(due, timer)
				else
					table.insert(keep, timer)
				end
			end
			sim.timers = keep
			for _, timer in ipairs(due) do
				timer.fn(table.unpack(timer.args))
			end

			sim.signals.RenderStepped:fire(dt)

			-- Kinematic root integration from active LinearVelocity (if any) or WalkSpeed.
			local lvs = sim:liveLinearVelocities()
			if #lvs == 1 then
				local lv = lvs[1]
				local vel = lv.LineDirection * lv.LineVelocity
				root.AssemblyLinearVelocity = vel
				root.Position = root.Position + vel * dt
			elseif humanoid.WalkSpeed > 0 and humanoid.MoveDirection.Magnitude > 1e-3 then
				local vel = humanoid.MoveDirection.Unit * humanoid.WalkSpeed
				root.AssemblyLinearVelocity = vel
				root.Position = root.Position + vel * dt
			end

			sim.signals.Stepped:fire(sim.clock, dt)
			sim.signals.Heartbeat:fire(dt)

			local liveAfter = sim:liveLinearVelocities()
			CombatInput.writeTelemetry(combatSnap)
			PlayerAnimatorRef.writeTelemetry(animSnap)

			local sample: FrameSample = {
				frame = sim.frame,
				t = sim.clock,
				phase = combatSnap.phase,
				walkSpeed = humanoid.WalkSpeed,
				autoRotate = humanoid.AutoRotate,
				velMask = combatSnap.velMask,
				velCount = #liveAfter,
				comboStep = combatSnap.comboStep,
				hasActiveAction = combatSnap.hasActiveAction,
				buffered = combatSnap.buffered,
				anim = animSnap.anim,
				layer15 = animSnap.layer15,
				hitstop = animSnap.hitstop,
				poseConflict = animSnap.poseConflict,
				pos = root.Position,
			}

			if check then
				assert(
					sample.velCount <= 1,
					`frame {sample.frame} ({string.format("%.3f", sample.t)}s): {sample.velCount} competing LinearVelocities on HumanoidRootPart`
				)
				assert(
					not sample.poseConflict,
					`frame {sample.frame}: Layer 2 ({sample.anim}) overwrote Layer 1.5 ({sample.layer15}) upper-body joints`
				)
			end
			table.insert(log, sample)
		end
		return log
	end

	return sim
end

return Harness
