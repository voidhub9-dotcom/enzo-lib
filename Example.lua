-- Demo menu with placeholder options only: nothing here affects the game.
local Base = "https://raw.githubusercontent.com/voidhub9-dotcom/enzo-lib/main/"

local Library = loadstring(game:HttpGet(Base .. "LibraryV2.lua.txt"))()
local ThemeManager = loadstring(game:HttpGet(Base .. "addons/ThemeManager.lua"))()
local ConfigManager = loadstring(game:HttpGet(Base .. "addons/ConfigManager.lua"))()

local Window = Library:CreateWindow({
	Title = "VoidHub",
	Footer = "Menu demo",
	Size = UDim2.fromOffset(720, 560),
})

local Main = Window:AddTab({ Name = "Main", Icon = "house", Description = "Placeholder options" })

local General = Main:AddSubTab("General")
local Extra = Main:AddSubTab("Extra")

local Left = General:AddLeftGroupbox("Switches")
Left:AddToggle("DemoToggle", {
	Text = "Example toggle",
	Description = "The line under an option explains what it does.",
	Default = false,
	Callback = function(Value)
		print("DemoToggle", Value)
	end,
})
Left:AddSlider("DemoSlider", {
	Text = "Example slider",
	Description = "Any range and rounding.",
	Default = 50,
	Min = 0,
	Max = 100,
	Rounding = 0,
})
Left:AddLabel({ Text = "Example colour" }):AddColorPicker("DemoColor", { Default = Color3.fromRGB(255, 120, 40) })
Left:AddLabel({ Text = "Example key" }):AddKeyPicker("DemoKey", { Default = "E", Mode = "Toggle", Text = "Example key" })

local Right = General:AddRightGroupbox("Choices")
Right:AddDropdown("DemoMode", {
	Text = "Example dropdown",
	Description = "Pick one.",
	Values = { "First", "Second", "Third" },
	Default = "First",
})
Right:AddDropdown("DemoMulti", {
	Text = "Example multi-select",
	Description = "Pick any number.",
	Values = { "Red", "Green", "Blue" },
	Default = {},
	Multi = true,
})
Right:AddInput("DemoText", { Text = "Example text box", Default = "", Placeholder = "type here" })
Right:AddButton({
	Text = "Example button",
	Description = "Shows a notification.",
	Func = function()
		Library:Notify("Button pressed")
	end,
})

Extra:AddLeftGroupbox("Second page"):AddCheckbox("DemoCheckbox", {
	Text = "Example checkbox",
	Description = "Lives on the second sub-tab.",
})

local Settings = Window:AddTab({ Name = "Settings", Icon = "settings", Description = "Theme, interface and configs" })

ThemeManager:SetLibrary(Library)
ConfigManager:SetLibrary(Library)

local Look = Settings:AddSubTab("Look")
local Motion = Settings:AddSubTab("Animations")
local Configs = Settings:AddSubTab("Configs")

ThemeManager:BuildThemeSection(Look:AddLeftGroupbox("Theme"))
ThemeManager:BuildInterfaceSection(Look:AddRightGroupbox("Interface"), Window)
ThemeManager:BuildAnimationSection(Motion:AddLeftGroupbox("Animations"))
ConfigManager:BuildSection(Configs:AddLeftGroupbox("Configs"))

-- Last, so Reset knows the starting value of every control above.
ConfigManager:SnapshotDefaults()

Configs:AddRightGroupbox("Menu"):AddButton({
	Text = "Unload menu",
	Description = "Removes the interface completely. Press twice.",
	DoubleClick = true,
	Func = function()
		Library:Unload()
	end,
})
