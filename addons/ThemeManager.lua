-- Theme chooser, interface customization, animation settings and menu keybind
-- for Enzo Lib. Every control it creates is an ordinary library option, so
-- ConfigManager saves and loads them like any other.

local ThemeManager = {}

local ColorKeys = {
	{ Key = "BackgroundColor", Idx = "VH_Background", Text = "Background" },
	{ Key = "MainColor", Idx = "VH_Surface", Text = "Surface" },
	{ Key = "AccentColor", Idx = "VH_Accent", Text = "Accent" },
	{ Key = "OutlineColor", Idx = "VH_Outline", Text = "Outline" },
	{ Key = "FontColor", Idx = "VH_FontColor", Text = "Text" },
}

local function Theme(Name, Background, Main, Accent, Outline, Text, IsLight)
	return {
		Name = Name,
		IsLight = IsLight == true,
		BackgroundColor = Color3.fromHex(Background),
		MainColor = Color3.fromHex(Main),
		AccentColor = Color3.fromHex(Accent),
		OutlineColor = Color3.fromHex(Outline),
		FontColor = Color3.fromHex(Text),
	}
end

ThemeManager.Themes = {
	Theme("Crimson", "0f0c0e", "191518", "f43434", "30292d", "f0ecee"),
	Theme("Midnight", "0c0f17", "141a27", "4c8dff", "283248", "e8eefc"),
	Theme("Void", "0d0a14", "171224", "9b5cff", "2e2644", "eee8fb"),
	Theme("Emerald", "0a100d", "121c17", "2fd07f", "233429", "e6f5ec"),
	Theme("Amber", "110e09", "1c1710", "ffad33", "362d20", "f7f0e4"),
	Theme("Rose", "130b10", "1f1219", "ff5fa2", "3a2430", "fbeaf2"),
	Theme("Mono", "101010", "1a1a1a", "d8d8d8", "2e2e2e", "f2f2f2"),
	Theme("Light", "f4f4f6", "ffffff", "3b6fe0", "d3d5dd", "1b1d23", true),
}

local Fonts = { "Code", "Gotham", "GothamMedium", "SourceSans", "Ubuntu", "RobotoMono", "Arcade" }
local DpiScales = { "75%", "85%", "100%", "115%", "130%", "150%" }

function ThemeManager:SetLibrary(Library)
	self.Library = Library
end

function ThemeManager:GetTheme(Name)
	for _, Entry in self.Themes do
		if Entry.Name == Name then
			return Entry
		end
	end
	return nil
end

function ThemeManager:ApplyTheme(Name)
	local Library = self.Library
	local Entry = self:GetTheme(Name)
	if not Entry then
		return false
	end

	Library.IsLightTheme = Entry.IsLight
	for _, Color in ColorKeys do
		Library.Scheme[Color.Key] = Entry[Color.Key]
		local Picker = Library.Options[Color.Idx]
		if Picker then
			Picker:SetValueRGB(Entry[Color.Key])
		end
	end
	Library:UpdateColorsUsingRegistry()
	return true
end

function ThemeManager:BuildThemeSection(Box)
	local Library = self.Library
	local Names = {}
	for _, Entry in self.Themes do
		table.insert(Names, Entry.Name)
	end

	Box:AddDropdown("VH_Theme", {
		Text = "Theme",
		Description = "Preset colour set. The pickers below adjust it afterwards.",
		Values = Names,
		Default = Names[1],
		Callback = function(Name)
			self:ApplyTheme(Name)
		end,
	})

	for _, Color in ColorKeys do
		Box:AddLabel({ Text = Color.Text .. " colour" }):AddColorPicker(Color.Idx, {
			Title = Color.Text,
			Default = Library.Scheme[Color.Key],
			Callback = function(Value)
				Library.Scheme[Color.Key] = Value
				Library:UpdateColorsUsingRegistry()
			end,
		})
	end

	Box:AddDropdown("VH_Font", {
		Text = "Font",
		Description = "Typeface used across the whole menu.",
		Values = Fonts,
		Default = "Code",
		Callback = function(Name)
			Library:SetFont(Enum.Font[Name])
		end,
	})
end

function ThemeManager:BuildInterfaceSection(Box, Window)
	local Library = self.Library

	Box:AddLabel({
		Text = "Menu keybind",
		Description = "Press the box, then the key that opens and closes the menu.",
	}):AddKeyPicker("VH_MenuKey", {
		Text = "Menu keybind",
		Default = "RightControl",
		Mode = "Press",
		NoUI = true,
	})
	Library.ToggleKeybind = Library.Options.VH_MenuKey

	Box:AddDropdown("VH_Scale", {
		Text = "Menu size",
		Description = "Scales the whole interface. Smaller values suit phones.",
		Values = DpiScales,
		Default = "100%",
		Callback = function(Value)
			local Percent = tonumber((string.gsub(Value, "%%", "")))
			if Percent then
				Library:SetDPIScale(Percent)
			end
		end,
	})

	Box:AddSlider("VH_Corner", {
		Text = "Corner radius",
		Description = "0 is square.",
		Default = Library.CornerRadius,
		Min = 0,
		Max = 16,
		Rounding = 0,
		Callback = function(Value)
			Window:SetCornerRadius(Value)
		end,
	})

	Box:AddToggle("VH_Compact", {
		Text = "Compact sidebar",
		Description = "Shows tab icons only. Tabs need an icon to stay recognisable.",
		Default = false,
		Callback = function(Value)
			Window:SetCompact(Value)
		end,
	})

	Box:AddDropdown("VH_NotifySide", {
		Text = "Notification side",
		Values = { "Left", "Right" },
		Default = Library.NotifySide,
		Callback = function(Value)
			Library:SetNotifySide(Value)
		end,
	})

	Box:AddToggle("VH_Cursor", {
		Text = "Custom cursor",
		Description = "Draws the menu's own cursor while it is open (mouse only).",
		Default = Library.ShowCustomCursor,
		Callback = function(Value)
			Library.ShowCustomCursor = Value
		end,
	})

	if Window.FloatingBar then
		Box:AddToggle("VH_FloatingBar", {
			Text = "Floating bar",
			Description = "The pill with the open button. Phones need it to reopen the menu.",
			Default = true,
			Callback = function(Value)
				Window:SetFloatingBarVisible(Value or Library.IsMobile)
			end,
		})
	end
end

function ThemeManager:BuildAnimationSection(Box)
	local Library = self.Library
	local Animations = {
		{ Key = "ToggleWindow", Text = "Fade menu", Description = "Fade when the menu opens and closes." },
		{ Key = "TabSwitch", Text = "Slide tabs", Description = "Slide the page in when you change tab." },
		{ Key = "Groupbox", Text = "Smooth collapse", Description = "Animate boxes folding and unfolding." },
		{ Key = "Dropdown", Text = "Animate dropdowns", Description = "Ease dropdown lists open." },
		{ Key = "KeyPicker", Text = "Animate key pickers", Description = "Ease the key mode menu open." },
	}

	for _, Entry in Animations do
		Box:AddToggle("VH_Anim" .. Entry.Key, {
			Text = Entry.Text,
			Description = Entry.Description,
			Default = Library.Animations[Entry.Key] == true,
			Callback = function(Value)
				Library.Animations[Entry.Key] = Value
			end,
		})
	end

	Box:AddSlider("VH_AnimTime", {
		Text = "Animation length",
		Default = 0.2,
		Min = 0.05,
		Max = 0.6,
		Rounding = 2,
		Suffix = " s",
		Callback = function(Value)
			local Info = TweenInfo.new(Value, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
			Library.TabTransitionInfo = Info
			Library.WindowAnimationInfo = Info
			Library.DropdownTransitionInfo = Info
			Library.KeyPickerTransitionInfo = Info
			Library.GroupboxTweenInfo = Info
		end,
	})

	Box:AddDropdown("VH_SlideFrom", {
		Text = "Tabs slide in from",
		Values = { "bottom", "top", "left", "right" },
		Default = "bottom",
		Callback = function(Value)
			Library.TabSwipeFrom = Value
		end,
	})
end

return ThemeManager
