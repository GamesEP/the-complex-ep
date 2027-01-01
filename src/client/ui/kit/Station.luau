--!strict
--[[
	What every screen that opens and closes needs around it, so that while it is closed it costs one
	subscription: to whether it is open. The screen itself, with the atoms it reads, is mounted only
	while it is open, and gets the gamepad's focus and B from `MenuFocus`.

		React.createElement(Kit.Station, {
			name = "HubShop", open = ShopStore.open, onClose = close, isCovered = deps.isCovered,
			screen = ShopWindow, screenProps = deps,
		})

	`screen` is given `screenProps` and `focusRef` (for the row or the button the focus starts on),
	`isCovered` as a boolean it already follows, and `onClose`.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local MenuFocus = require(script.Parent.Parent.MenuFocus)
local hooks = require(script.Parent.Parent.hooks)
local Shapes = require(script.Parent.Shapes)

export type Props = {
	name: string,
	-- The store's atom.
	open: () -> boolean,
	onClose: () -> (),
	-- Whether another window is open over it: an atom, or a function that reads one.
	isCovered: (() -> boolean)?,
	screen: any,
	screenProps: any?,
}

-- What a screen is given besides its own props.
export type ScreenProps = { focusRef: any, isCovered: boolean, onClose: () -> () }

local function never(): boolean
	return false
end

local function Open(props: Props & { focusRef: any })
	return React.createElement(
		props.screen,
		Shapes.merge(props.screenProps or {}, {
			focusRef = props.focusRef,
			isCovered = hooks.useAtom(props.isCovered or never),
			onClose = props.onClose,
		})
	)
end

return function(props: Props): any
	local focusRef = MenuFocus.use({
		name = props.name,
		open = props.open,
		onClose = props.onClose,
		isCovered = props.isCovered,
	})
	if not hooks.useAtom(props.open) then
		return nil
	end
	return React.createElement(Open, Shapes.merge(props, { focusRef = focusRef }))
end
