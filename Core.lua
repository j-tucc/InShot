local ADDON_NAME, ns = ...
local L = ns.L

-- "Show On" choices, ordered from narrowest to broadest like the built-in NPC Names setting.
ns.SHOW_TARGET = 1
ns.SHOW_SMART = 2
ns.SHOW_HOSTILE = 3
ns.SHOW_ALL = 4
ns.SHOW_NONE = 5

ns.STYLE_ICON = 1
ns.STYLE_CROSSHAIR = 2
ns.STYLE_CROSSHAIR_TINT = 3
ns.STYLE_ORB = 4

ns.POS_LEFT = 1
ns.POS_RIGHT = 2
ns.POS_TOP = 3

-- Range states. nil means "can't tell / not applicable" and hides the marker.
ns.STATE_IN = 1
ns.STATE_OUT = 2
ns.STATE_CLOSE = 3 -- inside the shot's minimum range (the hunter dead zone)

ns.APPROACH_YARDS = 8

-- Low ammo reminder: where it shows.
ns.REMIND_OFF = 1
ns.REMIND_CHAT = 2
ns.REMIND_SCREEN = 3
ns.REMIND_BOTH = 4

ns.defaults = {
	showOn = ns.SHOW_SMART,
	meleeMode = true,
	aoeMode = true,
	targetFrame = true,
	showOutOfRange = true,
	style = ns.STYLE_ICON,
	position = ns.POS_TOP,
	scale = 1.0,
	approachRing = true,
	ammoWarning = true,
	lowAmmoReminder = ns.REMIND_BOTH,
	lowAmmoThreshold = 200,
	meleeAmmoThreshold = 50, -- warriors and rogues shoot far less
	cityReminder = true,
}

-- Some unit APIs on modern clients can hand addon code "secret" values that can't be compared.
ns.issecret = issecretvalue or function() return false end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
local frame = CreateFrame("Frame")
local handlers = {}

function ns.On(event, fn)
	if not handlers[event] then
		-- Skip events this client doesn't have instead of erroring.
		if not pcall(frame.RegisterEvent, frame, event) then return end
		handlers[event] = {}
	end
	table.insert(handlers[event], fn)
end

frame:SetScript("OnEvent", function(_, event, ...)
	local list = handlers[event]
	if list then
		for i = 1, #list do list[i](event, ...) end
	end
end)

---------------------------------------------------------------------------
-- Update loop
---------------------------------------------------------------------------
-- Range checks and the approach ring update every frame. Between full scans of the range ladder
-- only the two steps either side of each unit are asked, so this stays cheap.
local function OnUpdate()
	ns.Range:BeginTick()
	ns.Nameplates:Update()
	ns.TargetMarker:Update()
end

-- Re-applies settings to every marker and redraws them straight away.
function ns.Refresh()
	if not ns.db then return end
	ns.Nameplates:Refresh()
	ns.TargetMarker:Refresh()
	OnUpdate()
end

---------------------------------------------------------------------------
-- Startup
---------------------------------------------------------------------------
ns.On("ADDON_LOADED", function(_, name)
	if name ~= ADDON_NAME then return end
	InShotDB = InShotDB or {}
	-- v1 of the saved settings defaulted the marker to the left of the health bar, where quest
	-- addons put their objective icons; move anyone still on that old default above the name.
	if (InShotDB.version or 0) < 2 then
		if InShotDB.position == ns.POS_LEFT then InShotDB.position = ns.POS_TOP end
		InShotDB.version = 2
	end
	for key, value in pairs(ns.defaults) do
		if InShotDB[key] == nil then InShotDB[key] = value end
	end
	ns.db = InShotDB
	ns.Settings:Register()
end)

ns.On("PLAYER_LOGIN", function()
	ns.Range:Update()
	ns.Nameplates:Init()
	ns.TargetMarker:Init()
	frame:SetScript("OnUpdate", OnUpdate)
end)

---------------------------------------------------------------------------
-- Slash command
---------------------------------------------------------------------------
local function Print(msg)
	print("|cffffd200" .. L.ADDON_TITLE .. "|r " .. msg)
end
ns.Print = Print

SLASH_INSHOT1 = "/inshot"
SlashCmdList.INSHOT = function(msg)
	msg = strtrim(msg or ""):lower()
	if msg == "status" then
		local r = ns.Range
		if r.spellName then
			local yards = r.maxRange and tostring(r.maxRange) or "?"
			if r.minRange and r.minRange > 0 then yards = r.minRange .. "-" .. yards end
			Print(L.STATUS_SPELL:format(r.spellName, yards))
		else
			Print(L.STATUS_NONE)
		end
		Print(L.STATUS_DISTANCE:format(r:DescribeDistanceSource()))
		if r:MeleeMode() then Print(L.STATUS_MELEE) end
		if r:AoeMode() then Print(L.STATUS_AOE) end
		local ammo = r:DescribeAmmo()
		if ammo then Print(ammo) end
	elseif msg == "ammo" then
		ns.Ammo:Preview()
	elseif msg == "ladder" then
		if UnitExists("target") then
			Print(L.STATUS_LADDER:format(ns.Range:DescribeLadder("target")))
		else
			Print(L.STATUS_NO_TARGET)
		end
	elseif msg == "help" then
		Print(L.SLASH_HELP)
	else
		ns.Settings:Open()
	end
end
