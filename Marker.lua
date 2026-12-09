local _, ns = ...

-- The marker widget shared by nameplates and the target frame: a small badge in Blizzard art,
-- plus an optional radial ring that fills as you close the last few yards to shot range.
local Marker = {}
ns.Marker = Marker

local min, abs = math.min, math.abs

local BASE_SIZE = 16
local RING_SCALE = 1.9
local AMMO_SCALE = 0.65 -- out-of-ammo badge, relative to the marker
-- The ring follows each frame's reading exactly. Only a sudden jump (a range step correcting the
-- estimate) glides, at GLIDE_RATE per second, so the ring never snaps.
local GLIDE_RATE = 20
local JUMP = 0.04       -- progress per frame treated as normal movement...
local JUMP_SPEED = 2    -- ...plus this much per second of frame time (2/s is 16 yd/s at 8 yd)

-- First atlas in each list that exists on this client is used.
local ATLAS = {
	iconBorder = { "worldquest-tracker-ring", "adventures-ring-gold", "ChallengeMode-AffixRing-Sm" },
	iconMask = { "CircleMaskScalable", "CircleMask" },
	crossIn = { "crosshair_crosshairs_48", "crosshair_attack_48" },
	crossOut = { "crosshair_unablecrosshairs_48", "crosshair_unableattack_48" },
	ringFill = { "gamepad-press&hold-loadBar" },
	ringBack = { "gamepad-press&hold-loadBar-BG" },
}

local resolved = {}
local function Atlas(key)
	if resolved[key] == nil then
		resolved[key] = false
		for _, name in ipairs(ATLAS[key]) do
			if C_Texture.GetAtlasInfo(name) then
				resolved[key] = name
				break
			end
		end
	end
	return resolved[key] or nil
end

local function SetAtlasOrHide(texture, key)
	local name = Atlas(key)
	if name then texture:SetAtlas(name) end
	return name ~= nil
end

-- Tints for the Shot Icon and Crosshair styles. Out of range uses the same red the action bars use.
local TINT_IN = { 1, 1, 1 }
local TINT_OUT = { 0.85, 0.15, 0.15 }
local TINT_CLOSE = { 1, 0.55, 0.1 }

-- Distance colours for the Tinted Crosshair and Gradient Orb styles: red out of range, shading
-- to yellow over the approach ring's last 8 yards, green in range, orange inside the minimum range.
local DIST_RED = { 0.95, 0.18, 0.12 }
local DIST_YELLOW = { 1, 0.85, 0.1 }
local DIST_GREEN = { 0.3, 0.95, 0.3 }
local DIST_CLOSE = { 1, 0.5, 0.05 }

local function DistanceColor(state, approach)
	local c
	if state == ns.STATE_IN then
		c = DIST_GREEN
	elseif state == ns.STATE_CLOSE then
		c = DIST_CLOSE
	elseif not approach then
		c = DIST_RED
	else
		local a, b = DIST_RED, DIST_YELLOW
		return a[1] + (b[1] - a[1]) * approach, a[2] + (b[2] - a[2]) * approach, a[3] + (b[3] - a[3]) * approach
	end
	return c[1], c[2], c[3]
end

local function UsesDistanceColor(style)
	return style == ns.STYLE_CROSSHAIR_TINT or style == ns.STYLE_ORB
end

local MarkerMixin = {}

function Marker.Create(parent, baseSize)
	local f = CreateFrame("Frame", nil, parent)
	Mixin(f, MarkerMixin)
	f.baseSize = baseSize or BASE_SIZE
	f:SetSize(f.baseSize, f.baseSize)
	f:Hide()
	f.memo = {}

	-- Approach ring (behind the badge).
	f.RingBack = f:CreateTexture(nil, "BACKGROUND")
	f.RingBack:SetPoint("CENTER")
	f.Ring = f:CreateTexture(nil, "BORDER")
	f.Ring:SetPoint("CENTER")
	f.hasRing = SetAtlasOrHide(f.RingBack, "ringBack") and SetAtlasOrHide(f.Ring, "ringFill")
		and f.Ring.SetRadialProgressBarPercent ~= nil
	f.RingBack:Hide()
	f.Ring:Hide()

	-- Shot Icon style: the spell icon in a round frame.
	f.Icon = f:CreateTexture(nil, "ARTWORK")
	f.Icon:SetAllPoints()
	-- Gradient Orb style: the same round frame filled with a vertical gradient.
	f.Orb = f:CreateTexture(nil, "ARTWORK")
	f.Orb:SetAllPoints()
	f.Orb:SetTexture("Interface\\Buttons\\WHITE8x8")
	f.orbTop, f.orbBottom = CreateColor(1, 1, 1, 1), CreateColor(1, 1, 1, 1)
	local maskName = Atlas("iconMask")
	if maskName then
		f.IconMask = f:CreateMaskTexture()
		f.IconMask:SetAtlas(maskName)
		f.IconMask:SetAllPoints(f)
		f.Icon:AddMaskTexture(f.IconMask)
		f.Orb:AddMaskTexture(f.IconMask)
	end
	f.IconBorder = f:CreateTexture(nil, "OVERLAY")
	f.IconBorder:SetPoint("CENTER")
	f.hasIconBorder = SetAtlasOrHide(f.IconBorder, "iconBorder")

	-- Crosshair styles.
	f.Cross = f:CreateTexture(nil, "ARTWORK")
	f.Cross:SetPoint("CENTER")

	-- Out-of-ammo badge in the bottom-right corner: the ammo the shot needs, greyed out and
	-- tinted red like an action button you can't use.
	f.AmmoIcon = f:CreateTexture(nil, "OVERLAY", nil, 2)
	f.AmmoIcon:SetPoint("CENTER", f, "BOTTOMRIGHT", -1, 1)
	f.AmmoIcon:SetDesaturated(true)
	f.AmmoIcon:SetVertexColor(TINT_OUT[1], TINT_OUT[2], TINT_OUT[3])
	if maskName then
		f.AmmoMask = f:CreateMaskTexture()
		f.AmmoMask:SetAtlas(maskName)
		f.AmmoMask:SetAllPoints(f.AmmoIcon)
		f.AmmoIcon:AddMaskTexture(f.AmmoMask)
	end
	f.AmmoBorder = f:CreateTexture(nil, "OVERLAY", nil, 3)
	f.AmmoBorder:SetPoint("CENTER", f.AmmoIcon)
	f.hasAmmoBorder = SetAtlasOrHide(f.AmmoBorder, "iconBorder")
	f.AmmoBorder:SetDesaturated(true)
	f.AmmoBorder:SetVertexColor(TINT_OUT[1], TINT_OUT[2], TINT_OUT[3])
	f.AmmoIcon:Hide()
	f.AmmoBorder:Hide()

	-- Brief pop when a unit comes into range.
	f.Pop = f:CreateAnimationGroup()
	local grow = f.Pop:CreateAnimation("Scale")
	grow:SetScaleFrom(1.45, 1.45)
	grow:SetScaleTo(1, 1)
	grow:SetDuration(0.25)
	grow:SetSmoothing("OUT")

	f:ApplySettings()
	return f
end

function MarkerMixin:ApplySettings()
	local db = ns.db
	local size = self.baseSize
	local style = db and db.style or ns.STYLE_ICON
	self.style = style
	self.distanceColor = UsesDistanceColor(style)
	self:SetScale(db and db.scale or 1)

	local ringSize = size * RING_SCALE
	self.RingBack:SetSize(ringSize, ringSize)
	self.Ring:SetSize(ringSize, ringSize)

	local round = style == ns.STYLE_ICON or style == ns.STYLE_ORB
	local cross = style == ns.STYLE_CROSSHAIR or style == ns.STYLE_CROSSHAIR_TINT
	self.Icon:SetShown(style == ns.STYLE_ICON)
	self.Orb:SetShown(style == ns.STYLE_ORB)
	self.IconBorder:SetShown(round and self.hasIconBorder)
	self.Cross:SetShown(cross)

	self.IconBorder:SetSize(size * 1.45, size * 1.45)
	self.IconBorder:SetDesaturated(false)
	self.IconBorder:SetVertexColor(1, 1, 1)
	self.Cross:SetSize(size * 1.5, size * 1.5)
	local ammoSize = size * AMMO_SCALE
	self.AmmoIcon:SetSize(ammoSize, ammoSize)
	self.AmmoBorder:SetSize(ammoSize * 1.45, ammoSize * 1.45)
	self.Cross:SetDesaturated(style == ns.STYLE_CROSSHAIR_TINT)
	self:UpdateIcon()
	if style == ns.STYLE_CROSSHAIR_TINT then
		SetAtlasOrHide(self.Cross, "crossIn")
	end
	self.state = nil -- force the next Render to restyle
end

-- The shot's icon, or Arcane Explosion's while the marker shows that range instead.
function MarkerMixin:UpdateIcon()
	if self.style ~= ns.STYLE_ICON then return end
	local Range = ns.Range
	local icon = self.aoe and Range.aoeIcon or Range.icon
	self.Icon:SetTexture(icon or 136243) -- question mark until the shot is known
end

function MarkerMixin:ResetMemo()
	wipe(self.memo)
	self.state = nil
end

function MarkerMixin:ApplyDistanceColor()
	local r, g, b = DistanceColor(self.state, self.value)
	if self.style == ns.STYLE_CROSSHAIR_TINT then
		self.Cross:SetVertexColor(r, g, b)
	else
		-- Lighter at the top, darker at the bottom.
		self.orbTop:SetRGBA(r + (1 - r) * 0.35, g + (1 - g) * 0.35, b + (1 - b) * 0.35, 1)
		self.orbBottom:SetRGBA(r * 0.45, g * 0.45, b * 0.45, 1)
		self.Orb:SetGradient("VERTICAL", self.orbBottom, self.orbTop)
	end
end

function MarkerMixin:SetLook(state)
	local style = self.style
	if style == ns.STYLE_ICON then
		local tint = state == ns.STATE_IN and TINT_IN or state == ns.STATE_CLOSE and TINT_CLOSE or TINT_OUT
		self.Icon:SetDesaturated(state ~= ns.STATE_IN)
		self.Icon:SetVertexColor(tint[1], tint[2], tint[3])
		self.IconBorder:SetDesaturated(state ~= ns.STATE_IN)
		self.IconBorder:SetVertexColor(tint[1], tint[2], tint[3])
	elseif style == ns.STYLE_CROSSHAIR then
		local tint = state == ns.STATE_IN and TINT_IN or state == ns.STATE_CLOSE and TINT_CLOSE or TINT_OUT
		SetAtlasOrHide(self.Cross, state == ns.STATE_IN and "crossIn" or "crossOut")
		self.Cross:SetVertexColor(tint[1], tint[2], tint[3])
	else
		self:ApplyDistanceColor()
	end
	self:SetAlpha(state == ns.STATE_IN and 1 or 0.85)
end

-- Shows the out-of-ammo badge while the shot's weapon has nothing to fire.
function MarkerMixin:UpdateAmmo()
	local Range = ns.Range
	local show = ns.db.ammoWarning and Range.ammo ~= nil
	if show and self.shownAmmoIcon ~= Range.ammoIcon then
		self.shownAmmoIcon = Range.ammoIcon
		self.AmmoIcon:SetTexture(Range.ammoIcon)
	end
	self.AmmoIcon:SetShown(show)
	self.AmmoBorder:SetShown(show and self.hasAmmoBorder)
end

-- state: ns.STATE_* or nil to hide. progress: 0..1 approach progress, or nil. aoe: true when
-- the state is Arcane Explosion range rather than the shot's.
function MarkerMixin:Render(state, progress, aoe)
	local db = ns.db
	aoe = aoe or false
	if aoe ~= self.aoe then
		-- Switching between the shot and Arcane Explosion: new icon, fresh look, and the ring
		-- starts at the new reading instead of gliding over from the other range.
		self.aoe = aoe
		self:UpdateIcon()
		self.state = nil
		self.value = nil
	end
	local near = state == ns.STATE_OUT and progress ~= nil
	local showRing = near and db.approachRing and self.hasRing
	if state == nil or (state ~= ns.STATE_IN and not db.showOutOfRange and not showRing) then
		self:Hide()
		self.state = nil
		self.value = nil
		return
	end

	-- The approach value drives both the ring fill and the distance colours.
	local now = GetTime()
	if near then
		local value = self.value
		if value == nil or not self:IsShown() then
			value = progress -- appearing: start at the reading instead of sweeping up from empty
		else
			local dt = min(0.1, now - (self.renderedAt or now))
			local diff = progress - value
			if abs(diff) <= JUMP + dt * JUMP_SPEED then
				value = progress
			else
				value = value + diff * min(1, dt * GLIDE_RATE)
			end
		end
		self.value = value
	else
		self.value = nil
	end
	self.renderedAt = now

	if state ~= self.state then
		if state == ns.STATE_IN and self.state ~= nil and self:IsShown() then self.Pop:Restart() end
		self.state = state
		self:SetLook(state)
	elseif self.distanceColor then
		self:ApplyDistanceColor()
	end

	if showRing then
		self.Ring:SetRadialProgressBarPercent(self.value)
		self.Ring:Show()
		self.RingBack:Show()
	else
		self.Ring:Hide()
		self.RingBack:Hide()
	end
	self:UpdateAmmo()
	self:Show()
end
