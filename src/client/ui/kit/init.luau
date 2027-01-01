--!strict
--[[
	The v2 components (docs/ui-design-system.md, "Components"). Each one is a class of
	`ui-mockups/shared/kit.css` with the same options, so a screen designed in HTML from those classes
	is built here from these. A screen takes its colours, sizes and layers from `Kit.Theme`, and draws
	nothing of its own that one of these already draws.

	What they all keep to: `name` names the instance; text is given in its natural case; a `zIndex` is
	an offset from the container's layer and is rarely needed; `onActivated` is called with `id`.
]]

local Actuator = require(script.Actuator)
local Button = require(script.Button)
local Card = require(script.Card)
local Dialog = require(script.Dialog)
local Emblem = require(script.Emblem)
local Hud = require(script.Hud)
local Interact = require(script.Interact)
local Layer = require(script.Layer)
local Marks = require(script.Marks)
local Motion = require(script.Motion)
local Pane = require(script.Pane)
local Row = require(script.Row)
local Stack = require(script.Stack)
local Station = require(script.Station)
local Tabs = require(script.Tabs)
local Toggles = require(script.Toggles)
local Type = require(script.Type)
local Window = require(script.Window)

local Kit = {}

Kit.Theme = require(script.Parent.theme.Palette)
Kit.Motion = Motion
Kit.memo = require(script.Memo)
Kit.Raise = Layer.Raise
Kit.useLayer = Layer.use

Kit.Text = Type.Label
Kit.textSize = Type.size
Kit.textLine = Type.line

-- Containers
Kit.Station = Station
Kit.Window = Window.Window
Kit.windowPlan = Window.plan
Kit.Modal = Dialog.Modal
Kit.Moment = Dialog.Moment
Kit.momentRoom = Dialog.momentRoom
Kit.useArmed = Dialog.useArmed
Kit.isDialogOpen = Dialog.isOpen
Kit.Pane = Pane.Pane
Kit.List = Pane.List
Kit.Stack = Stack.Stack
Kit.Grid = Stack.Grid

-- What is pressed
Kit.Button = Button.Button
Kit.IconButton = Button.Icon
Kit.buttonHeight = Button.height
Kit.Tabs = Tabs.Tabs
Kit.Choices = Tabs.Choices
Kit.Row = Row.Row
Kit.rowHeight = Row.height
Kit.ToggleRow = Toggles.ToggleRow
Kit.CheckRow = Toggles.CheckRow
Kit.Slider = Toggles.Slider
Kit.Card = Card.Card
Kit.cardHeight = Card.height
Kit.Node = Actuator.Node
Kit.Connector = Actuator.Connector

-- What is read
Kit.Switch = Toggles.Switch
Kit.Check = Toggles.Check
Kit.Tag = Marks.Tag
Kit.Badge = Marks.Badge
Kit.Pips = Marks.Pips
Kit.Currency = Marks.Currency
Kit.Stat = Marks.Stat
Kit.Fact = Stack.Fact
Kit.factHeight = Stack.factHeight
Kit.Section = Stack.Section
Kit.Steps = Stack.Steps
Kit.Divider = Stack.Divider
Kit.Empty = Stack.Empty
Kit.Bar = require(script.Bar)
Kit.Emblem = Emblem.Emblem
Kit.Medallion = Emblem.Medallion

-- Over the fight
Kit.Panel = Hud.Panel
Kit.Pill = Hud.Pill
Kit.Prompt = Hud.Prompt
Kit.Toast = Hud.Toast
Kit.Marker = Hud.Marker
Kit.Buff = Marks.Buff
Kit.Actuator = Actuator.Actuator
Kit.actuatorSize = Actuator.size
Kit.Glyph = Hud.Glyph
Kit.Hint = Hud.Hint

-- Whether a screen that covers Roblox's touch controls is open: an atom.
Kit.isTouchHidden = require(script.TouchControls).isHidden

Kit.FocusRing = Interact.FocusRing

export type Part = Emblem.Part
export type Footer = Window.Footer
export type ButtonProps = Button.Props
export type Around = Dialog.Around
export type Tab = Tabs.Tab
export type NodeState = Actuator.NodeState
export type ScreenProps = Station.ScreenProps

return Kit
