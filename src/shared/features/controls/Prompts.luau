--!strict
--[[
	Which key or button to show for an action on the device in hand (docs/controls.md, "Prompts").
	Names only: drawing them is `InputGlyph`'s. The first input of each list is the one a prompt shows,
	and the rest only appear in the list of the settings window.

	**It follows the bindings and never decides them**: `InputBindings` for the fight, `UpgradeChoice`
	for the cards, and each menu for its own. A key that moves there has to move here.
]]

local Text = require(script.Parent.Parent.Parent.core.Text)
local ControlSchemes = require(script.Parent.ControlSchemes)

local Prompts = {}

export type Mode = "keyboard" | "gamepad" | "touch"

export type Action =
	"attack"
	| "block"
	| "dash"
	| "ability"
	| "card1"
	| "card2"
	| "card3"
	| "card4"
	| "reroll"
	| "revive"
	| "confirm"
	| "back"
	| "tabPrevious"
	| "tabNext"
	| "settings"
	| "slot1"
	| "slot2"
	| "slot3"

-- `text` is a key, or one of the two mouse buttons below; `button` is the name of a gamepad `KeyCode`.
-- Both nil: there is nothing to show.
export type Prompt = { text: string?, button: string? }

-- One line of the list of controls: ways to do it, each one or more inputs, or a sentence instead.
export type Row = { label: string, ways: { { Prompt } }, note: string? }

type Inputs = { [Action]: { string } }

Prompts.LEFT_MOUSE = "MouseButton1"
Prompts.RIGHT_MOUSE = "MouseButton2"

-- With the mouse, in both schemes that use it. "SH" and not the whole name: a prompt fits on the corner of
-- an actuator.
local MOUSE_KEYS: Inputs = {
	attack = { Prompts.LEFT_MOUSE },
	block = { Prompts.RIGHT_MOUSE, "F" },
	dash = { "SH" },
	-- No key casts "the selected one": each slot has its own, and this is the first.
	ability = { "Q" },
	slot1 = { "Q" },
	slot2 = { "E" },
	slot3 = { "R" },
}

local KEYBOARD_ONLY_KEYS: Inputs = {
	attack = { "J" },
	block = { "K" },
	dash = { "L", "SH" },
	ability = { "U" },
	slot1 = { "U" },
	slot2 = { "I" },
	slot3 = { "O" },
}

local MENU_KEYS: Inputs = {
	card1 = { "1" },
	card2 = { "2" },
	card3 = { "3" },
	card4 = { "4" },
	reroll = { "C" },
	-- The wipe offer's, in every scheme. Not Enter, which may not pay.
	revive = { "V" },
	confirm = { "ENTER" },
	-- Only leaves the view that replaces an ability; no window has a key for going back. Backspace, and not
	-- Esc, which is Roblox's.
	back = { "BKSP" },
	-- No key changes tab: they are clicked.
	tabPrevious = { Prompts.LEFT_MOUSE },
	tabNext = { Prompts.LEFT_MOUSE },
	settings = { "T" },
}

local BUTTONS: Inputs = {
	attack = { "ButtonX", "ButtonR2" },
	block = { "ButtonL1" },
	dash = { "ButtonB", "ButtonL2" },
	ability = { "ButtonY", "ButtonR1" },
	card1 = { "DPadLeft" },
	card2 = { "DPadUp" },
	card3 = { "DPadRight" },
	card4 = { "DPadDown" },
	reroll = { "ButtonR3" },
	-- No button of its own: it is pressed like any other that has the focus.
	revive = { "ButtonA" },
	confirm = { "ButtonA" },
	back = { "ButtonB" },
	tabPrevious = { "ButtonL1" },
	tabNext = { "ButtonR1" },
	settings = { "ButtonSelect" },
	-- No slot has a button of its own: the D-pad steps between them. `Prompts.slot` knows which way.
	slot1 = { "DPadLeft" },
	slot2 = { "DPadRight" },
	slot3 = { "DPadRight" },
}

-- Where there is room for it.
local FULL_NAMES: { [string]: string } = { SH = "SHIFT", BKSP = "BACKSPACE" }

-- What a button is called when the platform has no image for it, by the names of
-- `GetStringForKeyCode`; the rest lose their "Button".
local BUTTON_LABELS: { [string]: string } = {
	ButtonCross = "✕",
	ButtonCircle = "○",
	ButtonSquare = "□",
	ButtonTriangle = "△",
	ButtonSelect = "SELECT",
	ButtonShare = "SHARE",
	ButtonTouchpad = "TOUCHPAD",
	DPadLeft = "←",
	DPadUp = "↑",
	DPadRight = "→",
	DPadDown = "↓",
	Thumbstick1 = "L",
}

-- `preferredInput` is the name of the `Enum.PreferredInput`. `forcedTouch` is the layout's test override.
function Prompts.modeOf(preferredInput: string, forcedTouch: boolean?): Mode
	if forcedTouch or (preferredInput == "Touch" and forcedTouch == nil) then
		return "touch"
	end
	return if preferredInput == "Gamepad" then "gamepad" else "keyboard"
end

local function inputsOf(action: Action, mode: Mode, scheme: ControlSchemes.SchemeId): { string }
	if mode == "touch" then
		return {}
	elseif mode == "gamepad" then
		return BUTTONS[action]
	end
	local keys = if scheme == "keyboardOnly" then KEYBOARD_ONLY_KEYS else MOUSE_KEYS
	return keys[action] or MENU_KEYS[action]
end

local function promptOf(input: string?, mode: Mode): Prompt
	return if mode == "gamepad" then { button = input } else { text = input }
end

function Prompts.prompt(action: Action, mode: Mode, scheme: ControlSchemes.SchemeId): Prompt
	return promptOf(inputsOf(action, mode, scheme)[1], mode)
end

-- `prompt`, or nothing to show while one of `taken` answers to the same input first.
function Prompts.unless(prompt: Prompt, taken: { Action }, mode: Mode, scheme: ControlSchemes.SchemeId): Prompt
	local input = prompt.text or prompt.button
	for _, action: Action in taken do
		if input and table.find(inputsOf(action, mode, scheme), input) then
			return {}
		end
	end
	return prompt
end

local SLOT_ACTIONS: { Action } = { "slot1", "slot2", "slot3" }

-- What to press for an ability slot now. A keyboard has a key for each slot, which casts it. A
-- gamepad casts the selected one, and steps to the others.
function Prompts.slot(slot: number, activeSlot: number, mode: Mode, scheme: ControlSchemes.SchemeId): Prompt
	local hasOwnKey = mode == "keyboard"
	if slot == activeSlot and not hasOwnKey then
		return Prompts.prompt("ability", mode, scheme)
	elseif mode == "gamepad" then
		local isNext = (slot - activeSlot) % #SLOT_ACTIONS == 1
		return { button = if isNext then "DPadRight" else "DPadLeft" }
	end
	return Prompts.prompt(SLOT_ACTIONS[slot], mode, scheme)
end

-- The list of controls of the settings window.
function Prompts.rows(mode: Mode, scheme: ControlSchemes.SchemeId): { Row }
	if mode == "touch" then
		return {}
	end
	-- Every input of one action: any of them does it.
	local function either(action: Action): { { Prompt } }
		local ways: { { Prompt } } = {}
		for _, input in inputsOf(action, mode, scheme) do
			table.insert(ways, { promptOf(FULL_NAMES[input] or input, mode) })
		end
		return ways
	end
	-- One input for each of these.
	local function each(inputs: { string }): { Prompt }
		local way: { Prompt } = {}
		for _, input in inputs do
			table.insert(way, promptOf(input, mode))
		end
		return way
	end
	local function first(actions: { Action }): { Prompt }
		local way: { Prompt } = {}
		for _, action: Action in actions do
			table.insert(way, Prompts.prompt(action, mode, scheme))
		end
		return way
	end

	local isGamepad = mode == "gamepad"
	local move = if isGamepad then { "Thumbstick1" } else { "W", "A", "S", "D" }
	local jump = if isGamepad then { "ButtonA" } else { Text.t("settings.key.space") }
	local rows: { Row } = { { label = Text.t("settings.keys.move"), ways = { each(move), each(jump) } } }
	if isGamepad or scheme ~= "keyboardOnly" then
		local aimsWithCursor = not isGamepad and scheme == "mouseAim"
		table.insert(rows, {
			label = Text.t("settings.keys.aim"),
			ways = {},
			note = if aimsWithCursor then Text.t("settings.keys.aim.cursor") else Text.t("settings.keys.aim.movement"),
		})
	end
	table.insert(rows, { label = Text.t("settings.keys.attack"), ways = either("attack") })
	table.insert(rows, { label = Text.t("settings.keys.block"), ways = either("block") })
	table.insert(rows, { label = Text.t("settings.keys.dash"), ways = either("dash") })
	if isGamepad then
		table.insert(
			rows,
			{ label = Text.t("settings.keys.switchAbility"), ways = { each({ "DPadLeft", "DPadRight" }) } }
		)
		table.insert(rows, { label = Text.t("settings.keys.castAbility"), ways = either("ability") })
	else
		table.insert(rows, { label = Text.t("settings.keys.castSlots"), ways = { first(SLOT_ACTIONS) } })
	end
	table.insert(rows, { label = Text.t("settings.keys.cards"), ways = { first({ "card1", "card2", "card3" }) } })
	table.insert(rows, { label = Text.t("settings.keys.settings"), ways = either("settings") })
	return rows
end

function Prompts.buttonLabel(name: string): string
	return BUTTON_LABELS[name] or (string.gsub(name, "^Button", ""))
end

--=============================================================================
-- Self test
--=============================================================================

local ACTIONS: { Action } = {
	"attack",
	"block",
	"dash",
	"ability",
	"card1",
	"card2",
	"card3",
	"card4",
	"reroll",
	"revive",
	"confirm",
	"back",
	"tabPrevious",
	"tabNext",
	"settings",
	"slot1",
	"slot2",
	"slot3",
}

local function testActions()
	local prompt = Prompts.prompt
	assert(prompt("attack", "keyboard", "movement").text == Prompts.LEFT_MOUSE, "attack is the left mouse button")
	assert(prompt("attack", "keyboard", "keyboardOnly").text == "J", "and J without a mouse")
	assert(prompt("attack", "gamepad", "movement").button == "ButtonX", "and X on a gamepad")
	assert(prompt("card1", "keyboard", "movement").text == "1", "the first card is 1")
	assert(prompt("card4", "keyboard", "keyboardOnly").text == "4", "and the fourth is 4, in every scheme")
	assert(prompt("dash", "keyboard", "mouseAim").text == "SH", "Shift dashes")
	assert(prompt("card1", "gamepad", "movement").button == "DPadLeft", "and D-pad left")
	assert(prompt("reroll", "keyboard", "movement").text == "C", "a reroll is C")
	assert(prompt("reroll", "gamepad", "movement").button == "ButtonR3", "and the right stick")
	assert(prompt("back", "keyboard", "movement").text == "BKSP", "the way back is Backspace: Esc is Roblox's")

	for _, scheme: ControlSchemes.SchemeId in ControlSchemes.ORDER do
		for _, action: Action in ACTIONS do
			local key, button = prompt(action, "keyboard", scheme), prompt(action, "gamepad", scheme)
			local touch = prompt(action, "touch", scheme)
			assert(key.text and not key.button, `{action} has a key in {scheme}`)
			assert(button.button and not button.text, `{action} has a button in {scheme}`)
			assert(not touch.text and not touch.button, `{action} shows nothing on touch`)
		end
	end
end

local function testModes()
	local modeOf = Prompts.modeOf
	assert(modeOf("Touch") == "touch" and modeOf("Gamepad") == "gamepad", "the engine's answer")
	assert(modeOf("KeyboardAndMouse") == "keyboard", "for each device")
	assert(modeOf("MicroGamepad") == "keyboard", "a remote has no buttons to fight with, and no menu focuses for it")
	assert(modeOf("KeyboardAndMouse", true) == "touch", "a layout forced to touch shows no keys")
	assert(modeOf("Touch", false) == "keyboard", "and one forced off touch shows them")
	assert(modeOf("Gamepad", false) == "gamepad", "unless it was not touch to begin with")
end

-- The upgrade cards take their inputs from the fight while they are up.
local function testTaken()
	local cards: { Action } = { "card1", "card2", "card3" }
	local function selected(mode: Mode, scheme: ControlSchemes.SchemeId, taken: { Action }): Prompt
		return Prompts.unless(Prompts.slot(1, 1, mode, scheme), taken, mode, scheme)
	end
	assert(selected("keyboard", "movement", cards).text == "Q", "a slot's own key is never a card's")
	assert(selected("keyboard", "keyboardOnly", cards).text == "U", "in any scheme")
	assert(selected("gamepad", "movement", cards).button == "ButtonY", "nor is the button that casts")
	local other = Prompts.unless(Prompts.slot(2, 1, "gamepad", "movement"), cards, "gamepad", "movement")
	assert(next(other) == nil, "but the D-pad is")
	local dash = Prompts.unless(Prompts.prompt("dash", "gamepad", "movement"), { "back" }, "gamepad", "movement")
	assert(next(dash) == nil, "and B leaves the view that replaces an ability")
end

-- The D-pad steps from the selected slot and wraps, as `AbilityStore.cycle` does.
local function testSlots()
	local slot = Prompts.slot
	for _, scheme: ControlSchemes.SchemeId in { "movement", "mouseAim" } :: { ControlSchemes.SchemeId } do
		assert(slot(1, 2, "keyboard", scheme).text == "Q", "with a mouse the slots are cast with Q,")
		assert(slot(2, 2, "keyboard", scheme).text == "E", "E, selected or not,")
		assert(slot(3, 2, "keyboard", scheme).text == "R", "and R")
	end
	assert(slot(2, 2, "keyboard", "keyboardOnly").text == "I", "and without one with I")
	assert(slot(3, 2, "keyboard", "keyboardOnly").text == "O", "and O")
	assert(slot(1, 1, "gamepad", "movement").button == "ButtonY", "a gamepad casts the selected one")
	assert(slot(2, 1, "gamepad", "movement").button == "DPadRight", "steps forward to the next")
	assert(slot(3, 1, "gamepad", "movement").button == "DPadLeft", "and back to the last")
	assert(slot(1, 3, "gamepad", "movement").button == "DPadRight", "which wraps the other way too")
	assert(slot(1, 2, "touch", "movement").button == nil, "touch shows nothing")
end

local function testRows()
	for _, scheme: ControlSchemes.SchemeId in ControlSchemes.ORDER do
		for _, mode: Mode in { "keyboard", "gamepad" } :: { Mode } do
			local rows = Prompts.rows(mode, scheme)
			assert(#rows >= 6, `the list for {mode} in {scheme}`)
			for _, row in rows do
				assert(row.note or #row.ways > 0, `{row.label} says how`)
				for _, way in row.ways do
					for _, prompt in way do
						local shown = if mode == "gamepad" then prompt.button else prompt.text
						assert(shown, `{row.label} is for the {mode}`)
					end
				end
			end
		end
	end
	assert(#Prompts.rows("touch", "movement") == 0, "touch has no list")
end

local function testLabels()
	assert(Prompts.buttonLabel("ButtonX") == "X" and Prompts.buttonLabel("ButtonL3") == "L3", "without the prefix")
	assert(Prompts.buttonLabel("ButtonCross") == "✕", "a PlayStation's by its shape")
	assert(Prompts.buttonLabel("DPadLeft") == "←", "the D-pad by its direction")
end

function Prompts.selfTest()
	testActions()
	testModes()
	testSlots()
	testTaken()
	testRows()
	testLabels()
end

return Prompts
