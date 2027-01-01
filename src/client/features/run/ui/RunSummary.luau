--!strict
--[[
	How the run went, on the result: rooms, time, enemies, difficulty, the player's style grade (CD-04)
	and who brought its blessings. Hook-free: `RunResult` reads the attributes and passes them in.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.core.Config)
local Difficulty = require(Shared.core.Difficulty)
local Text = require(Shared.core.Text)
local Blessings = require(Shared.features.monetization.Blessings)
local StyleRank = require(Shared.features.style.StyleRank)

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Client = script:FindFirstAncestor("Client")
local Kit = require(Client.ui.kit)

local Theme = Kit.Theme
local create = React.createElement

export type Summary = {
	difficulty: Config.DifficultyDef,
	floor: number,
	floorCount: number,
	roomsCleared: number,
	totalRoomCount: number,
	elapsed: number,
	kills: number,
	styleAverage: number,
	styleBest: number,
	-- "Bendición del Filo, de Ana", one per blessing of the run.
	credits: { string },
}

local RunSummary = {}

local function number(value: any, default: number): number
	return if type(value) == "number" then value else default
end

-- `world` and `player` hold attributes by name.
function RunSummary.read(world: { [string]: any }, player: { [string]: any }): Summary
	local floorCount = math.floor(number(world.FloorCount, Config.FLOORS_PER_RUN))
	return {
		difficulty = Difficulty.get(world.Difficulty),
		floor = math.floor(number(world.Floor, 1)),
		floorCount = floorCount,
		roomsCleared = math.floor(number(world.RoomsCleared, 0)),
		totalRoomCount = math.floor(number(world.TotalRoomCount, Config.ROOMS_PER_FLOOR * floorCount)),
		elapsed = number(world.RunElapsed, 0),
		kills = math.floor(number(world.RunKills, 0)),
		styleAverage = number(player.StyleAverage, 1),
		styleBest = number(player.StyleBest, 1),
		credits = Blessings.credits(world),
	}
end

local function duration(seconds: number): string
	local total = math.max(math.floor(seconds + 0.5), 0)
	return string.format("%02d:%02d", total // 60, total % 60)
end

export type Props = {
	summary: Summary,
	-- Of the rooms: how the run ended.
	tone: Color3,
	hasHead: boolean,
	width: UDim,
	layoutOrder: number,
}

function RunSummary.Column(props: Props): any
	local summary = props.summary
	local function fact(order: number, id: string, value: string, tone: Color3?): any
		return create(Kit.Fact, {
			name = `Fact_{id}`,
			label = Text.t(`result.{id}`),
			value = value,
			tone = tone,
			layoutOrder = order,
		})
	end
	local facts: { [string]: any } = {
		Rooms = fact(1, "rooms", `{summary.roomsCleared} / {summary.totalRoomCount}`, props.tone),
		Time = fact(2, "time", duration(summary.elapsed)),
		Kills = fact(3, "kills", Text.number(summary.kills)),
		Difficulty = fact(
			4,
			"difficulty",
			Text.t(`difficulty.{summary.difficulty.id}.short`),
			summary.difficulty.color
		),
		Style = fact(5, "style", `{StyleRank.letter(summary.styleAverage)} · {StyleRank.letter(summary.styleBest)}`),
	}
	for index, credit in summary.credits do
		facts[`Credit{index}`] = create(Kit.Text, {
			name = `Credit_{index}`,
			role = "BODY",
			text = credit,
			color = Theme.GOLD_OLD,
			isTruncated = true,
			layoutOrder = 5 + index,
		})
	end
	return create(Kit.Stack, { name = "Summary", width = props.width, layoutOrder = props.layoutOrder }, {
		Head = if props.hasHead
			then create(Kit.Section, { title = Text.t("result.summary"), layoutOrder = 1 })
			else nil,
		Facts = create(Kit.Stack, { gap = Theme.SPACE.XS, layoutOrder = 2 }, facts),
	})
end

return RunSummary
