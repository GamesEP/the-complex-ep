--!strict
--[[
	News of the run that nothing else on screen says, each one read once: a revive that was only saved,
	protocols that are off, a Hazaña earned. `RunNotice` draws the first one and asks for the next when its time is over.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Charm = require(ReplicatedStorage:WaitForChild("Packages").charm)

local RunNews = {}

-- `id` is its own, so two in a row that read the same are still two.
export type News = { id: number, text: string, isWarning: boolean }

local lastId = 0

local none: { News } = {}
RunNews.waiting = Charm.atom(none)

function RunNews.add(text: string, isWarning: boolean)
	local after = table.clone(RunNews.waiting())
	lastId += 1
	table.insert(after, { id = lastId, text = text, isWarning = isWarning })
	RunNews.waiting(after)
end

-- `news` has been read. Does nothing if it is not the one on screen any more.
function RunNews.finish(news: News)
	local waiting = RunNews.waiting()
	if waiting[1] == news then
		local after = table.clone(waiting)
		table.remove(after, 1)
		RunNews.waiting(after)
	end
end

function RunNews.selfTest()
	RunNews.waiting({})
	RunNews.add("uno", false)
	RunNews.add("dos", true)
	local first = RunNews.waiting()[1]
	assert(first.text == "uno" and #RunNews.waiting() == 2, "in the order they came, one at a time")
	RunNews.finish(first)
	RunNews.finish(first)
	assert(RunNews.waiting()[1].text == "dos", "a timer that ends twice does not take the next one")
	RunNews.finish(RunNews.waiting()[1])
	assert(#RunNews.waiting() == 0, "each one is shown once")
end

return RunNews
