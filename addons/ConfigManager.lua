-- Save, load, delete and reset configs for Enzo Lib.
-- A config is JSON holding every Toggle and Option value by its id.

local HttpService = game:GetService("HttpService")

local ConfigManager = {
	Folder = "VoidHubMenu",
	Defaults = nil,
	Memory = {},
	Ignore = { VH_ConfigName = true, VH_ConfigList = true },
}

local FormatVersion = 1
-- Applied before everything else: choosing a theme overwrites the colour pickers.
local ApplyFirst = "VH_Theme"

local function HasFileSystem()
	return writefile ~= nil
		and readfile ~= nil
		and isfile ~= nil
		and isfolder ~= nil
		and makefolder ~= nil
		and listfiles ~= nil
		and delfile ~= nil
end

function ConfigManager:SetLibrary(Library)
	self.Library = Library
end

function ConfigManager:SetFolder(Folder)
	self.Folder = Folder
end

function ConfigManager:IsPersistent()
	return HasFileSystem()
end

function ConfigManager:CleanName(Name)
	if type(Name) ~= "string" then
		return nil
	end
	Name = string.match(Name, "^%s*(.-)%s*$")
	if #Name == 0 or #Name > 40 or not string.match(Name, "^[%w _%-]+$") then
		return nil
	end
	return Name
end

function ConfigManager:Capture()
	local Library = self.Library
	local Data = { version = FormatVersion, toggles = {}, options = {} }

	for Id, Toggle in Library.Toggles do
		if not self.Ignore[Id] then
			Data.toggles[Id] = Toggle.Value == true
		end
	end

	for Id, Option in Library.Options do
		if self.Ignore[Id] then
			continue
		end

		local Kind = Option.Type
		if Kind == "Slider" then
			Data.options[Id] = { type = Kind, value = Option.Value }
		elseif Kind == "Input" then
			Data.options[Id] = { type = Kind, value = Option.Value }
		elseif Kind == "Dropdown" then
			if Option.Multi then
				local Chosen = {}
				for Value, Active in Option.Value do
					if Active then
						table.insert(Chosen, Value)
					end
				end
				Data.options[Id] = { type = Kind, multi = true, value = Chosen }
			else
				Data.options[Id] = { type = Kind, value = Option.Value }
			end
		elseif Kind == "ColorPicker" then
			Data.options[Id] = { type = Kind, value = Option.Value:ToHex(), transparency = Option.Transparency }
		elseif Kind == "KeyPicker" then
			Data.options[Id] = {
				type = Kind,
				value = Option.Value,
				mode = Option.Mode,
				modifiers = table.clone(Option.Modifiers or {}),
			}
		end
	end

	return Data
end

local function IsFiniteNumber(Value)
	return type(Value) == "number" and Value == Value and math.abs(Value) ~= math.huge
end

local function ApplyOption(Option, Entry)
	if type(Entry) ~= "table" or Entry.type ~= Option.Type then
		return false
	end

	local Kind, Value = Option.Type, Entry.value
	if Kind == "Slider" then
		if not IsFiniteNumber(Value) then
			return false
		end
		Option:SetValue(Value)
	elseif Kind == "Input" then
		if type(Value) ~= "string" then
			return false
		end
		Option:SetValue(Value)
	elseif Kind == "Dropdown" then
		if Option.Multi then
			if type(Value) ~= "table" then
				return false
			end
			local Chosen = {}
			for _, Item in Value do
				if table.find(Option.Values, Item) then
					Chosen[Item] = true
				end
			end
			Option:SetValue(Chosen)
		else
			if Value ~= nil and not table.find(Option.Values, Value) then
				return false
			end
			Option:SetValue(Value)
		end
	elseif Kind == "ColorPicker" then
		if type(Value) ~= "string" or not string.match(Value, "^%x%x%x%x%x%x$") then
			return false
		end
		local Transparency = Entry.transparency
		if not IsFiniteNumber(Transparency) then
			Transparency = 0
		end
		Option:SetValueRGB(Color3.fromHex(Value), math.clamp(Transparency, 0, 1))
	elseif Kind == "KeyPicker" then
		if type(Value) ~= "string" or type(Entry.mode) ~= "string" then
			return false
		end
		local Modifiers = type(Entry.modifiers) == "table" and Entry.modifiers or {}
		Option:SetValue({ Value, Entry.mode, Modifiers })
	else
		return false
	end

	return true
end

-- Returns how many values were applied and how many were skipped because the
-- control no longer exists or the stored value does not fit it.
function ConfigManager:Apply(Data)
	local Library = self.Library
	local Applied, Skipped = 0, 0

	local function Count(Success)
		if Success then
			Applied += 1
		else
			Skipped += 1
		end
	end

	local function ApplyOne(Id)
		local Option = Library.Options[Id]
		if not Option or self.Ignore[Id] then
			return false
		end
		local Success, Result = pcall(ApplyOption, Option, Data.options[Id])
		return Success and Result
	end

	if Data.options[ApplyFirst] ~= nil then
		Count(ApplyOne(ApplyFirst))
	end
	for Id in Data.options do
		if Id ~= ApplyFirst then
			Count(ApplyOne(Id))
		end
	end

	for Id, Value in Data.toggles do
		local Toggle = Library.Toggles[Id]
		if Toggle and not self.Ignore[Id] and type(Value) == "boolean" then
			Toggle:SetValue(Value)
			Count(true)
		else
			Count(false)
		end
	end

	return Applied, Skipped
end

function ConfigManager:Path(Name)
	return self.Folder .. "/" .. Name .. ".json"
end

function ConfigManager:EnsureFolder()
	if not isfolder(self.Folder) then
		makefolder(self.Folder)
	end
end

function ConfigManager:Save(Name)
	Name = self:CleanName(Name)
	if not Name then
		return false, "Use 1-40 letters, numbers, spaces, - or _"
	end

	local Success, Error = pcall(function()
		local Text = HttpService:JSONEncode(self:Capture())
		if HasFileSystem() then
			self:EnsureFolder()
			writefile(self:Path(Name), Text)
		else
			self.Memory[Name] = Text
		end
	end)

	if not Success then
		return false, "Save failed: " .. tostring(Error)
	end
	return true, Name
end

function ConfigManager:Load(Name)
	Name = self:CleanName(Name)
	if not Name then
		return false, "Pick a config first"
	end

	local Success, Data = pcall(function()
		local Text
		if HasFileSystem() then
			if isfile(self:Path(Name)) then
				Text = readfile(self:Path(Name))
			end
		else
			Text = self.Memory[Name]
		end
		return Text and HttpService:JSONDecode(Text)
	end)

	if not Success then
		return false, "Config is damaged: " .. tostring(Data)
	end
	if Data == nil then
		return false, "Config not found"
	end
	if type(Data) ~= "table" or Data.version ~= FormatVersion
		or type(Data.toggles) ~= "table" or type(Data.options) ~= "table" then
		return false, "Not a config from this menu version"
	end

	return true, self:Apply(Data)
end

function ConfigManager:Delete(Name)
	Name = self:CleanName(Name)
	if not Name then
		return false, "Pick a config first"
	end

	if HasFileSystem() then
		if not isfile(self:Path(Name)) then
			return false, "Config not found"
		end
		local Success, Error = pcall(delfile, self:Path(Name))
		if not Success then
			return false, "Delete failed: " .. tostring(Error)
		end
	else
		if not self.Memory[Name] then
			return false, "Config not found"
		end
		self.Memory[Name] = nil
	end

	return true, Name
end

function ConfigManager:List()
	local Names = {}

	if HasFileSystem() then
		pcall(function()
			self:EnsureFolder()
			for _, Path in listfiles(self.Folder) do
				local Name = self:CleanName(string.match(Path, "([^/\\]+)%.json$"))
				if Name then
					table.insert(Names, Name)
				end
			end
		end)
	else
		for Name in self.Memory do
			table.insert(Names, Name)
		end
	end

	table.sort(Names)
	return Names
end

-- Call after every control has been created.
function ConfigManager:SnapshotDefaults()
	self.Defaults = self:Capture()
end

function ConfigManager:Reset()
	if not self.Defaults then
		return false, "Defaults were never captured"
	end
	return true, self:Apply(self.Defaults)
end

function ConfigManager:BuildSection(Box)
	local Library = self.Library

	local function Notify(Text)
		Library:Notify({ Title = "Config", Description = Text, Time = 4 })
	end

	Box:AddInput("VH_ConfigName", {
		Text = "Config name",
		Description = self:IsPersistent() and "Saved in the " .. self.Folder .. " folder of your workspace."
			or "This environment has no file functions: configs last only until the script stops.",
		Default = "",
		Placeholder = "my config",
	})

	Box:AddDropdown("VH_ConfigList", {
		Text = "Saved configs",
		Values = self:List(),
		AllowNull = true,
	})

	local function Refresh(Selected)
		local List = Library.Options.VH_ConfigList
		List:SetValues(self:List())
		List:SetValue(Selected)
	end

	Box:AddButton({
		Text = "Save config",
		Description = "Saves under the typed name, or over the selected config if the name is empty.",
		Func = function()
			local Typed = Library.Options.VH_ConfigName.Value
			local Name = Typed ~= "" and Typed or Library.Options.VH_ConfigList.Value
			local Success, Result = self:Save(Name)
			if Success then
				Refresh(Result)
				Notify("Saved " .. Result)
			else
				Notify(Result)
			end
		end,
	})

	Box:AddButton({
		Text = "Load config",
		Description = "Applies the selected config.",
		Func = function()
			local Name = Library.Options.VH_ConfigList.Value
			local Success, Applied, Skipped = self:Load(Name)
			if Success then
				Notify(string.format("Loaded %s: %d applied, %d skipped", Name, Applied, Skipped))
			else
				Notify(Applied)
			end
		end,
	})

	Box:AddButton({
		Text = "Delete config",
		Description = "Removes the selected config. Press twice.",
		DoubleClick = true,
		Func = function()
			local Success, Result = self:Delete(Library.Options.VH_ConfigList.Value)
			if Success then
				Refresh(nil)
				Notify("Deleted " .. Result)
			else
				Notify(Result)
			end
		end,
	})

	Box:AddButton({
		Text = "Reset to defaults",
		Description = "Puts every option back to its starting value. Saved files are kept. Press twice.",
		DoubleClick = true,
		Func = function()
			local Success, Result = self:Reset()
			Notify(Success and "All options reset" or Result)
		end,
	})
end

return ConfigManager
