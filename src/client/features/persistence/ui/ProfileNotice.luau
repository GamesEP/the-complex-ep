--!strict
--[[
	Tells a player their saved progress is still loading, or could not be loaded (RP-04), in the Lobby and in the Run.
	See docs/ui-design-system.md#toast and ui-mockups/design/notices.html.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attr = require(Shared.core.Attr)
local Config = require(Shared.core.Config)
local Text = require(Shared.core.Text)

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Client = script:FindFirstAncestor("Client")

local UI = require(Client.ui.Mount)
local Scaled = require(Client.ui.DesignScale)
local Layout = require(Client.ui.ScreenMetrics)
local Toasts = require(Client.ui.Toasts)
local TopStrip = require(Client.ui.TopStrip)
local hooks = require(Client.ui.hooks)
local Kit = require(Client.ui.kit)

local Theme = Kit.Theme

-- Whether `isOn` has been on for `seconds`.
local function useLate(isOn: boolean, seconds: number): boolean
	local isLate, setLate = React.useState(false)
	React.useEffect(function(): (() -> ())?
		setLate(false)
		if not isOn then
			return nil
		end
		local thread = task.delay(seconds, setLate, true)
		return function()
			if coroutine.status(thread) == "suspended" then
				task.cancel(thread)
			end
		end
	end, { isOn })
	return isOn and isLate
end

local function noOffer(): boolean
	return false
end

type Props = { world: Instance, isOfferOpen: (() -> boolean)? }

local function ProfileNotice(props: Props)
	local metrics = Scaled.useLayout()
	local status = hooks.useAttribute(Players.LocalPlayer, Attr.Player.ProfileStatus)
	local isWiped = hooks.useAttribute(props.world, Attr.World.WipeReviveActive) == true
	local hasOffer: boolean = hooks.useAtom(props.isOfferOpen or noOffer)
	local isDialogOpen: boolean = hooks.useAtom(Kit.isDialogOpen)
	local barEnd = TopStrip.useBarEnd(metrics)

	-- Nothing is said over the wipe offer, whose seconds are counted. The warning then has its whole time after it.
	local isUnsaved = Toasts.useOnce(status == "unsaved", isWiped, Config.PROFILE_NOTICE_SECONDS)
	local isLoading = useLate(status == "loading", Config.PROFILE_NOTICE_DELAY) and not isWiped

	local inset = Layout.inset()
	local place = if isDialogOpen
		then Toasts.overDialog(metrics, inset, barEnd)
		elseif props.isOfferOpen then Toasts.overFight(metrics, inset, barEnd, hasOffer)
		else Toasts.overLobby(metrics, inset, barEnd)
	TopStrip.useToast(place.isInStrip and (isUnsaved or isLoading))

	return React.createElement(Scaled.Frame, nil, {
		Toast = if isUnsaved or isLoading
			then React.createElement(Kit.Toast, {
				name = "ProfileNotice",
				text = Text.t(if isUnsaved then "profile.unsaved" else "profile.loading"),
				tone = if isUnsaved then Theme.EMBER else Theme.KINETIC,
				position = place.position,
				maxWidth = place.maxWidth,
			})
			else nil,
	})
end

local screen = {}

-- `isOfferOpen`: there are upgrade cards to pick. Without one this is the Lobby, which has no fight to keep off.
function screen.start(deps: { isOfferOpen: (() -> boolean)? })
	-- It is started before anything else, which must not wait for the world.
	task.spawn(function()
		local world = workspace:WaitForChild("World")
		UI.mount("ProfileNotice", function()
			return React.createElement(ProfileNotice, { world = world, isOfferOpen = deps.isOfferOpen })
		end, { layer = "NOTICE" })
	end)
end

return screen
