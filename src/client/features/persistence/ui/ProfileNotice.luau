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
local Scaled = require(Client.ui.DesignScale)
local Toast = require(Client.ui.Toast)
local hooks = require(Client.ui.hooks)
local ui = require(Client.ui.theme.Widgets)

local DISPLAY_ORDER = 56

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

	-- Compared with the live status so a settled load never flashes its old notice for a frame.
	local notice = if shown == status then NOTICES[status] else nil

	return React.createElement(Scaled.Frame, nil, {
		Card = notice and React.createElement(Toast, {
			name = "ProfileNotice",
			text = notice.text,
			accent = notice.accent,
		}),
	})
end

local screen = {}

function screen.start()
	return UI.mount("ProfileNotice", ProfileNotice, { displayOrder = DISPLAY_ORDER })
end

return screen
