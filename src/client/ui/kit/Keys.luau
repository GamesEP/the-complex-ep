--!strict
--[[
	The two inputs a window owns itself (docs/ui-design-system.md, "Interaction"): `Enter` presses its
	primary, and the gamepad's B goes back a step where there is one. Closing with B is `MenuFocus`'s.
]]

local ContextActionService = game:GetService("ContextActionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Client = script:FindFirstAncestor("Client")
local SoundPlayer = require(Client.core.SoundPlayer)

local Keys = {}

-- Over `MenuFocus` (High + 55), which would close the whole window; under a slider (High + 80).
Keys.WINDOW = Enum.ContextActionPriority.High.Value + 56
-- A modal's are over the window it covers, whichever of the two bound last.
Keys.MODAL = Enum.ContextActionPriority.High.Value + 70

-- `onPress` is nil while there is nothing for the key to do. The key is then the game's, unless it is
-- `isHeld`: a modal keeps both of its keys, or a press it refuses would act on what it covers.
function Keys.use(name: string, key: Enum.KeyCode, priority: number, onPress: (() -> ())?, isHeld: boolean?)
	local latest = React.useRef({} :: { onPress: (() -> ())?, isHeld: boolean? })
	latest.current = { onPress = onPress, isHeld = isHeld }
	local isBound = onPress ~= nil or isHeld == true
	React.useEffect(function(): (() -> ())?
		if not isBound then
			return nil
		end
		ContextActionService:BindActionAtPriority(name, function(_, state: Enum.UserInputState)
			local now = latest.current
			local press = if now then now.onPress else nil
			if UserInputService:GetFocusedTextBox() or not (press or (now and now.isHeld)) then
				return Enum.ContextActionResult.Pass
			end
			if press and state == Enum.UserInputState.Begin then
				SoundPlayer.play("uiClick")
				press()
			end
			return Enum.ContextActionResult.Sink
		end, false, priority, key)
		return function()
			ContextActionService:UnbindAction(name)
		end
	end, { name :: any, key, priority, isBound })
end

return Keys
