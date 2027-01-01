--!strict
--[[
	The one clock of the invitations and the party's notices: it ends them, and says how long is left.
	Outside React, and stopped while there are none of them, so a countdown renders nothing by itself:
	`PartyStore.inviteLeft` goes to a binding, and `inviteSeconds` changes once a second.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Charm = require(ReplicatedStorage:WaitForChild("Packages").charm)

local PartyStore = require(script.Parent.stores.PartyStore)

local PartyClock = {}

function PartyClock.start()
	local connection: RBXScriptConnection? = nil
	local function follow()
		local isNeeded = #PartyStore.invites() > 0 or PartyStore.notice() ~= nil
		if isNeeded and not connection then
			connection = RunService.Heartbeat:Connect(function()
				PartyStore.tick(workspace:GetServerTimeNow())
			end)
		elseif not isNeeded and connection then
			connection:Disconnect()
			connection = nil
		end
	end
	Charm.subscribe(PartyStore.invites, follow)
	Charm.subscribe(PartyStore.notice, follow)
	follow()
end

return PartyClock
