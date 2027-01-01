--!strict
--[[
	Where a component draws. The ScreenGuis run `ZIndexBehavior.Global`, where a child with a low
	ZIndex is hidden by its own container, so every container raises what is inside it through this
	context and nothing numbers itself by hand. A `zIndex` prop is an offset from that, for two
	siblings that overlap.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Context = React.createContext(1)

local Layer = {}

-- What a modal adds, so it covers any window drawn in the same ScreenGui.
Layer.MODAL = 100

function Layer.use(offset: number?): number
	return React.useContext(Context) + (offset or 0)
end

-- The children of something drawn up to `at`. Adds no instance.
function Layer.at(at: number, children: any): any
	return React.createElement(Context.Provider, { value = at }, children)
end

-- The same as a component, for a screen's own frame: `{ above = 2 }`.
function Layer.Raise(props: { above: number, children: any? })
	return Layer.at(Layer.use(props.above), props.children)
end

return Layer
