local _, ns = ...

-- Puts a marker on each nameplate the "Show On" setting picks.
local Nameplates = {}
ns.Nameplates = Nameplates

-- Who gets a marker changes slowly (combat, quests, reaction), so that is decided 10 times a
-- second; range and the approach ring still update every frame.
local FILTER_INTERVAL = 0.1

local active = {}          -- nameplate unit token -> marker
local markerForPlate = {}  -- nameplate base frame -> marker (plates are reused, so are markers)
local initialized = false

local function GetPlate(unit)
	local ok, plate = pcall(C_NamePlate.GetNamePlateForUnit, unit)
	if ok then return plate end
end

local function Attach(unit)
	local plate = GetPlate(unit)
	if not plate or (plate.IsForbidden and plate:IsForbidden()) then return end
	local marker = markerForPlate[plate]
	if not marker then
		-- Parent to the stable base frame; Blizzard swaps the UnitFrame inside it as plates are reused.
		marker = ns.Marker.Create(plate)
		markerForPlate[plate] = marker
	end
	marker.plate = plate
	marker.anchor, marker.anchorMode = nil, nil
	marker.filterAt = nil
	marker:ResetMemo()
	active[unit] = marker
end

local function Detach(unit)
	local marker = active[unit]
	if marker then
		marker:Hide()
		active[unit] = nil
	end
end

local function Shown(region)
	return region and region:IsShown()
end

-- Anchors the marker above the name (default), or beside the health bar, stepping around the
-- raid icon and elite badge on the left or the level box on the right.
local function Place(marker, unitFrame, position)
	local anchor, point, relPoint, x, y
	local bars = unitFrame.HealthBarsContainer or unitFrame.healthBar
	if position == ns.POS_TOP and unitFrame.name then
		-- High enough that the approach ring clears the name text.
		anchor, point, relPoint, x, y = unitFrame.name, "BOTTOM", "TOP", 0, 14
	elseif position == ns.POS_RIGHT then
		anchor = bars
		if Shown(unitFrame.PlayerLevelDiffFrame) then anchor = unitFrame.PlayerLevelDiffFrame end
		point, relPoint, x, y = "LEFT", "RIGHT", 4, 0
	else
		anchor = bars
		if Shown(unitFrame.RaidTargetFrame) then anchor = unitFrame.RaidTargetFrame end
		if Shown(unitFrame.ClassificationFrame) then anchor = unitFrame.ClassificationFrame end
		point, relPoint, x, y = "RIGHT", "LEFT", -4, 0
	end
	if not anchor then return false end
	if marker.anchor ~= anchor or marker.anchorMode ~= position then
		marker:ClearAllPoints()
		marker:SetPoint(point, anchor, relPoint, x, y)
		marker:SetFrameLevel(unitFrame:GetFrameLevel() + 10)
		marker.anchor, marker.anchorMode = anchor, position
	end
	return true
end

function Nameplates:Init()
	if initialized then return end
	initialized = true
	ns.On("NAME_PLATE_UNIT_ADDED", function(_, unit) Attach(unit) end)
	ns.On("NAME_PLATE_UNIT_REMOVED", function(_, unit) Detach(unit) end)
	-- Plates that already exist, e.g. after /reload.
	for i = 1, 40 do
		local unit = "nameplate" .. i
		if UnitExists(unit) then Attach(unit) end
	end
end

function Nameplates:Refresh()
	for _, marker in pairs(markerForPlate) do
		marker:ApplySettings()
		marker.anchor = nil
		marker.filterAt = nil
	end
end

function Nameplates:Update()
	if not initialized then return end
	local db = ns.db
	local mode = db.showOn
	-- Melee mode marks only the target, whatever Show On says (None still means none).
	if mode ~= ns.SHOW_NONE and ns.Range:MeleeMode() then mode = ns.SHOW_TARGET end
	local now = GetTime()
	local targetPlate = UnitExists("target") and GetPlate("target") or nil
	for unit, marker in pairs(active) do
		local unitFrame = marker.plate.UnitFrame
		local isTarget = marker.plate == targetPlate
		if not marker.filterAt or now - marker.filterAt >= FILTER_INTERVAL or isTarget ~= marker.wasTarget then
			marker.wanted = mode ~= ns.SHOW_NONE and ns.Filter:ShouldShow(unit, isTarget, mode)
			marker.filterAt, marker.wasTarget = now, isTarget
		end
		local shown = false
		if unitFrame and marker.wanted and Place(marker, unitFrame, db.position) then
			local state, progress, aoe = ns.Range:Evaluate(unit, marker.memo)
			marker:Render(state, progress, aoe)
			shown = state ~= nil
		end
		if not shown then
			marker:Hide()
			marker.state = nil
		end
	end
end
