--!strict
--[[
	Pure, zero-per-frame-allocation circular buffer for 60 FPS combat & smoothness telemetry.
	Used by `client/features/debug/CombatRecorder` (180 frames = 3.0 s) and tested offline in
	`make test` without touching Roblox services or HttpService.
]]

local FrameRingBuffer = {}

export type SampleInput = {
	dt: number,
	phase: string,
	anim: string,
	layer15: string,
	walkSpeed: number,
	autoRotate: boolean,
	velMask: number,
	velCount: number,
	speedXZ: number,
	velY: number,
	buffered: string,
	hitstop: boolean,
	poseConflict: boolean,
}

export type Summary = {
	count: number,
	p50Ms: number,
	p95Ms: number,
	p99Ms: number,
	maxMs: number,
	velConflictFrames: number,
	poseConflictFrames: number,
	locomotionLeakFrames: number,
	reboundSpikeFrames: number,
}

export type RingBuffer = {
	capacity: number,
	head: number,
	count: number,
	seq: number,
	frozen: boolean,
	dtMs: { number },
	phase: { string },
	anim: { string },
	layer15: { string },
	walkSpeed: { number },
	autoRotate: { boolean },
	velMask: { number },
	velCount: { number },
	speedXZ: { number },
	velY: { number },
	buffered: { string },
	flags: { number },
	sortScratch: { number },
}

local FLAG_HITSTOP = 1
local FLAG_POSE_CONFLICT = 2
local FLAG_LOCO_LEAK = 4
local REBOUND_SPIKE_VEL_Y = 6.5

function FrameRingBuffer.new(capacity: number): RingBuffer
	local cap = math.max(1, math.floor(capacity))
	return {
		capacity = cap,
		head = 0,
		count = 0,
		seq = 0,
		frozen = false,
		dtMs = table.create(cap, 0),
		phase = table.create(cap, "locomotion"),
		anim = table.create(cap, "-"),
		layer15 = table.create(cap, "-"),
		walkSpeed = table.create(cap, 0),
		autoRotate = table.create(cap, true),
		velMask = table.create(cap, 0),
		velCount = table.create(cap, 0),
		speedXZ = table.create(cap, 0),
		velY = table.create(cap, 0),
		buffered = table.create(cap, "-"),
		flags = table.create(cap, 0),
		sortScratch = table.create(cap, 0),
	}
end

function FrameRingBuffer.reset(buf: RingBuffer)
	buf.head = 0
	buf.count = 0
	buf.seq = 0
	buf.frozen = false
end

-- O(1), zero heap allocations per frame.
function FrameRingBuffer.push(buf: RingBuffer, s: SampleInput)
	if buf.frozen then
		return
	end
	local idx = (buf.head % buf.capacity) + 1
	buf.head = idx
	if buf.count < buf.capacity then
		buf.count += 1
	end
	buf.seq += 1

	local lockedPhase = s.phase ~= "locomotion" and s.phase ~= "charge" and s.phase ~= "guard"
	local locoLeak = lockedPhase and (s.walkSpeed > 0.05 or s.autoRotate)
	local flagBits = (if s.hitstop then FLAG_HITSTOP else 0)
		+ (if s.poseConflict then FLAG_POSE_CONFLICT else 0)
		+ (if locoLeak then FLAG_LOCO_LEAK else 0)

	buf.dtMs[idx] = s.dt * 1000
	buf.phase[idx] = s.phase
	buf.anim[idx] = s.anim
	buf.layer15[idx] = s.layer15
	buf.walkSpeed[idx] = s.walkSpeed
	buf.autoRotate[idx] = s.autoRotate
	buf.velMask[idx] = s.velMask
	buf.velCount[idx] = s.velCount
	buf.speedXZ[idx] = s.speedXZ
	buf.velY[idx] = s.velY
	buf.buffered[idx] = s.buffered
	buf.flags[idx] = flagBits
end

-- Returns the ring slot index for chronological offset `order` (`1` = oldest, `buf.count` = newest).
function FrameRingBuffer.slotAt(buf: RingBuffer, order: number): number
	local oldest = ((buf.head - buf.count) % buf.capacity) + 1
	return ((oldest - 1 + (order - 1)) % buf.capacity) + 1
end

local function percentile(sorted: { number }, n: number, p: number): number
	if n == 0 then
		return 0
	end
	local rank = math.clamp(math.ceil(n * p), 1, n)
	return sorted[rank]
end

-- Summarizes frame-time percentiles and anomaly counts into `into` (reused by 10 Hz HUD bindings).
function FrameRingBuffer.summarize(buf: RingBuffer, into: Summary): Summary
	local n = buf.count
	local scratch = buf.sortScratch
	table.clear(scratch)
	local velConflicts = 0
	local poseConflicts = 0
	local locoLeaks = 0
	local reboundSpikes = 0

	for i = 1, n do
		scratch[i] = buf.dtMs[i]
		if buf.velCount[i] > 1 then
			velConflicts += 1
		end
		local fl = buf.flags[i]
		if bit32.band(fl, FLAG_POSE_CONFLICT) ~= 0 then
			poseConflicts += 1
		end
		if bit32.band(fl, FLAG_LOCO_LEAK) ~= 0 then
			locoLeaks += 1
		end
		if buf.velY[i] > REBOUND_SPIKE_VEL_Y and buf.phase[i] ~= "locomotion" then
			reboundSpikes += 1
		end
	end
	table.sort(scratch)

	into.count = n
	into.p50Ms = percentile(scratch, n, 0.50)
	into.p95Ms = percentile(scratch, n, 0.95)
	into.p99Ms = percentile(scratch, n, 0.99)
	into.maxMs = if n > 0 then scratch[n] else 0
	into.velConflictFrames = velConflicts
	into.poseConflictFrames = poseConflicts
	into.locomotionLeakFrames = locoLeaks
	into.reboundSpikeFrames = reboundSpikes
	return into
end

local function escJson(str: string): string
	return (string.gsub(str, '[\\"]', function(ch)
		return "\\" .. ch
	end))
end

-- Pure-Luau JSON serializer (runs identically in Lune tests and live Studio) for F8 / MCP dumps.
function FrameRingBuffer.encodeJson(buf: RingBuffer, maxFrames: number?): string
	local sum: Summary = {
		count = 0,
		p50Ms = 0,
		p95Ms = 0,
		p99Ms = 0,
		maxMs = 0,
		velConflictFrames = 0,
		poseConflictFrames = 0,
		locomotionLeakFrames = 0,
		reboundSpikeFrames = 0,
	}
	FrameRingBuffer.summarize(buf, sum)

	local parts: { string } = {
		string.format(
			'{"seq":%d,"summary":{"count":%d,"p50Ms":%.2f,"p95Ms":%.2f,"p99Ms":%.2f,"maxMs":%.2f,"velConflictFrames":%d,"poseConflictFrames":%d,"locomotionLeakFrames":%d,"reboundSpikeFrames":%d},"frames":[',
			buf.seq,
			sum.count,
			sum.p50Ms,
			sum.p95Ms,
			sum.p99Ms,
			sum.maxMs,
			sum.velConflictFrames,
			sum.poseConflictFrames,
			sum.locomotionLeakFrames,
			sum.reboundSpikeFrames
		),
	}

	local total = buf.count
	local startOrder = if maxFrames and total > maxFrames then (total - maxFrames + 1) else 1
	for order = startOrder, total do
		local idx = FrameRingBuffer.slotAt(buf, order)
		if order > startOrder then
			table.insert(parts, ",")
		end
		table.insert(
			parts,
			string.format(
				'{"dt":%.2f,"p":"%s","a":"%s","l15":"%s","ws":%.1f,"ar":%s,"vm":%d,"vc":%d,"xz":%.1f,"vy":%.1f,"b":"%s","f":%d}',
				buf.dtMs[idx],
				escJson(buf.phase[idx]),
				escJson(buf.anim[idx]),
				escJson(buf.layer15[idx]),
				buf.walkSpeed[idx],
				if buf.autoRotate[idx] then "true" else "false",
				buf.velMask[idx],
				buf.velCount[idx],
				buf.speedXZ[idx],
				buf.velY[idx],
				escJson(buf.buffered[idx]),
				buf.flags[idx]
			)
		)
	end
	table.insert(parts, "]}")
	return table.concat(parts)
end

--=============================================================================
-- Self test
--=============================================================================

function FrameRingBuffer.selfTest()
	local buf = FrameRingBuffer.new(4)
	local sample: SampleInput = {
		dt = 0.016,
		phase = "active",
		anim = "attack1",
		layer15 = "-",
		walkSpeed = 0,
		autoRotate = false,
		velMask = 2,
		velCount = 1,
		speedXZ = 26,
		velY = 0,
		buffered = "-",
		hitstop = false,
		poseConflict = false,
	}
	for i = 1, 6 do
		sample.dt = (10 + i * 2) / 1000 -- 12, 14, 16, 18, 20, 22 ms -> last 4 are 16, 18, 20, 22
		sample.velCount = if i == 5 then 2 else 1
		sample.poseConflict = i == 6
		sample.walkSpeed = if i == 4 then 28 else 0
		sample.velY = if i == 6 then 8.0 else 0
		FrameRingBuffer.push(buf, sample)
	end
	assert(buf.count == 4 and buf.seq == 6, "circular wrap preserves capacity and monotonic seq")

	local sum: Summary = {
		count = 0,
		p50Ms = 0,
		p95Ms = 0,
		p99Ms = 0,
		maxMs = 0,
		velConflictFrames = 0,
		poseConflictFrames = 0,
		locomotionLeakFrames = 0,
		reboundSpikeFrames = 0,
	}
	FrameRingBuffer.summarize(buf, sum)
	assert(sum.count == 4 and math.abs(sum.p50Ms - 18) < 1e-4 and math.abs(sum.maxMs - 22) < 1e-4, "percentiles exact")
	assert(sum.velConflictFrames == 1, "counts velCount > 1")
	assert(sum.poseConflictFrames == 1, "counts poseConflict")
	assert(sum.locomotionLeakFrames == 1, "counts locked-phase WalkSpeed > 0 leak")
	assert(sum.reboundSpikeFrames == 1, "counts non-locomotion velY spike")

	-- Frozen buffer ignores further pushes until unfrozen or reset.
	buf.frozen = true
	FrameRingBuffer.push(buf, sample)
	assert(buf.seq == 6, "frozen buffer drops incoming pushes")

	local json = FrameRingBuffer.encodeJson(buf)
	assert(string.find(json, '"p99Ms":22.00', 1, true) ~= nil, "JSON encodes summary percentiles")
	assert(string.find(json, '"velConflictFrames":1', 1, true) ~= nil, "JSON encodes anomaly counts")

	FrameRingBuffer.reset(buf)
	assert(buf.count == 0 and buf.seq == 0 and not buf.frozen, "reset clears buffer cleanly")
end

return FrameRingBuffer
