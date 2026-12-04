local _, ns = ...
local issecret = ns.issecret

-- Works out which ranged shot the player has, whether a unit is inside its range, and, for the
-- approach ring, roughly how far outside that range the unit is.
local Range = {}
ns.Range = Range

local IsSpellInRange = C_Spell.IsSpellInRange
local GetSpellInfo = C_Spell.GetSpellInfo
local IsSpellHarmful = C_Spell.IsSpellHarmful
local IsItemInRange = C_Item and C_Item.IsItemInRange
local GetItemInfoInstant = C_Item and C_Item.GetItemInfoInstant
local CheckInteractDistance = CheckInteractDistance
local UnitDistanceSquared = UnitDistanceSquared
local UnitPosition = UnitPosition
local GetUnitSpeed = GetUnitSpeed
local sqrt, max, min = math.sqrt, math.max, math.min

local WEAPON_CLASS = Enum.ItemClass and Enum.ItemClass.Weapon or 2

-- Ranged weapon subclass -> the spell that fires it.
local SHOT_BY_WEAPON = {
	[2] = 2480,  -- Bow: Shoot Bow
	[3] = 7918,  -- Gun: Shoot Gun
	[18] = 7919, -- Crossbow: Shoot Crossbow
	[16] = 2764, -- Thrown: Throw
	[19] = 5019, -- Wand: Shoot
}

-- Classes whose shot doesn't depend on the equipped weapon type.
local CLASS_SHOT = {
	HUNTER = 75, -- Auto Shot
}

-- Without a usable ranged weapon, casters fall back to their first ranged damage spell.
local CLASS_FALLBACK = {
	DRUID = 5176,   -- Wrath
	SHAMAN = 403,   -- Lightning Bolt
	MAGE = 133,     -- Fireball
	PRIEST = 585,   -- Smite
	WARLOCK = 686,  -- Shadow Bolt
}

local RANGED_SLOTS = { INVSLOT_RANGED or 18, INVSLOT_MAINHAND or 16, INVSLOT_OFFHAND or 17 }

-- Items whose use effect has a fixed range. The game's item range check then works as an extra
-- "ruler" step when estimating how far away a unit is. These IDs were found on WoW: Forever by
-- checking which items' range checks answer for hostile NPCs (in and out of combat). Several IDs
-- per step; the first one that answers is remembered.
local RANGE_ITEMS = {
	[10] = { 9606, 9618, 9619 },     -- Muisek Vessels
	[15] = { 4559 },
	[20] = { 1191, 4388, 2012 },     -- Bag of Marbles, Discombobulator Ray
	[25] = { 13289, 274414 },        -- Egan's Blaster
	[30] = { 835, 1434, 1404 },      -- Large Rope Net, Glowing Wax Stick, Tidal Charm
	[35] = { 1399, 996, 1258 },      -- Magic Candle
	[40] = { 4945, 8348 },           -- Faintly Glowing Skull, Helm of Fire
	[45] = { 221316 },
}

-- CheckInteractDistance index 4 ("follow", ~28 yd) also answers for NPCs. The trade and duel
-- distances only apply to players.
local INTERACT_STEPS = {
	{ yards = 28, index = 4 },
}

local function ToBool(v)
	if issecret(v) or v == nil then return nil end
	if v == true or v == 1 then return true end
	if v == false or v == 0 then return false end
	return nil
end

---------------------------------------------------------------------------
-- Which shot?
---------------------------------------------------------------------------
local function FindShotSpell()
	local _, class = UnitClass("player")
	if CLASS_SHOT[class] then return CLASS_SHOT[class] end
	for _, slot in ipairs(RANGED_SLOTS) do
		local itemID = GetInventoryItemID("player", slot)
		if itemID and GetItemInfoInstant then
			local _, _, _, _, _, classID, subclassID = GetItemInfoInstant(itemID)
			if classID == WEAPON_CLASS and SHOT_BY_WEAPON[subclassID] then
				return SHOT_BY_WEAPON[subclassID]
			end
		end
	end
	return CLASS_FALLBACK[class]
end

function Range:Update()
	local spellID = FindShotSpell()
	local info = spellID and GetSpellInfo(spellID)
	if info and info.maxRange and info.maxRange > 0 then
		self.spellID = spellID
		self.spellName = info.name
		self.icon = info.iconID
		self.minRange = info.minRange or 0
		self.maxRange = info.maxRange
	else
		self.spellID, self.spellName, self.icon, self.minRange, self.maxRange = nil, nil, nil, nil, nil
	end
	self:BuildLadder()
	ns.Refresh()
end

local pendingUpdate
local function QueueUpdate()
	if pendingUpdate then return end
	pendingUpdate = true
	C_Timer.After(0.25, function()
		pendingUpdate = false
		Range:Update()
	end)
end

ns.On("PLAYER_EQUIPMENT_CHANGED", QueueUpdate)
ns.On("SPELLS_CHANGED", QueueUpdate)
ns.On("CHARACTER_POINTS_CHANGED", QueueUpdate)
ns.On("PLAYER_TALENT_UPDATE", QueueUpdate)

---------------------------------------------------------------------------
-- In / out of range
---------------------------------------------------------------------------
function Range:CheckShot(unit)
	local r = ToBool(IsSpellInRange(self.spellID, unit))
	if r == nil and self.spellName then
		r = ToBool(IsSpellInRange(self.spellName, unit))
	end
	return r
end

---------------------------------------------------------------------------
-- Distance
---------------------------------------------------------------------------
-- Exact distance, if this client lets addons have it for this unit.
function Range:ExactDistance(unit)
	if UnitDistanceSquared then
		local ok, d2, checked = pcall(UnitDistanceSquared, unit)
		if ok and not issecret(d2) and not issecret(checked) and checked and d2 then
			return sqrt(d2)
		end
	end
	if UnitPosition then
		local ok1, y1, x1, _, map1 = pcall(UnitPosition, "player")
		local ok2, y2, x2, _, map2 = pcall(UnitPosition, unit)
		if ok1 and ok2 and not (issecret(y1) or issecret(y2) or issecret(x1) or issecret(x2) or issecret(map1) or issecret(map2))
			and y1 and y2 and map1 == map2 then
			local dy, dx = y1 - y2, x1 - x2
			return sqrt(dy * dy + dx * dx)
		end
	end
	return nil
end

-- The ladder is a sorted list of yes/no range checks with known distances. Asking each one
-- whether the unit is inside it brackets the unit's distance between two steps.
function Range:BuildLadder()
	local steps, seen = {}, {}
	local function add(step)
		local key = step.yards .. (step.combatSafe and "c" or "")
		if seen[key] then return end
		seen[key] = true
		steps[#steps + 1] = step
	end

	-- Harmful spells the player knows. Spell range checks work in combat.
	if C_SpellBook and C_SpellBook.GetNumSpellBookSkillLines and self.spellID then
		local bank = Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player or 0
		local spellType = Enum.SpellBookItemType and Enum.SpellBookItemType.Spell
		for line = 1, C_SpellBook.GetNumSpellBookSkillLines() do
			local lineInfo = C_SpellBook.GetSpellBookSkillLineInfo(line)
			if lineInfo and not lineInfo.shouldHide then
				for slot = lineInfo.itemIndexOffset + 1, lineInfo.itemIndexOffset + lineInfo.numSpellBookItems do
					local item = C_SpellBook.GetSpellBookItemInfo(slot, bank)
					local id = item and item.spellID
					if id and not item.isPassive and (not spellType or item.itemType == spellType) and id ~= self.spellID then
						local info = GetSpellInfo(id)
						if info and info.maxRange and info.maxRange > 0 and (info.minRange or 0) == 0
							and (not IsSpellHarmful or IsSpellHarmful(id)) then
							add({ yards = info.maxRange, spell = id, combatSafe = true })
						end
					end
				end
			end
		end
	end

	-- Items and the interact distance. On Forever these answer for enemies in combat too; if a
	-- restricted area stops them answering they are simply skipped.
	if IsItemInRange then
		for yards, ids in pairs(RANGE_ITEMS) do
			for _, id in ipairs(ids) do C_Item.RequestLoadItemDataByID(id) end
			add({ yards = yards, items = ids })
		end
	end
	if CheckInteractDistance then
		for _, s in ipairs(INTERACT_STEPS) do add({ yards = s.yards, interact = s.index }) end
	end

	table.sort(steps, function(a, b) return a.yards < b.yards end)
	self.ladder = steps
end

local function RunStep(step, unit)
	if step.spell then
		return ToBool(IsSpellInRange(step.spell, unit))
	end
	if step.items then
		if step.item then return ToBool(IsItemInRange(step.item, unit)) end
		for _, id in ipairs(step.items) do
			local ok, r = pcall(IsItemInRange, id, unit)
			if ok then
				r = ToBool(r)
				if r ~= nil then
					step.item = id -- remember the one that works
					return r
				end
			end
		end
		return nil
	end
	if step.interact then
		local ok, r = pcall(CheckInteractDistance, unit, step.interact)
		if ok then return ToBool(r) end
		return nil
	end
end

-- Returns the tightest bracket (lo, hi] the ladder can put the unit in. hi is nil if no step
-- reaches the unit.
function Range:Bracket(unit)
	local lo, hi = 0, nil
	for i = 1, #self.ladder do
		local step = self.ladder[i]
		local r = RunStep(step, unit)
		if r == true then
			hi = step.yards
			break
		elseif r == false then
			lo = step.yards
		end
	end
	return lo, hi
end

function Range:DescribeDistanceSource()
	local L = ns.L
	if self.exactSeen then return L.DIST_EXACT end
	local n = 0
	for _, step in ipairs(self.ladder or {}) do
		if self.maxRange and step.yards > self.maxRange and step.yards <= self.maxRange + 10 then n = n + 1 end
	end
	if n > 0 then return L.DIST_LADDER:format(n) end
	return L.DIST_NONE
end

-- "exact", "estimated" or "none" for the approach ring's settings tooltip.
function Range:DistanceMode()
	if self.exactSeen then return "exact" end
	for _, step in ipairs(self.ladder or {}) do
		if self.maxRange and step.yards > self.maxRange and step.yards <= self.maxRange + ns.APPROACH_YARDS then
			return "estimated"
		end
	end
	return "none"
end

---------------------------------------------------------------------------
-- Evaluate one unit
---------------------------------------------------------------------------
-- memo is a small per-marker table that keeps smoothing state between updates.
-- Returns state (ns.STATE_*) or nil, and approach progress 0..1 or nil.
function Range:Evaluate(unit, memo, dt)
	if not self.spellID then return nil end
	local inRange = self:CheckShot(unit)
	if inRange == nil then
		memo.state = nil
		return nil
	end

	local maxRange = self.maxRange
	local band = ns.APPROACH_YARDS
	local wasState = memo.state

	if inRange then
		memo.state = ns.STATE_IN
		memo.lo, memo.hi, memo.est = nil, nil, nil
		return ns.STATE_IN
	end

	-- Out of range: too close or too far, and how far?
	local dist = self:ExactDistance(unit)
	if dist then
		self.exactSeen = true
		if self.minRange > 0 and dist < maxRange then
			memo.state = ns.STATE_CLOSE
			return ns.STATE_CLOSE
		end
		-- Range checks measure to the edge of the unit, so learn where this unit actually drops
		-- out of range instead of trusting the spell's nominal range.
		if wasState == ns.STATE_IN then memo.edge = dist end
		local edge = memo.edge or maxRange
		memo.state = ns.STATE_OUT
		local over = dist - edge
		if over <= band then
			return ns.STATE_OUT, max(0, min(1, 1 - over / band))
		end
		return ns.STATE_OUT
	end

	local lo, hi = self:Bracket(unit)
	if hi and hi < maxRange then
		-- Something shorter than the shot reaches the unit, yet the shot doesn't: dead zone.
		if self.minRange > 0 then
			memo.state = ns.STATE_CLOSE
			return ns.STATE_CLOSE
		end
		hi = nil
	end
	memo.state = ns.STATE_OUT
	lo = max(lo, maxRange)
	if not hi or hi > maxRange + band + 0.5 then
		memo.lo, memo.hi, memo.est = nil, nil, nil
		return ns.STATE_OUT
	end

	-- The ladder only says "somewhere between lo and hi". Between steps, slide the estimate
	-- with the player's own movement so the ring fills smoothly instead of jumping.
	if memo.lo ~= lo or memo.hi ~= hi or not memo.est then
		if wasState == ns.STATE_IN then
			memo.est, memo.dir = lo, 1        -- just stepped out of range
		elseif memo.hi and hi < memo.hi then
			memo.est, memo.dir = hi, -1       -- just crossed a step coming closer
		elseif memo.lo and lo > memo.lo then
			memo.est, memo.dir = lo, 1        -- just crossed a step moving away
		else
			memo.est, memo.dir = hi, -1       -- first sighting: assume we're approaching
		end
		memo.lo, memo.hi = lo, hi
	else
		local speed = GetUnitSpeed and GetUnitSpeed("player") or 0
		if not issecret(speed) and speed > 0 then
			memo.est = max(lo, min(hi, memo.est + memo.dir * speed * (dt or 0.1)))
		end
	end
	return ns.STATE_OUT, max(0, min(1, 1 - (memo.est - maxRange) / band))
end
