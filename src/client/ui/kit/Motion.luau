--!strict
--[[
	How the kit moves (docs/ui-design-system.md, "Motion"). Every value is a binding that a frame
	signal writes only while it is on its way, so nothing renders again and a screen at rest costs
	nothing. ui-mockups/shared/kit.css has the same durations as transitions.
]]

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Theme = require(script.Parent.Parent.theme.Palette)

local Motion = {}

-- The presences on their way out. Weak: a presence is its component's.
local leaving: { [any]: boolean } = setmetatable({}, { __mode = "k" }) :: any

-- What leaves takes this much of what it took to enter.
local LEAVE_SHARE = 2 / 3

export type Options = {
	-- Where it starts when it mounts. Without it, it mounts at its goal.
	from: any?,
	style: Enum.EasingStyle?,
	direction: Enum.EasingDirection?,
	-- Something that travels or grows, which reduced motion puts straight at its goal. A colour still fades.
	isMovement: boolean?,
}

function Motion.isReduced(): boolean
	return GuiService.ReducedMotionEnabled
end

local function between(from: any, to: any, alpha: number): any
	return if type(from) == "number" then from + (to - from) * alpha else from:Lerp(to, alpha)
end

-- A binding that goes to `goal` whenever it changes, from wherever it is. Numbers, colours, UDim2s.
function Motion.use(goal: any, seconds: number, options: Options?): any
	local given: Options = options or {}
	local start = if given.from ~= nil and not (given.isMovement and Motion.isReduced()) then given.from else goal
	local value, setValue = React.useBinding(start)
	local current = React.useRef(start)

	React.useLayoutEffect(function(): (() -> ())?
		local from = current.current
		if from == goal then
			return nil
		end
		if seconds <= 0 or (given.isMovement and Motion.isReduced()) then
			current.current = goal
			setValue(goal)
			return nil
		end
		local startedAt = os.clock()
		local connection: RBXScriptConnection
		connection = RunService.RenderStepped:Connect(function()
			local alpha = math.min((os.clock() - startedAt) / seconds, 1)
			local eased = TweenService:GetValue(
				alpha,
				given.style or Enum.EasingStyle.Quad,
				given.direction or Enum.EasingDirection.Out
			)
			local now = if alpha >= 1 then goal else between(from, goal, eased)
			current.current = now
			setValue(now)
			if alpha >= 1 then
				connection:Disconnect()
			end
		end)
		return function()
			connection:Disconnect()
		end
	end, { goal })

	return value
end

-- For something that opens and closes: whether to draw it, and a binding from 0 (away) to 1 (there)
-- to hand to `Kit.Window`, `Kit.Modal`, `Kit.Moment` or `Kit.Toast` as `presence`. It stays drawn
-- while it leaves. Without this a window only animates in.
function Motion.usePresence(isOpen: boolean, seconds: number?): (boolean, any)
	local enter = seconds or Theme.MOTION.BASE
	local leave = enter * LEAVE_SHARE
	local isShown, setShown = React.useState(isOpen)
	local presence = Motion.use(if isOpen then 1 else 0, if isOpen then enter else leave, {
		from = 0,
		direction = if isOpen then Enum.EasingDirection.Out else Enum.EasingDirection.In,
		isMovement = true,
	})
	leaving[presence] = not isOpen
	React.useEffect(function(): (() -> ())?
		if isOpen then
			setShown(true)
			return nil
		end
		local hide = task.delay(if Motion.isReduced() then 0 else leave, setShown, false)
		return function()
			task.cancel(hide)
		end
	end, { isOpen })
	return isOpen or isShown, presence
end

-- Whether what has this presence is closing. It is still drawn, and must take no input.
function Motion.isLeaving(presence: any?): boolean
	return presence ~= nil and leaving[presence] == true
end

-- The presence of something that was not given one: it enters when it mounts.
function Motion.useEntrance(presence: any?, seconds: number?): any
	local own = Motion.use(1, seconds or Theme.MOTION.BASE, { from = 0, isMovement = true })
	return if presence ~= nil then presence else own
end

-- One beat for everything that pulses, so a tree of affordable nodes breathes together and costs one
-- connection, which is there while something uses it.
local beat, setBeat = React.createBinding(0)
local still = React.createBinding(0)
local beating = 0
local beatConnection: RBXScriptConnection? = nil

local function holdBeat(): () -> ()
	beating += 1
	if not beatConnection then
		beatConnection = RunService.RenderStepped:Connect(function()
			setBeat((1 - math.cos(os.clock() / Theme.MOTION.PULSE * 2 * math.pi)) / 2)
		end)
	end
	return function()
		beating -= 1
		if beating == 0 and beatConnection then
			beatConnection:Disconnect()
			beatConnection = nil
		end
	end
end

-- 0 to 1 and back, for an affordable node or a live prompt. Still, at 0, when off or with reduced motion.
function Motion.usePulse(isOn: boolean): any
	local isBeating = isOn and not Motion.isReduced()
	React.useEffect(function(): (() -> ())?
		return if isBeating then holdBeat() else nil
	end, { isBeating })
	return if isBeating then beat else still
end

return Motion
