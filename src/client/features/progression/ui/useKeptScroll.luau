--!strict
--[[
	A list that opens where it was: the second step of a compact screen takes the first one away, and
	going back builds it again. In design units, so a window of another size still means the same rows.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Client = script:FindFirstAncestor("Client")
local Scaled = require(Client.ui.DesignScale)

-- The ref for the scrolling frame, and what reads where it is now: 0 for a pane that does not scroll.
return function(startAt: number): (any, () -> number)
	local scale = Scaled.useLayout().scale
	local scrollRef = React.useRef(nil :: ScrollingFrame?)

	React.useEffect(function()
		if startAt <= 0 then
			return
		end
		-- The canvas is as tall as its rows only after they are laid out.
		task.defer(function()
			local frame = scrollRef.current
			if frame then
				frame.CanvasPosition = Vector2.new(0, startAt * scale)
			end
		end)
	end, {})

	local read = React.useCallback(function(): number
		local frame = scrollRef.current
		return if frame then frame.CanvasPosition.Y / scale else 0
	end, { scale })
	return scrollRef, read
end
