--!strict
--[[
	A touch button that is held: pressed and let go. The release follows the finger and not the
	button, or a thumb that slides off it before lifting would leave a guard up for good; and it is
	sent when the button goes away under the finger.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Hold = {}

type Latest = { onPress: (() -> ())?, onRelease: (() -> ())? }

-- The handler for the button's `InputBegan`: the same one for as long as it is mounted.
function Hold.use(onPress: (() -> ())?, onRelease: (() -> ())?): (rbx: Instance, input: InputObject) -> ()
	local latest = React.useRef({} :: Latest)
	latest.current = { onPress = onPress, onRelease = onRelease }

	local hold = React.useMemo(function()
		local following: RBXScriptConnection? = nil
		local function release()
			if not following then
				return
			end
			following:Disconnect()
			following = nil
			local now = latest.current
			if now and now.onRelease then
				now.onRelease()
			end
		end
		local function begin(_: Instance, input: InputObject)
			-- A finger that slides in from elsewhere is reported too, already moving.
			if input.UserInputState ~= Enum.UserInputState.Begin then
				return
			end
			local kind = input.UserInputType
			if kind ~= Enum.UserInputType.Touch and kind ~= Enum.UserInputType.MouseButton1 then
				return
			end
			release()
			local now = latest.current
			if now and now.onPress then
				now.onPress()
			end
			following = input:GetPropertyChangedSignal("UserInputState"):Connect(function()
				local state = input.UserInputState
				if state == Enum.UserInputState.End or state == Enum.UserInputState.Cancel then
					release()
				end
			end)
		end
		return { begin = begin, release = release }
	end, {})

	React.useEffect(function()
		return hold.release
	end, {})
	return hold.begin
end

return Hold
