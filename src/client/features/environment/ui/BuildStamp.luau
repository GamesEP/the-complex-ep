--!strict
--[[
	A label at the top left of every non-production client saying which environment and which
	commit this is.

	It is here because the two experiences look identical from the inside. Without it, "the fix
	did nothing" and "you were in the other universe" are the same screenshot, and a bug report
	from the dev experience gets triaged as a production incident. Thirty lines to never spend
	an afternoon on that again. See docs/environments.md#what-is-live.

	**Never mounted in production** — the client bootstrap is what decides, so this file cannot
	be the reason it leaks into a real player's screen.

	It sits in the strip of Roblox's own bar, right after Roblox's buttons: every screen of ours starts
	under that strip, so there it covers no HUD, station or dialog on any device. `TopStrip` says what else
	shares it: the DevPanel's buttons, before which it ends, and a toast, while which it is away.
	Designed in ui-mockups/design/notices.html.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Build = require(Shared.core.Build)
local Environment = require(Shared.core.Environment)

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Client = script:FindFirstAncestor("Client")

local UI = require(Client.ui.Mount)
local Layout = require(Client.ui.ScreenMetrics)
local Scaled = require(Client.ui.DesignScale)
local TopStrip = require(Client.ui.TopStrip)
local hooks = require(Client.ui.hooks)
local Kit = require(Client.ui.kit)

local Theme = Kit.Theme
local SPACE = Theme.SPACE

-- The commit first: on a narrow strip the end of the line is cut, and the commit is what the stamp is for.
local function commitLabel(): string
	return if Build.isStamped()
		then `{Build.SHORT}{if Build.DIRTY then "+dirty" else ""} {Build.BRANCH}`
		else Build.label()
end

local function BuildStamp()
	local metrics = Scaled.useLayout()
	local isStripTaken = hooks.useAtom(TopStrip.isTaken)
	local left, right = TopStrip.stamp(metrics, TopStrip.useBarEnd(metrics))
	local most = right - left - 2 * SPACE.XS - Theme.ACCENT_WIDTH

	local function line(name: string, text: string, color: Color3, order: number): any
		return React.createElement(Kit.Text, {
			name = name,
			role = "LABEL",
			text = text,
			color = color,
			isUpper = order == 1,
			isFitted = true,
			isTruncated = true,
			layoutOrder = order,
			children = {
				Limit = React.createElement("UISizeConstraint", { MaxSize = Vector2.new(most, math.huge) }),
			},
		})
	end

	return React.createElement(Scaled.Frame, nil, {
		Stamp = if isStripTaken
			then nil
			else React.createElement(Kit.Panel, {
				name = "BuildStamp",
				tone = Theme.FOCUS,
				pad = SPACE.XS,
				gap = 0,
				anchorPoint = Vector2.new(0, 0.5),
				position = UDim2.fromOffset(left, Layout.inset() / 2),
			}, {
				Environment = line("StampEnvironment", Environment.name(), Theme.FOCUS, 1),
				Commit = line("StampCommit", commitLabel(), Theme.MUTED, 2),
				Unregistered = if Environment.isRegistered()
					then nil
					else line("StampUnregistered", "unregistered universe", Theme.MUTED, 3),
			}),
	})
end

local screen = {}

function screen.start()
	-- A label: it sinks no input.
	return UI.mount("BuildStamp", BuildStamp, { layer = "DEV" })
end

return screen
