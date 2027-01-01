--!strict
--[[
	How a screen gets on screen: one React root per ScreenGui, wrapped in the layout provider.

	See docs/ui-architecture.md for why the container is the ScreenGui itself, why the provider
	sits above it, and what IgnoreGuiInset buys.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Packages = ReplicatedStorage:WaitForChild("Packages")
local React = require(Packages.react)
local ReactRoblox = require(Packages["react-roblox"])

local Scaled = require(script.Parent.DesignScale)
local Theme = require(script.Parent.theme.Palette)

local UI = {}

export type Layer =
	"HURT"
	| "HUD"
	| "BANNER"
	| "STATION"
	| "NEWS"
	| "MOMENT"
	| "MODAL"
	| "NOTICE"
	| "SETTINGS"
	| "DEV"
	| "CURSOR"
	| "CURTAIN"

export type Options = {
	-- Above or below the other screens, by its name in `Theme.LAYER`: `{ layer = "STATION" }`.
	layer: Layer?,
}

export type Screen = {
	root: any,
	gui: ScreenGui,
	destroy: () -> (),
}

-- Mounts `component` into a ScreenGui of its own. The component renders the *contents* — it does
-- not render a ScreenGui, because React does not own the container it was rooted on.
function UI.mount(name: string, component: any, options: Options?): Screen
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
	local settings: Options = options or {}

	local gui = Instance.new("ScreenGui")
	gui.Name = name
	-- The line this whole comment block is about.
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	-- The text is already in the player's language: Roblox must not match it against a table of its own.
	gui.AutoLocalize = false
	if settings.layer then
		gui.DisplayOrder = (Theme.LAYER :: any)[settings.layer]
	end
	gui.Parent = playerGui

	-- Wrapped in the layout provider rather than leaving each screen to place one: the metrics are
	-- screen-wide, and a screen's own root component is usually the thing that wants them — which
	-- it cannot do if the provider is somewhere inside what it renders.
	local root = ReactRoblox.createRoot(gui)
	root:render(React.createElement(Scaled.Provider, nil, {
		Screen = React.createElement(component),
	}))

	return {
		root = root,
		gui = gui,
		destroy = function()
			root:unmount()
			gui:Destroy()
		end,
	}
end

return UI
