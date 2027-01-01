--!strict
--[[
	`React.memo` for the kit's leaves. A screen writes `icon = React.createElement(Kit.Emblem, …)`
	inside its render, which is a new table each time, so the comparison looks inside an element: the
	same component with the same props is the same thing. Functions are compared by identity: give a
	list one handler and an `id` per row, and not one closure per row.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

-- Past this the props are somebody's data and not a few nested elements.
local MAX_DEPTH = 5

local function isSame(a: any, b: any, depth: number): boolean
	if a == b then
		return true
	end
	-- A binding has a metatable, and is only ever itself.
	if type(a) ~= "table" or type(b) ~= "table" or depth > MAX_DEPTH or getmetatable(a) or getmetatable(b) then
		return false
	end
	if a["$$typeof"] ~= nil then
		return a.type == b.type and a.key == b.key and a.ref == b.ref and isSame(a.props, b.props, depth + 1)
	end
	for key, value in a do
		if not isSame(value, b[key], depth + 1) then
			return false
		end
	end
	for key in b do
		if a[key] == nil then
			return false
		end
	end
	return true
end

return function(component: any): any
	return React.memo(component, function(before: any, after: any): boolean
		return isSame(before, after, 0)
	end)
end
