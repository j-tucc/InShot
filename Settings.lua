local ADDON_NAME, ns = ...
local L = ns.L

-- Options > AddOns > InShot, built with the game's own Settings controls.
local SettingsPanel = {}
ns.Settings = SettingsPanel

local function DropdownOptions(entries)
	return function()
		local container = Settings.CreateControlTextContainer()
		for _, e in ipairs(entries) do
			container:Add(e[1], e[2], e[3])
		end
		return container:GetData()
	end
end

local function ApproachTooltip()
	local mode = ns.Range:DistanceMode()
	local note = mode == "exact" and L.APPROACH_EXACT
		or mode == "estimated" and L.APPROACH_ESTIMATED
		or L.APPROACH_UNAVAILABLE
	return L.APPROACH_RING_TOOLTIP .. "\n\n" .. note
end

function SettingsPanel:Register()
	local db = ns.db
	local category, layout = Settings.RegisterVerticalLayoutCategory(L.ADDON_TITLE)
	self.category = category

	local function OnChanged()
		ns.Refresh()
		ns.Ammo:SettingsChanged()
	end

	local function AddSetting(key, varType, name)
		local setting = Settings.RegisterAddOnSetting(category, ADDON_NAME .. "_" .. key, key, db, varType, name, ns.defaults[key])
		setting:SetValueChangedCallback(OnChanged)
		return setting
	end

	layout:AddInitializer(CreateSettingsListSectionHeaderInitializer(L.SECTION_MARKERS))

	Settings.CreateDropdown(category, AddSetting("showOn", Settings.VarType.Number, L.SHOW_ON), DropdownOptions({
		{ ns.SHOW_TARGET, L.SHOW_ON_TARGET, L.SHOW_ON_TARGET_TOOLTIP },
		{ ns.SHOW_SMART, L.SHOW_ON_SMART, L.SHOW_ON_SMART_TOOLTIP },
		{ ns.SHOW_HOSTILE, L.SHOW_ON_HOSTILE, L.SHOW_ON_HOSTILE_TOOLTIP },
		{ ns.SHOW_ALL, L.SHOW_ON_ALL, L.SHOW_ON_ALL_TOOLTIP },
		{ ns.SHOW_NONE, L.SHOW_ON_NONE, L.SHOW_ON_NONE_TOOLTIP },
	}), L.SHOW_ON_TOOLTIP)

	Settings.CreateCheckbox(category, AddSetting("meleeMode", Settings.VarType.Boolean, L.MELEE_MODE), L.MELEE_MODE_TOOLTIP)

	Settings.CreateCheckbox(category, AddSetting("aoeMode", Settings.VarType.Boolean, L.AOE_MODE), L.AOE_MODE_TOOLTIP)

	Settings.CreateCheckbox(category, AddSetting("targetFrame", Settings.VarType.Boolean, L.TARGET_FRAME), L.TARGET_FRAME_TOOLTIP)

	Settings.CreateCheckbox(category, AddSetting("showOutOfRange", Settings.VarType.Boolean, L.SHOW_OUT_OF_RANGE), L.SHOW_OUT_OF_RANGE_TOOLTIP)

	Settings.CreateDropdown(category, AddSetting("style", Settings.VarType.Number, L.MARKER_STYLE), DropdownOptions({
		{ ns.STYLE_ICON, L.STYLE_ICON, L.STYLE_ICON_TOOLTIP },
		{ ns.STYLE_CROSSHAIR, L.STYLE_CROSSHAIR, L.STYLE_CROSSHAIR_TOOLTIP },
		{ ns.STYLE_CROSSHAIR_TINT, L.STYLE_CROSSHAIR_TINT, L.STYLE_CROSSHAIR_TINT_TOOLTIP },
		{ ns.STYLE_ORB, L.STYLE_ORB, L.STYLE_ORB_TOOLTIP },
	}), L.MARKER_STYLE_TOOLTIP)

	Settings.CreateDropdown(category, AddSetting("position", Settings.VarType.Number, L.POSITION), DropdownOptions({
		{ ns.POS_TOP, L.POSITION_TOP },
		{ ns.POS_LEFT, L.POSITION_LEFT },
		{ ns.POS_RIGHT, L.POSITION_RIGHT },
	}), L.POSITION_TOOLTIP)

	do
		local options = Settings.CreateSliderOptions(0.5, 2, 0.05)
		options:SetLabelFormatter(MinimalSliderWithSteppersMixin.Label.Right, function(value)
			return string.format("%d%%", value * 100 + 0.5)
		end)
		Settings.CreateSlider(category, AddSetting("scale", Settings.VarType.Number, L.MARKER_SIZE), options, L.MARKER_SIZE_TOOLTIP)
	end

	layout:AddInitializer(CreateSettingsListSectionHeaderInitializer(L.SECTION_APPROACH))

	Settings.CreateCheckbox(category, AddSetting("approachRing", Settings.VarType.Boolean, L.APPROACH_RING), ApproachTooltip)

	layout:AddInitializer(CreateSettingsListSectionHeaderInitializer(L.SECTION_AMMO))

	Settings.CreateCheckbox(category, AddSetting("ammoWarning", Settings.VarType.Boolean, L.AMMO_WARNING), L.AMMO_WARNING_TOOLTIP)

	Settings.CreateDropdown(category, AddSetting("lowAmmoReminder", Settings.VarType.Number, L.LOW_AMMO_REMINDER), DropdownOptions({
		{ ns.REMIND_BOTH, L.REMIND_BOTH },
		{ ns.REMIND_CHAT, L.REMIND_CHAT },
		{ ns.REMIND_SCREEN, L.REMIND_SCREEN },
		{ ns.REMIND_OFF, L.REMIND_OFF },
	}), L.LOW_AMMO_REMINDER_TOOLTIP)

	do
		local options = Settings.CreateSliderOptions(50, 1000, 50)
		options:SetLabelFormatter(MinimalSliderWithSteppersMixin.Label.Right, function(value)
			return tostring(math.floor(value + 0.5))
		end)
		Settings.CreateSlider(category, AddSetting("lowAmmoThreshold", Settings.VarType.Number, L.LOW_AMMO_THRESHOLD), options, L.LOW_AMMO_THRESHOLD_TOOLTIP)
	end

	do
		local options = Settings.CreateSliderOptions(10, 500, 10)
		options:SetLabelFormatter(MinimalSliderWithSteppersMixin.Label.Right, function(value)
			return tostring(math.floor(value + 0.5))
		end)
		Settings.CreateSlider(category, AddSetting("meleeAmmoThreshold", Settings.VarType.Number, L.MELEE_AMMO_THRESHOLD), options, L.MELEE_AMMO_THRESHOLD_TOOLTIP)
	end

	Settings.CreateCheckbox(category, AddSetting("cityReminder", Settings.VarType.Boolean, L.CITY_REMINDER), L.CITY_REMINDER_TOOLTIP)

	Settings.RegisterAddOnCategory(category)
end

function SettingsPanel:Open()
	if self.category then
		Settings.OpenToCategory(self.category:GetID())
	end
end
