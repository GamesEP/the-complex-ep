--!strict
--[[
	What the screen shows of the hits the player takes: how red each edge is, and up to
	`HURT_MARKS` arcs round the character, each one towards where a hit came from.

	Pure: `HurtOverlay` tells it the time and the camera, and draws `view`.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Charm = require(ReplicatedStorage:WaitForChild("Packages").charm)
local Config = require(ReplicatedStorage:WaitForChild("Shared").core.Config)

local HurtStore = {}

export type Edges = { top: number, right: number, bottom: number, left: number }
-- `angle` in degrees, clockwise from the top of the screen.
export type Mark = { angle: number, alpha: number }
export type View = { edges: Edges, marks: { Mark } }

type Hit = { angle: number?, strength: number, at: number }

local QUIET: View = { edges = { top = 0, right = 0, bottom = 0, left = 0 }, marks = {} }

HurtStore.view = Charm.atom(QUIET)

-- Oldest first.
local hits: { Hit } = {}

-- Where a point `delta` away from the player is on screen, for a camera that looks along `look`.
-- Nil if it is on top of the player.
function HurtStore.screenAngle(delta: Vector3, look: Vector3): number?
	local up = Vector3.new(look.X, 0, look.Z)
	local flat = Vector3.new(delta.X, 0, delta.Z)
	if up.Magnitude < 1e-3 or flat.Magnitude < 0.5 then
		return nil
	end
	up = up.Unit
	local right = Vector3.new(-up.Z, 0, up.X)
	return math.deg(math.atan2(flat:Dot(right), flat:Dot(up)))
end

-- A hit is never faint, and one that takes `HURT_FULL_SHARE` of the maximum health is the strongest.
function HurtStore.strength(share: number): number
	local least = Config.HURT_MIN_STRENGTH
	return least + (1 - least) * math.clamp(share / Config.HURT_FULL_SHARE, 0, 1)
end

-- The angle between two directions, from 0 to 180.
local function apart(a: number, b: number): number
	return math.abs((a - b + 180) % 360 - 180)
end

function HurtStore.add(share: number, angle: number?, now: number)
	local strength = HurtStore.strength(share)
	-- One attacker that keeps hitting, or a pool that ticks, is one mark that stays on.
	for i, hit in ipairs(hits) do
		local isSame = if angle and hit.angle
			then apart(angle, hit.angle) <= Config.HURT_MERGE_DEG
			else angle == hit.angle
		if isSame then
			local left = 1 - (now - hit.at) / Config.HURT_SECONDS
			strength = math.max(strength, hit.strength * left)
			table.remove(hits, i)
			break
		end
	end
	table.insert(hits, { angle = angle, strength = strength, at = now })
	if #hits > Config.HURT_MARKS then
		table.remove(hits, 1)
	end
end

-- Publishes how it all looks at `now`. False once there is nothing left to show.
function HurtStore.step(now: number): boolean
	for i = #hits, 1, -1 do
		if now - hits[i].at >= Config.HURT_SECONDS then
			table.remove(hits, i)
		end
	end
	if #hits == 0 then
		HurtStore.view(QUIET)
		return false
	end
	local edges: Edges = { top = 0, right = 0, bottom = 0, left = 0 }
	local marks: { Mark } = {}
	for _, hit in ipairs(hits) do
		local left = 1 - (now - hit.at) / Config.HURT_SECONDS
		local alpha = hit.strength * left
		if hit.angle then
			local angle = math.rad(hit.angle)
			edges.top = math.max(edges.top, math.cos(angle) * alpha)
			edges.right = math.max(edges.right, math.sin(angle) * alpha)
			edges.bottom = math.max(edges.bottom, -math.cos(angle) * alpha)
			edges.left = math.max(edges.left, -math.sin(angle) * alpha)
			-- The arc says where to look, so it stays clear until the end of its time.
			table.insert(marks, { angle = hit.angle, alpha = math.sqrt(left) })
		else
			edges.top = math.max(edges.top, alpha)
			edges.right = math.max(edges.right, alpha)
			edges.bottom = math.max(edges.bottom, alpha)
			edges.left = math.max(edges.left, alpha)
		end
	end
	HurtStore.view({ edges = edges, marks = marks })
	return true
end

function HurtStore.clear()
	table.clear(hits)
	HurtStore.view(QUIET)
end

function HurtStore.selfTest()
	local function near(a: number?, b: number): boolean
		return a ~= nil and math.abs(a - b) < 1e-3
	end
	-- A camera looking down and to the north-east.
	local look = Vector3.new(1, -1.4, -1)
	assert(near(HurtStore.screenAngle(Vector3.new(5, 0, -5), look), 0), "ahead of the camera is up")
	assert(near(HurtStore.screenAngle(Vector3.new(5, 3, 5), look), 90), "to its right is right")
	assert(near(HurtStore.screenAngle(Vector3.new(-5, 0, -5), look), -90), "to its left is left")
	assert(HurtStore.screenAngle(Vector3.new(0, 9, 0), look) == nil, "straight above has no side")
	assert(HurtStore.strength(0.001) >= Config.HURT_MIN_STRENGTH and HurtStore.strength(1) == 1, "from least to full")

	HurtStore.clear()
	HurtStore.add(1, 90, 0)
	assert(HurtStore.step(0), "there is something to show")
	local view = HurtStore.view()
	assert(near(view.edges.right, 1) and near(view.edges.left, 0) and near(view.edges.top, 0), "only the side hit")
	assert(#view.marks == 1 and view.marks[1].angle == 90, "one mark towards it")
	HurtStore.add(1, 90 + Config.HURT_MERGE_DEG - 1, 0.1)
	HurtStore.step(0.1)
	assert(#HurtStore.view().marks == 1, "a second hit from the same side renews the mark")
	HurtStore.add(1, -179, 0.1)
	HurtStore.add(1, 179, 0.1)
	HurtStore.step(0.1)
	assert(#HurtStore.view().marks == 2, "the two sides of 180 degrees are the same side")
	HurtStore.add(1, nil, 0.1)
	HurtStore.step(0.1)
	view = HurtStore.view()
	assert(#view.marks == 2 and near(view.edges.left, 1), "no known origin: every edge, no mark")
	HurtStore.add(1, 0, 0.1)
	HurtStore.step(0.1)
	assert(#HurtStore.view().marks <= Config.HURT_MARKS, "never more than the limit")
	assert(not HurtStore.step(0.1 + Config.HURT_SECONDS) and #HurtStore.view().marks == 0, "it all ends")
end

return HurtStore
