local _, ns = ...
local L = ns.L

-- Low ammo reminder: counts the arrows or bullets your shot needs across all your bags and
-- warns in chat and/or the middle of the screen when it drops below a threshold, when it runs
-- out, and each time you walk into a major city while you're low.
local Ammo = {}
ns.Ammo = Ammo

local Range = ns.Range
local GetItemInfoInstant = C_Item and C_Item.GetItemInfoInstant

local RECOUNT_DELAY = 0.3    -- seconds to let a burst of bag events settle before counting
local RECOUNT_EVERY = 5      -- seconds; recount anyway in case this client skips a bag event
local LOGIN_DELAY = 3        -- seconds after entering the world before the first reminder
local SCREEN_TIME = 6        -- seconds the middle-of-screen message stays up
local SCREEN_COLOR = { r = 1, g = 0.6, b = 0.1 }

-- The six capitals, by name (English client) and by map ID (Classic and modern numbering).
local CITY_NAMES = {
	["Stormwind City"] = true, ["Ironforge"] = true, ["Darnassus"] = true,
	["Orgrimmar"] = true, ["Thunder Bluff"] = true, ["Undercity"] = true,
}
local CITY_MAPS = {
	[1453] = true, [1455] = true, [1457] = true, [1454] = true, [1456] = true, [1458] = true,
	[84] = true, [87] = true, [89] = true, [85] = true, [88] = true, [90] = true,
}

local lowArmed, emptyArmed = true, true -- each warning fires once until you restock past it
local ready = false                      -- false until shortly after entering the world
local cityName                           -- the major city you're in, if any

---------------------------------------------------------------------------
-- Counting
---------------------------------------------------------------------------
local function SlotItem(bag, slot)
	if C_Container and C_Container.GetContainerItemInfo then
		local info = C_Container.GetContainerItemInfo(bag, slot)
		if info then return info.itemID, info.stackCount end
	elseif GetContainerItemInfo then
		local _, count, _, _, _, _, _, _, _, itemID = GetContainerItemInfo(bag, slot)
		return itemID, count
	end
end

local function NumSlots(bag)
	if C_Container and C_Container.GetContainerNumSlots then return C_Container.GetContainerNumSlots(bag) end
	if GetContainerNumSlots then return GetContainerNumSlots(bag) end
	return 0
end

-- Arrows (or bullets) of the kind the equipped weapon fires, across the backpack, bags and
-- quivers. nil when the shot doesn't use ammo.
local function CountAmmo()
	local kind = Range.ammoKind
	if not kind or not GetItemInfoInstant or not Range.GameUsesAmmo() then return nil end
	local total = 0
	for bag = BACKPACK_CONTAINER or 0, NUM_BAG_SLOTS or 4 do
		for slot = 1, NumSlots(bag) or 0 do
			local itemID, count = SlotItem(bag, slot)
			if itemID and count then
				local _, _, _, _, _, classID, subclassID = GetItemInfoInstant(itemID)
				if classID == Range.PROJECTILE_CLASS and subclassID == kind then total = total + count end
			end
		end
	end
	return total
end

---------------------------------------------------------------------------
-- Barking
---------------------------------------------------------------------------
local function AmmoName()
	return Range.ammoKind == Range.ARROW and L.AMMO_ARROWS or L.AMMO_BULLETS
end

local function Bark(text)
	local mode = ns.db.lowAmmoReminder
	if mode == ns.REMIND_CHAT or mode == ns.REMIND_BOTH then ns.Print(text) end
	if mode == ns.REMIND_SCREEN or mode == ns.REMIND_BOTH then
		if RaidWarningUtil and RaidWarningUtil.AddMessage then
			RaidWarningUtil.AddMessage(text, SCREEN_COLOR, SCREEN_TIME)
		elseif RaidNotice_AddMessage and RaidWarningFrame then
			RaidNotice_AddMessage(RaidWarningFrame, text, SCREEN_COLOR, SCREEN_TIME)
		elseif UIErrorsFrame then
			UIErrorsFrame:AddMessage(text, SCREEN_COLOR.r, SCREEN_COLOR.g, SCREEN_COLOR.b)
		end
	end
end

local function LowText(total)
	if cityName then return L.AMMO_LOW_CITY:format(total, AmmoName(), cityName) end
	return L.AMMO_LOW:format(total, AmmoName())
end

-- Warriors and rogues only throw or shoot now and then, so they get their own, lower threshold.
local function Threshold()
	if Range:IsMeleeClass() then return ns.db.meleeAmmoThreshold end
	return ns.db.lowAmmoThreshold
end

local function Enabled()
	return ns.db and ns.db.lowAmmoReminder ~= ns.REMIND_OFF
end

-- Recounts and fires the low / out warnings when the count crosses below them.
function Ammo:Update()
	local total = CountAmmo()
	self.total = total
	if not total then
		lowArmed, emptyArmed = true, true
		return
	end
	if total > 0 then emptyArmed = true end
	if total >= Threshold() then lowArmed = true end
	if not ready or not Enabled() then return end
	if total == 0 and emptyArmed then
		emptyArmed, lowArmed = false, false
		Bark(L.AMMO_OUT:format(AmmoName()))
	elseif total < Threshold() and lowArmed then
		lowArmed = false
		Bark(LowText(total))
	end
end

local pending
function Ammo:Queue()
	if pending then return end
	pending = true
	C_Timer.After(RECOUNT_DELAY, function()
		pending = false
		Ammo:Update()
	end)
end

local function CurrentCity()
	local zone = GetRealZoneText and GetRealZoneText()
	local mapID = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
	if (zone and CITY_NAMES[zone]) or (mapID and CITY_MAPS[mapID]) then return zone or "" end
end

-- Walking into a major city while low is the reminder to stock up.
local function CheckCity()
	local city = CurrentCity()
	local entered = city and not cityName
	cityName = city
	if not entered or not ready or not Enabled() or not ns.db.cityReminder then return end
	local total = CountAmmo()
	Ammo.total = total
	if total and total < Threshold() then
		-- This counts as the low (or out) warning, so the next recount doesn't repeat it.
		lowArmed = false
		if total == 0 then emptyArmed = false end
		Bark(total == 0 and L.AMMO_OUT:format(AmmoName()) or LowText(total))
	end
end

-- After the threshold changes, re-arm quietly: moving the slider shouldn't set off a reminder.
function Ammo:SettingsChanged()
	local total = CountAmmo()
	self.total = total
	if total then lowArmed = total >= Threshold() end
end

-- /inshot ammo: show the reminder now, whatever the count, so it can be previewed.
function Ammo:Preview()
	cityName = CurrentCity()
	local total = CountAmmo()
	if not total then
		ns.Print(L.AMMO_NOT_NEEDED)
		return
	end
	local mode = ns.db.lowAmmoReminder
	if mode == ns.REMIND_OFF then ns.Print(L.AMMO_REMINDER_OFF) return end
	Bark(total == 0 and L.AMMO_OUT:format(AmmoName()) or LowText(total))
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
local function Queue() Ammo:Queue() end
ns.On("BAG_UPDATE_DELAYED", Queue)
ns.On("BAG_UPDATE", Queue)
ns.On("ZONE_CHANGED_NEW_AREA", CheckCity)
ns.On("PLAYER_ENTERING_WORLD", function()
	cityName = nil
	C_Timer.After(LOGIN_DELAY, function()
		ready = true
		CheckCity()   -- in a city: the city reminder
		Ammo:Update() -- anywhere else: the plain low reminder (once per login)
	end)
end)
ns.On("PLAYER_LOGIN", function()
	if C_Timer.NewTicker then C_Timer.NewTicker(RECOUNT_EVERY, Queue) end
end)
