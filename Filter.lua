local _, ns = ...
local issecret = ns.issecret

-- Decides which units get a marker, based on the "Show On" setting.
local Filter = {}
ns.Filter = Filter

local QUEST_OBJECTIVE_LINE = Enum.TooltipDataLineType and Enum.TooltipDataLineType.QuestObjective or 8
local QUEST_CACHE_SECONDS = 3

-- Plain true/false from an API result, or nil if it's missing or secret.
local function Bool(v)
	if issecret(v) or v == nil then return nil end
	return v and true or false
end

local function Attackable(unit)
	return Bool(UnitCanAttack("player", unit)) == true
end

local function IsDead(unit)
	return Bool(UnitIsDead(unit)) == true
end

local function IsHostile(unit)
	local reaction = UnitReaction(unit, "player")
	if issecret(reaction) or not reaction then return false end
	return reaction <= 3 -- hated / hostile / unfriendly
end

---------------------------------------------------------------------------
-- In combat with me (or my pet)
---------------------------------------------------------------------------
local function OnThreatTable(who, unit)
	local situation = UnitThreatSituation(who, unit)
	if issecret(situation) then return nil end
	return situation ~= nil
end

function Filter:InCombatWithMe(unit)
	local mine = OnThreatTable("player", unit)
	if mine == nil then
		-- Threat state is hidden here; fall back to "we're both in combat".
		return Bool(UnitAffectingCombat(unit)) == true and Bool(UnitAffectingCombat("player")) == true
	end
	if mine then return true end
	if UnitExists("pet") and OnThreatTable("pet", unit) then return true end
	return false
end

---------------------------------------------------------------------------
-- Quest objectives
---------------------------------------------------------------------------
-- The unit tooltip lists quest objectives a unit counts towards, each flagged completed or not,
-- the same data the default tooltip shows. Falls back to the quest log's own check.
local function ScanQuest(unit)
	if C_TooltipInfo and C_TooltipInfo.GetUnit then
		local ok, data = pcall(C_TooltipInfo.GetUnit, unit)
		if ok and type(data) == "table" and type(data.lines) == "table" then
			local sawObjective = false
			for _, line in ipairs(data.lines) do
				local lineType = line.type
				if not issecret(lineType) and lineType == QUEST_OBJECTIVE_LINE then
					sawObjective = true
					local done = line.completed
					if issecret(done) or not done then return true end
				end
			end
			if sawObjective then return false end -- every objective for this unit is finished
		end
	end
	if C_QuestLog.UnitIsRelatedToActiveQuest then
		local ok, related = pcall(C_QuestLog.UnitIsRelatedToActiveQuest, unit)
		if ok and Bool(related) then return true end
	end
	return false
end

local questCache = {}

function Filter:IsQuestUnit(unit)
	local now = GetTime()
	local entry = questCache[unit]
	if entry and entry.expires > now then return entry.value end
	local ok, value = pcall(ScanQuest, unit)
	value = ok and value or false
	if not entry then
		entry = {}
		questCache[unit] = entry
	end
	entry.value, entry.expires = value, now + QUEST_CACHE_SECONDS
	return value
end

function Filter:ForgetQuestUnit(unit)
	if unit then questCache[unit] = nil else wipe(questCache) end
end

ns.On("QUEST_LOG_UPDATE", function() Filter:ForgetQuestUnit() end)
ns.On("UNIT_QUEST_LOG_CHANGED", function() Filter:ForgetQuestUnit() end)
ns.On("PLAYER_TARGET_CHANGED", function() Filter:ForgetQuestUnit("target") end)
ns.On("NAME_PLATE_UNIT_ADDED", function(_, unit) Filter:ForgetQuestUnit(unit) end)
ns.On("NAME_PLATE_UNIT_REMOVED", function(_, unit) Filter:ForgetQuestUnit(unit) end)

---------------------------------------------------------------------------
-- The decision
---------------------------------------------------------------------------
function Filter:ShouldShow(unit, isTarget, mode)
	if mode == ns.SHOW_NONE then return false end
	if not Attackable(unit) or IsDead(unit) then return false end
	if isTarget then return true end
	if mode == ns.SHOW_TARGET then return false end
	if mode == ns.SHOW_ALL then return true end
	if mode == ns.SHOW_HOSTILE and IsHostile(unit) then return true end
	-- SHOW_SMART, and the extras SHOW_HOSTILE adds on top of hostile units.
	return self:InCombatWithMe(unit) or self:IsQuestUnit(unit)
end
