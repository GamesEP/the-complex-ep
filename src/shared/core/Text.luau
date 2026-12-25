--!strict
--[[
	Every sentence a player reads, looked up by a stable id. The tables are `Strings/es` (the source)
	and `Strings/en`. See docs/localization.md, which also says how to add a string.

	Only a client knows which language its player reads, so the server never calls `Text.t`: it sends
	a `Message` (an id and its arguments) and the client renders it.
]]

local en = require(script.Parent.Strings.en)
local es = require(script.Parent.Strings.es)

local Text = {}

export type Args = { [string]: any }
-- A sentence nobody has written yet. An argument may be another one.
export type Message = { key: string, args: Args? }

type Entry = string | { one: string, other: string }
type Language = "es" | "en"

local TABLES: { [Language]: { [string]: Entry } } = { es = es, en = en }
local MARKS: { [Language]: { thousands: string, decimal: string } } = {
	es = { thousands = ".", decimal = "," },
	en = { thousands = ",", decimal = "." },
}

-- Spanish until the client says otherwise: it is the source, so nothing can be missing from it.
local current: Language = "es"

-- Called with what could not be found. The client reports it and the offline runner raises it; a
-- player gets the Spanish, or the id, and never an error in the middle of a frame.
Text.onMissing = function(what: string)
	warn(`[Text] {what}`)
end

function Text.languageOf(localeId: string): Language
	return if string.sub(string.lower(localeId), 1, 2) == "es" then "es" else "en"
end

function Text.setLocale(localeId: string)
	current = Text.languageOf(localeId)
end

function Text.has(key: string): boolean
	return es[key] ~= nil
end

local function groupThousands(digits: string, separator: string): string
	local grouped = string.gsub(string.reverse(digits), "(%d%d%d)", `%1{separator}`)
	return (string.gsub(string.reverse(grouped), `^%{separator}`, ""))
end

-- With no `decimals`, as many as it needs and two at most: 25, 0,5 and 0,02.
local function writeNumber(value: number, decimals: number?, language: Language): string
	local marks = MARKS[language]
	local written = string.format(`%.{decimals or 2}f`, math.abs(value))
	local whole, fraction = string.match(written, "^(%d+)%.?(%d*)$")
	if not (whole and fraction) then
		return tostring(value)
	end
	if not decimals then
		fraction = string.gsub(fraction, "0+$", "")
	end
	local sign = if value < 0 and tonumber(written) ~= 0 then "-" else ""
	local tail = if fraction == "" then "" else marks.decimal .. fraction
	return sign .. groupThousands(whole, marks.thousands) .. tail
end

function Text.number(value: number, decimals: number?): string
	return writeNumber(value, decimals, current)
end

local lookUp: (key: string, args: Args?, language: Language) -> string

local function fill(entry: Entry, args: Args?, language: Language, key: string): string
	local template = if type(entry) == "string" then entry elseif args and args.n == 1 then entry.one else entry.other
	-- One pass, so a player whose name is "{reward}" is a name and not an argument.
	return (
		string.gsub(template, "{(%w+)}", function(name: string): string
			local value = args and args[name]
			if type(value) == "number" then
				return writeNumber(value, nil, language)
			elseif type(value) == "table" and type(value.key) == "string" then
				return lookUp(value.key, value.args, language)
			elseif value == nil then
				Text.onMissing(`'{key}' was given no \{{name}}`)
				return `\{{name}}`
			end
			return tostring(value)
		end)
	)
end

function lookUp(key: string, args: Args?, language: Language): string
	local entry = TABLES[language][key]
	if entry == nil then
		Text.onMissing(`'{key}' is not in {language}`)
		entry = es[key]
		if entry == nil then
			return key
		end
	end
	return fill(entry, args, language, key)
end

-- `args.n` is what picks between the two forms of a string that has a plural. A number is written
-- the way the language writes it; anything already written (a name, "1,6") goes in as it is.
function Text.t(key: string, args: Args?): string
	return lookUp(key, args, current)
end

function Text.msg(key: string, args: Args?): Message
	return { key = key, args = args }
end

-- For a title drawn in capitals. `string.upper` leaves every accented letter small.
function Text.upper(text: string): string
	return (
		string.gsub(string.upper(text), "\195[\160-\182\184-\190]", function(letter: string): string
			return "\195" .. string.char(string.byte(letter, 2) - 32)
		end)
	)
end

-- Takes anything because it takes what a remote or an attribute carried. "" for what is no message.
function Text.render(message: any): string
	if type(message) ~= "table" or type(message.key) ~= "string" then
		return ""
	end
	return Text.t(message.key, message.args)
end

local function testNumbers()
	assert(writeNumber(2000, nil, "es") == "2.000" and writeNumber(2000, nil, "en") == "2,000", "thousands")
	assert(writeNumber(1234567, nil, "en") == "1,234,567", "every group of three is separated")
	assert(writeNumber(999, nil, "es") == "999" and writeNumber(100000, nil, "es") == "100.000", "no stray separator")
	assert(writeNumber(0.02, nil, "es") == "0,02" and writeNumber(0.5, nil, "en") == "0.5", "decimals are trimmed")
	assert(writeNumber(3, 1, "es") == "3,0" and writeNumber(1.64, 1, "en") == "1.6", "a clock keeps its decimals")
	assert(writeNumber(-0.001, nil, "es") == "0" and writeNumber(-1500, nil, "es") == "-1.500", "negatives")
end

local function testFill()
	assert(fill("{a} y {b}", { a = "{b}", b = "Ana" }, "es", "test") == "{b} y Ana", "a name is never filled in")
	local plural: Entry = { one = "{n} run", other = "{n} runs" }
	assert(fill(plural, { n = 1 }, "en", "test") == "1 run", "one")
	assert(fill(plural, { n = 1200 }, "en", "test") == "1,200 runs", "other")
	local nested = fill("+{n} {what}", { n = 5, what = Text.msg("currency.name") }, "en", "test")
	assert(nested == "+5 Ashes", "an argument that is a message is looked up in the same language")
end

local function testMissing()
	local report = Text.onMissing
	local missing: { string } = {}
	Text.onMissing = function(what: string)
		table.insert(missing, what)
	end
	local unknown = lookUp("no.such.key", nil, "en")
	local unfilled = fill("Hola {name}", nil, "es", "test")
	Text.onMissing = report
	assert(unknown == "no.such.key" and unfilled == "Hola {name}", "what is missing still reads as something")
	assert(#missing == 2, "and is reported")
end

function Text.selfTest()
	assert(Text.languageOf("es-es") == "es" and Text.languageOf("es-mx") == "es", "every Spanish reads Spanish")
	assert(Text.languageOf("en-us") == "en" and Text.languageOf("pt-br") == "en", "every other reads English")
	assert(Text.render(nil) == "" and Text.render("texto") == "", "what is no message renders as nothing")
	assert(Text.upper("Vórtice ñ ÷") == "VÓRTICE Ñ ÷", "accents are raised too")
	testNumbers()
	testFill()
	testMissing()
end

return Text
