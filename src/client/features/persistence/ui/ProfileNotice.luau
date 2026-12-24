--!strict
-- Tells a player their saved progress is still loading, or could not be loaded (RP-04).
-- See docs/ui-design-system.md#toast.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attr = require(Shared.core.Attr)
local Config = require(Shared.core.Config)

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Client = script:FindFirstAncestor("Client")

local UI = require(Client.ui.Mount)
local Layout = require(Client.ui.ScreenMetrics)
local Scaled = require(Client.ui.DesignScale)
local hooks = require(Client.ui.hooks)
local ui = require(Client.ui.theme.Widgets)

local DISPLAY_ORDER = 56
local TEXT_SIZE = 14
local PADDING = 10

local NOTICES = {
	loading = {
		text = "Cargando tu progreso…",
		accent = ui.KINETIC,
		delay = Config.PROFILE_NOTICE_DELAY,
		duration = nil :: number?,
	},
	unsaved = {
		text = "No pudimos cargar tu progreso. Lo que ganes en esta sesión no se guardará.",
		accent = ui.EMBER,
		delay = 0,
		duration = Config.PROFILE_NOTICE_SECONDS :: number?,
	},
}

local function ProfileNotice()
	local metrics = Scaled.useLayout()
	local status = hooks.useAttribute(Players.LocalPlayer, Attr.Player.ProfileStatus)
	local shown, setShown = React.useState(nil :: string?)

	React.useEffect(function(): (() -> ())?
		setShown(nil)
		local notice = NOTICES[status]
		if not notice then
			return nil
		end
		local thread = task.spawn(function()
			if notice.delay > 0 then
				task.wait(notice.delay)
			end
			setShown(status)
			if notice.duration then
				task.wait(notice.duration)
				setShown(nil)
			end
		end)
		return function()
			task.cancel(thread)
		end
	end, { status })

	-- Wide: under the upgrade cards. Compact has no room there, so it takes the banner's header slot
	-- for a moment, between the sector pill and the cards. Only a screen so narrow that the text
	-- wraps to two lines lets it reach the cards.
	local stack = ui.upgradeBanner(metrics.compact, Layout.inset())
	local top = if metrics.compact then stack.top else stack.top + stack.header + stack.gap + stack.card + stack.gap

	-- Compared with the live status so a settled load never flashes its old notice for a frame.
	local notice = if shown == status then NOTICES[status] else nil

	return React.createElement(Scaled.Frame, nil, {
		Card = notice and React.createElement(ui.Panel, {
			name = "ProfileNotice",
			size = UDim2.fromOffset(0, 0),
			automaticSize = Enum.AutomaticSize.XY,
			padding = PADDING,
			accentColor = notice.accent,
			anchorPoint = Vector2.new(0.5, 0),
			position = UDim2.new(0.5, 0, 0, top),
		}, {
			Text = React.createElement("TextLabel", {
				Size = UDim2.fromOffset(0, 0),
				AutomaticSize = Enum.AutomaticSize.XY,
				BackgroundTransparency = 1,
				Font = ui.BODY_FONT,
				TextSize = TEXT_SIZE,
				TextColor3 = ui.TEXT,
				-- One line wherever it fits; a narrower screen wraps it instead of clipping it.
				TextWrapped = true,
				Text = notice.text,
			}, {
				MaxWidth = React.createElement("UISizeConstraint", {
					MaxSize = Vector2.new(metrics.room.X - 2 * (ui.MARGIN + PADDING) - ui.ACCENT_WIDTH, math.huge),
				}),
			}),
		}),
	})
end

local screen = {}

function screen.start()
	return UI.mount("ProfileNotice", ProfileNotice, { displayOrder = DISPLAY_ORDER })
end

return screen
