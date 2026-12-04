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
local GetPlayerFacing = GetPlayerFacing
local GetTime = GetTime
local sqrt, max, min, cos, sin, huge = math.sqrt, math.max, math.min, math.cos, math.sin, math.huge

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
-- Approach estimate
---------------------------------------------------------------------------
-- The client tells addons where the player is but not where enemies are, and range checks only
-- answer yes/no in 5-yard steps. Each time a unit crosses a step (it goes from "inside 40 yd" to
-- "outside 40 yd", say), we know it was exactly that far from where the player stood at that
-- moment. A few of those circles pin down where the unit is, and from then on the distance is
-- simply the player's distance to that point: it follows the player forwards, backwards and
-- sideways, and is always kept inside what the range checks currently say.

local MAX_CROSSINGS = 8      -- crossings remembered per unit
local CROSSING_MAX_AGE = 15  -- seconds; older crossings are forgotten (the unit may have moved)
local MAX_RESIDUAL = 1.5     -- yards; crossings that disagree by more than this are dropped
local SLACK = 0.75           -- yards the estimate may stray outside the current step before it's pulled back
-- Range checks measure from edge to edge: the nominal range plus both units' combat reach. The
-- model places the unit's centre, so it adds a typical reach (player 1.5 + an average mob 1.5).
local REACH = 3
-- A unit that crosses steps faster or slower than the player's own movement explains is moving
-- itself (charging, fleeing). That closing speed is carried forward between steps and fades out.
local CLOSING_FADE = 1.5     -- seconds
local CLOSING_DEADBAND = 0.6 -- yards of disagreement put down to noise rather than unit movement
local CLOSING_MAX = 12       -- yards per second

function Range:BeginTick()
	self.now = GetTime()
	local ok, x, y, _, map = pcall(UnitPosition, "player")
	if ok and not (issecret(x) or issecret(y) or issecret(map)) and x and y then
		self.px, self.py, self.map = x, y, map
	else
		self.px, self.py, self.map = nil, nil, nil
	end
	local facing = GetPlayerFacing and GetPlayerFacing()
	self.facing = (facing and not issecret(facing)) and facing or nil
end

local function ResetModel(memo)
	memo.tx, memo.ty, memo.lo, memo.hi, memo.px, memo.py = nil, nil, nil, nil, nil, nil
	memo.closing, memo.crossedAt = nil, nil
	if memo.crossings then wipe(memo.crossings) end
end
Range.ResetModel = ResetModel

-- Least-squares fit of the unit's position to the remembered crossings (Gauss-Newton with a
-- little damping, starting from the current estimate so it settles on the nearer solution).
local function Solve(memo)
	local list = memo.crossings
	local tx, ty = memo.tx, memo.ty
	for _ = 1, 12 do
		local a11, a12, a22, g1, g2 = 0.05, 0, 0.05, 0, 0
		for i = 1, #list do
			local c = list[i]
			local dx, dy = tx - c.x, ty - c.y
			local d = sqrt(dx * dx + dy * dy)
			if d < 0.01 then d = 0.01 end
			local ux, uy, res = dx / d, dy / d, d - c.r
			a11, a12, a22 = a11 + ux * ux, a12 + ux * uy, a22 + uy * uy
			g1, g2 = g1 + ux * res, g2 + uy * res
		end
		local det = a11 * a22 - a12 * a12
		if det <= 0 then break end
		local sx = -(a22 * g1 - a12 * g2) / det
		local sy = -(a11 * g2 - a12 * g1) / det
		tx, ty = tx + sx, ty + sy
		if sx * sx + sy * sy < 1e-4 then break end
	end
	memo.tx, memo.ty = tx, ty
end

local function WorstResidual(memo)
	local worst = 0
	for _, c in ipairs(memo.crossings) do
		local dx, dy = memo.tx - c.x, memo.ty - c.y
		worst = max(worst, math.abs(sqrt(dx * dx + dy * dy) - c.r))
	end
	return worst
end

-- Distance the unit itself has closed since the last crossing, at a fading closing speed.
local function ClosedSince(memo, now)
	local speed = memo.closing
	if not speed or speed == 0 then return 0 end
	return speed * CLOSING_FADE * (1 - math.exp(-(now - memo.crossedAt) / CLOSING_FADE))
end

-- Estimated distance in range-check yards from (x, y) at time `now`.
local function ModelDistance(memo, x, y, now)
	local dx, dy = memo.tx - x, memo.ty - y
	return sqrt(dx * dx + dy * dy) - REACH - ClosedSince(memo, now)
end

-- Remember a crossing at (x, y) of a step `step` yards out. (mx, my) is how the player moved over
-- the crossing and `sign` is +1 if the unit got closer, -1 if it got further away.
local function AddCrossing(memo, x, y, step, mx, my, sign, now, facing)
	local list = memo.crossings
	if not list then
		list = {}
		memo.crossings = list
	end
	-- Compare where the model expected the unit with the step it actually crossed: a consistent
	-- difference means the unit is moving on its own.
	if memo.tx and memo.crossedAt then
		local elapsed = now - memo.crossedAt
		if elapsed > 0.15 and elapsed < 4 then
			local miss = ModelDistance(memo, x, y, now) - step
			local speed = (memo.closing or 0) * math.exp(-elapsed / CLOSING_FADE)
			if math.abs(miss) > CLOSING_DEADBAND then speed = speed + miss / elapsed end
			memo.closing = max(-CLOSING_MAX, min(CLOSING_MAX, speed))
		else
			memo.closing = 0
		end
	end
	memo.crossedAt = now
	local r = step + REACH
	for i = #list, 1, -1 do
		local c = list[i]
		local dx, dy = c.x - x, c.y - y
		if now - c.t > CROSSING_MAX_AGE or (c.r == r and dx * dx + dy * dy < 0.25) then
			table.remove(list, i)
		end
	end
	list[#list + 1] = { x = x, y = y, r = r, t = now }
	if #list > MAX_CROSSINGS then table.remove(list, 1) end

	if not memo.tx then
		-- First fix: the unit lies along the player's movement (ahead if we came closer, behind
		-- if we backed off), or straight ahead if the player wasn't moving.
		local len = sqrt(mx * mx + my * my)
		local ux, uy
		if len > 0.05 then
			ux, uy = sign * mx / len, sign * my / len
		elseif facing then
			ux, uy = cos(facing), sin(facing)
		else
			return
		end
		memo.tx, memo.ty = x + ux * r, y + uy * r
	end
	Solve(memo)
	-- A unit that has moved leaves old crossings that no longer fit; forget them.
	while #list > 1 and WorstResidual(memo) > MAX_RESIDUAL do
		table.remove(list, 1)
		Solve(memo)
	end
end

-- Feeds this tick's range step (lo, hi] into the unit's model and returns the estimated
-- distance in range-check yards, or nil if there is nothing to go on yet.
function Range:Track(memo, lo, hi)
	local px, py = self.px, self.py
	if not px then return hi and (lo + hi) / 2 or nil end
	if memo.map ~= self.map then
		ResetModel(memo)
		memo.map = self.map
	end

	local lastLo, lastHi = memo.lo, memo.hi
	if lastLo and (lastLo ~= lo or lastHi ~= hi) then
		local r, sign
		if hi and hi <= lastLo then
			r, sign = (hi + lastLo) / 2, 1           -- came closer
		elseif lastHi and lo >= lastHi then
			r, sign = (lo + lastHi) / 2, -1          -- moved away
		end
		if r then
			local lastX, lastY = memo.px, memo.py
			AddCrossing(memo, (px + lastX) / 2, (py + lastY) / 2, r, px - lastX, py - lastY, sign, self.now, self.facing)
		end
	end
	memo.lo, memo.hi, memo.px, memo.py = lo, hi, px, py

	local top = hi or huge
	if not memo.tx then
		if not hi then return nil end
		local mid = (lo + hi) / 2
		local facing = self.facing
		if not facing then return mid end
		-- Nothing crossed yet: assume the unit is straight ahead, halfway through its step.
		memo.tx, memo.ty = px + (mid + REACH) * cos(facing), py + (mid + REACH) * sin(facing)
	end

	local d = ModelDistance(memo, px, py, self.now)
	if d < lo - SLACK or d > top + SLACK then
		-- The unit moved, or the first guess was off: pull the estimate back inside the step and
		-- forget what led there.
		local want = d < lo and lo or top
		local dx, dy = memo.tx - px, memo.ty - py
		local len = sqrt(dx * dx + dy * dy)
		if len > 0.01 then
			memo.tx, memo.ty = px + dx / len * (want + REACH), py + dy / len * (want + REACH)
		end
		memo.closing = 0
		local list = memo.crossings
		if list then
			while #list > 1 do table.remove(list, 1) end
		end
		d = want
	end
	return max(lo, min(top, d))
end

---------------------------------------------------------------------------
-- Evaluate one unit
---------------------------------------------------------------------------
-- memo is a small per-marker table that keeps the unit's model between updates.
-- Returns state (ns.STATE_*) or nil, and approach progress 0..1 or nil.
function Range:Evaluate(unit, memo)
	if not self.spellID then return nil end
	local inRange = self:CheckShot(unit)
	if inRange == nil then
		ResetModel(memo)
		memo.state = nil
		return nil
	end

	local maxRange = self.maxRange
	local band = ns.APPROACH_YARDS
	local state, lo, hi

	if inRange then
		state, lo, hi = ns.STATE_IN, self.minRange, maxRange
	else
		local dist = self:ExactDistance(unit)
		if dist then
			-- Exact distances: learn where this unit actually drops out of range (range checks
			-- measure to the unit's edge) instead of trusting the spell's nominal range.
			self.exactSeen = true
			if self.minRange > 0 and dist < maxRange then
				memo.state = ns.STATE_CLOSE
				return ns.STATE_CLOSE
			end
			if memo.state == ns.STATE_IN then memo.edge = dist end
			memo.state = ns.STATE_OUT
			local over = dist - (memo.edge or maxRange)
			if over <= band then return ns.STATE_OUT, max(0, min(1, 1 - over / band)) end
			return ns.STATE_OUT
		end

		lo, hi = self:Bracket(unit)
		if hi and hi < maxRange then
			if self.minRange > 0 then
				-- Something shorter than the shot reaches the unit, yet the shot doesn't: dead zone.
				state, lo, hi = ns.STATE_CLOSE, 0, self.minRange
			else
				hi = nil
			end
		end
		if not state then
			state, lo = ns.STATE_OUT, max(lo, maxRange)
		end
	end

	local d = self:Track(memo, lo, hi)
	memo.state = state
	if state ~= ns.STATE_OUT or not d or d > maxRange + band then return state end
	return state, max(0, min(1, 1 - (d - maxRange) / band))
end
