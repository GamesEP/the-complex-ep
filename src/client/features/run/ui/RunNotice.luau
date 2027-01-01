--!strict
--[[
	The toasts of a run, one at a time, over the fight and over the result. First the trip to the Lobby
	of somebody who is in the next run while it goes on (docs/places.md#the-way-back): if it fails for
	good they can ask again here, and the result screen is the only other place that can. Then `RunNews`.
]]

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attr = require(Shared.core.Attr)
local Config = require(Shared.core.Config)
local Remotes = require(Shared.core.Net.Remotes)
local Text = require(Shared.core.Text)
local Prompts = require(Shared.features.controls.Prompts)

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Client = script:FindFirstAncestor("Client")

local RunNews = require(Client.features.run.stores.RunNews)
local UI = require(Client.ui.Mount)
local Layout = require(Client.ui.ScreenMetrics)
local Scaled = require(Client.ui.DesignScale)
local Toasts = require(Client.ui.Toasts)
local TopStrip = require(Client.ui.TopStrip)
local hooks = require(Client.ui.hooks)
local Keys = require(Client.ui.kit.Keys)
local Kit = require(Client.ui.kit)

local Theme = Kit.Theme

-- The gamepad's button for asking again. Nothing has the focus in a fight, and this one is free while there is
-- no upgrade to pick: it is the fourth card's, which is the name its prompt goes by.
local RETRY_ACTION: Prompts.Action = "card4"
local RETRY_BUTTON = Enum.KeyCode.DPadDown

local function askAgain()
	Remotes.ReturnToHub:FireServer()
end

type Props = { world: Instance, isOfferOpen: () -> boolean, isCovered: () -> boolean }

local function RunNotice(props: Props)
	local metrics = Scaled.useLayout()
	local isGamepad = Scaled.useInput().mode == "gamepad"
	local player = Players.LocalPlayer
	local trip = hooks.useAttribute(player, Attr.Player.ReturnTrip)
	local status = hooks.useAttribute(player, Attr.Player.ProfileStatus)
	local runState = hooks.useAttribute(props.world, Attr.World.RunState)
	local isWiped = hooks.useAttribute(props.world, Attr.World.WipeReviveActive) == true
	local hasOffer: boolean = hooks.useAtom(props.isOfferOpen)
	local isCovered: boolean = hooks.useAtom(props.isCovered)
	local waiting: { RunNews.News } = hooks.useAtom(RunNews.waiting)
	local isFighting = runState == "fighting" or runState == "transition"
	-- With a button it waits for the pick where it would be on the cards, or where they have its button. And
	-- nothing is said over the wipe offer. What waits has its whole time when it is shown.
	local isHeld = isWiped or (hasOffer and (metrics.compact or isGamepad))
	local isFailedShown = Toasts.useOnce(isFighting and trip == "failed", isHeld, Config.RETURN_NOTICE_SECONDS)
	-- A press meant for the fight, or for the card that was there, is not an answer.
	local isArmed = Kit.useArmed("RunNoticeRetry", Config.UI_ARM_SECONDS, isFailedShown)
	-- `ProfileNotice` is in the same place while it has something to say, which it counts the same way.
	local isUnsavedShown = Toasts.useOnce(status == "unsaved", isWiped, Config.PROFILE_NOTICE_SECONDS)
	local isPlaceTaken = status == "loading" or isUnsavedShown

	local isGoing = isFighting and trip == "going" and not isWiped
	local hasTrip = isGoing or isFailedShown
	local news = if hasTrip or isPlaceTaken or isWiped then nil else waiting[1]

	local isRetryLive = isFailedShown and not isCovered and not hasOffer
	Keys.use("RunNoticeRetry", RETRY_BUTTON, Keys.WINDOW, if isRetryLive and isArmed then askAgain else nil)

	React.useEffect(function(): (() -> ())?
		if not news then
			return nil
		end
		local thread = task.delay(Config.RUN_NEWS_SECONDS, RunNews.finish, news)
		return function()
			-- `finish` renders again from inside this very thread, which cannot cancel itself.
			if coroutine.status(thread) == "suspended" then
				task.cancel(thread)
			end
		end
	end, { news })

	local barEnd = TopStrip.useBarEnd(metrics)
	local place = if isFighting
		then Toasts.overFight(metrics, Layout.inset(), barEnd, hasOffer)
		else Toasts.overDialog(metrics, Layout.inset(), barEnd)
	TopStrip.useToast(place.isInStrip and (hasTrip or news ~= nil))
	local toast: any = nil
	if hasTrip then
		toast = React.createElement(Kit.Toast, {
			-- It enters again when it turns from going to failed.
			key = if isGoing then "going" else "failed",
			name = "ReturnNotice",
			text = Text.t(if isGoing then "run.returning" else "run.returnFailed"),
			tone = if isGoing then Theme.KINETIC else Theme.EMBER,
			actions = if isGoing
				then nil
				else {
					{
						name = "Retry",
						text = Text.t("run.retry"),
						glyph = if isGamepad then RETRY_ACTION else nil,
						isDisabled = not isArmed,
						onActivated = askAgain,
					} :: Kit.ButtonProps,
				},
			position = place.position,
			maxWidth = place.maxWidth,
		})
	elseif news then
		toast = React.createElement(Kit.Toast, {
			key = `news{news.id}`,
			name = "RunNews",
			text = news.text,
			tone = if news.isWarning then Theme.EMBER else Theme.KINETIC,
			position = place.position,
			maxWidth = place.maxWidth,
		})
	end
	-- In a list, so the key above is the toast's own.
	return React.createElement(Scaled.Frame, nil, { toast })
end

local screen = {}

-- `isOfferOpen`: there are upgrade cards to pick. `isCovered`: the settings window is open, and the keys are its own.
function screen.start(deps: { isOfferOpen: () -> boolean, isCovered: () -> boolean })
	local world = workspace:WaitForChild("World")
	Remotes.RunNotice.OnClientEvent:Connect(function(message: any)
		RunNews.add(Text.render(message), false)
	end)
	local function readProtocols()
		local text = world:GetAttribute(Attr.World.ProtocolNotice)
		if type(text) ~= "string" or text == "" then
			return
		end
		-- An attribute holds no table, so this one message comes as JSON (`ActiveProtocols.beginRun`).
		local isRead, message = pcall(HttpService.JSONDecode, HttpService, text)
		if isRead then
			RunNews.add(Text.render(message), true)
		end
	end
	world:GetAttributeChangedSignal(Attr.World.ProtocolNotice):Connect(readProtocols)
	readProtocols()

	return UI.mount("RunNotice", function()
		return React.createElement(RunNotice, {
			world = world,
			isOfferOpen = deps.isOfferOpen,
			isCovered = deps.isCovered,
		})
	end, { layer = "NOTICE" })
end

return screen
