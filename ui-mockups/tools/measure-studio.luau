-- Paste into the Studio MCP's execute_luau (datamodel_type "Client") during a playtest, with the
-- screen in the state to compare. Prints `Name x y w h` in design units from the top-left of the
-- room for every named GuiObject under GUI, the same lines tools/measure.sh prints for the design.
-- Set GUI to the ScreenGui's name and NAMES to the data-m names of the page ({} for every instance).
-- A name that several visible instances have is an error that lists them: ask for the one by its path,
-- `Parent/Name`, and its line has the last name only, as the design's does.
local GUI = "HubShopUi"
local NAMES: { string } = {}

local gui = game:GetService("Players").LocalPlayer.PlayerGui:FindFirstChild(GUI)
assert(gui, GUI .. " is not mounted")
local scaleObject = gui:FindFirstChildWhichIsA("UIScale", true)
local scale = if scaleObject then scaleObject.Scale else 1
-- AbsolutePosition starts under Roblox's top bar even when the ScreenGui ignores the inset.
local inset = if gui.IgnoreGuiInset then game:GetService("GuiService"):GetGuiInset() else Vector2.zero
local function isVisible(item: Instance): boolean
	local at: Instance? = item
	while at and at ~= gui do
		if at:IsA("GuiObject") and not at.Visible then
			return false
		end
		at = at.Parent
	end
	return true
end
-- Whether an instance is at the end of `A/B/Name`. Each of A and B is an ancestor, in order, with any others between.
local function isAt(item: Instance, path: { string }): boolean
	if item.Name ~= path[#path] then
		return false
	end
	local left = #path - 1
	local at = item.Parent
	while left > 0 and at and at ~= gui do
		if at.Name == path[left] then
			left -= 1
		end
		at = at.Parent
	end
	return left == 0
end
local function line(item: GuiObject): string
	local at = (item.AbsolutePosition + inset) / scale
	local size = item.AbsoluteSize / scale
	return string.format("%s %.1f %.1f %.1f %.1f", item.Name, at.X, at.Y, size.X, size.Y)
end

local shown: { GuiObject } = {}
for _, item in gui:GetDescendants() do
	if item:IsA("GuiObject") and isVisible(item) then
		table.insert(shown, item)
	end
end
local lines: { string } = {}
local problems: { string } = {}
if #NAMES == 0 then
	for _, item in shown do
		table.insert(lines, line(item))
	end
end
for _, name in NAMES do
	local path = string.split(name, "/")
	local found: { GuiObject } = {}
	for _, item in shown do
		if isAt(item, path) then
			table.insert(found, item)
		end
	end
	if #found == 1 then
		table.insert(lines, line(found[1]))
	elseif #found > 1 then
		table.insert(problems, `{name} is {#found} instances:`)
		for _, item in found do
			table.insert(problems, `  {item:GetFullName()}`)
		end
	end
end
assert(#problems == 0, "\n" .. table.concat(problems, "\n"))
table.sort(lines)
return table.concat(lines, "\n")
