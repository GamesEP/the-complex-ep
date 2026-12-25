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

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Client = script:FindFirstAncestor("Client")

local RunNews = require(Client.features.run.stores.RunNews)
local UI = require(Client.ui.Mount)
local Scaled = require(Client.ui.DesignScale)
local Toast = require(Client.ui.Toast)
local hooks = require(Client.ui.hooks)
local ui = require(Client.ui.theme.Widgets)

local DISPLAY_ORDER = 56
local RETRY_SIZE = Vector2.new(150, 44)

-- Whether `isOn` turned on less than `seconds` ago.
local function useFirstSeconds(isOn: boolean, seconds: number): boolean
	local isFirst, setFirst = React.useState(false)
	React.useEffect(function(): (() -> ())?
		setFirst(isOn)
		if not isOn then
			return nil
		end
		local thread = task.delay(seconds, setFirst, false)
		return function()
			task.cancel(thread)
		end
	end, { isOn })
	return isOn and isFirst
end

local function tripCard(isGoing: boolean, hasFailed: boolean): any
	if isGoing then
		return React.createElement(Toast, {
			name = "ReturnNotice",
			text = Text.t("run.returning"),
			accent = ui.KINETIC,
		})
	elseif hasFailed then
		return React.createElement(Toast, {
			name = "ReturnNotice",
			text = Text.t("run.returnFailed"),
			accent = ui.EMBER,
			action = React.createElement(ui.Button, {
				name = "Retry",
				order = 2,
				size = UDim2.fromOffset(RETRY_SIZE.X, RETRY_SIZE.Y),
				text = Text.t("run.retry"),
				onActivated = function()
					Remotes.ReturnToHub:FireServer()
				end,
			}),
		})
	end
	return nil
end

local function RunNotice(props: { world: Instance })
	local player = Players.LocalPlayer
	local trip = hooks.useAttribute(player, Attr.Player.ReturnTrip)
	local status = hooks.useAttribute(player, Attr.Player.ProfileStatus)
	local runState = hooks.useAttribute(props.world, Attr.World.RunState)
	local waiting: { RunNews.News } = hooks.useAtom(RunNews.waiting)
	local isFighting = runState == "fighting" or runState == "transition"
	local isFailedShown = useFirstSeconds(isFighting and trip == "failed", Config.RETURN_NOTICE_SECONDS)
	-- `ProfileNotice` is in the same place while it has something to say.
	local isUnsavedShown = useFirstSeconds(status == "unsaved", Config.PROFILE_NOTICE_SECONDS)
	local isPlaceTaken = status == "loading" or isUnsavedShown

	local card = tripCard(isFighting and trip == "going", isFailedShown)
	local news = if card or isPlaceTaken then nil else waiting[1]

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

	if news then
		card = React.createElement(Toast, {
			name = "RunNews",
			text = news.text,
			accent = if news.isWarning then ui.EMBER else ui.KINETIC,
		})
	end
	return React.createElement(Scaled.Frame, nil, { Card = card })
end

local screen = {}

function screen.start()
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
		return React.createElement(RunNotice, { world = world })
	end, { displayOrder = DISPLAY_ORDER })
end

return screen
