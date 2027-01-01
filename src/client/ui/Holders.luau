--!strict
--[[
	"Is anybody doing this right now", for something several screens can do at once: an atom that is true while at
	least one component that is mounted says so. `Kit.isDialogOpen` and `TopStrip.isTaken` are two.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Packages = ReplicatedStorage:WaitForChild("Packages")
local Charm = require(Packages.charm)
local React = require(Packages.react)

local Holders = {}

export type Holders = {
	isHeld: (() -> boolean) & ((boolean) -> boolean),
	use: (isHolding: boolean) -> (),
}

function Holders.create(): Holders
	local isHeld = Charm.atom(false)
	local count = 0

	local function add(change: number)
		count += change
		isHeld(count > 0)
	end

	return {
		isHeld = isHeld :: any,
		-- Before the frame is drawn: what gives way to the holder is never seen with it.
		use = function(isHolding: boolean)
			React.useLayoutEffect(function(): (() -> ())?
				if not isHolding then
					return nil
				end
				add(1)
				return function()
					add(-1)
				end
			end, { isHolding })
		end,
	}
end

return Holders
