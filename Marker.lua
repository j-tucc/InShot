local _, ns = ...

-- The marker widget shared by nameplates and the target frame: a small badge in Blizzard art,
-- plus an optional radial ring that fills as you close the last few yards to shot range.
local Marker = {}
ns.Marker = Marker

local BASE_SIZE = 16
local RING_SCALE = 1.9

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

-- Colours. Out of range uses the same red the action bars use.
local COLOR_IN = { 1, 1, 1 }
local COLOR_OUT = { 0.85, 0.15, 0.15 }
local COLOR_CLOSE = { 1, 0.55, 0.1 }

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

	-- Shot icon style.
	f.Icon = f:CreateTexture(nil, "ARTWORK")
	f.Icon:SetAllPoints()
	local maskName = Atlas("iconMask")
	if maskName then
		f.IconMask = f:CreateMaskTexture()
		f.IconMask:SetAtlas(maskName)
		f.IconMask:SetAllPoints(f.Icon)
		f.Icon:AddMaskTexture(f.IconMask)
	end
	f.IconBorder = f:CreateTexture(nil, "OVERLAY")
	f.IconBorder:SetPoint("CENTER")
	f.hasIconBorder = SetAtlasOrHide(f.IconBorder, "iconBorder")

	-- Crosshair style.
	f.Cross = f:CreateTexture(nil, "ARTWORK")
	f.Cross:SetPoint("CENTER")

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
	self:SetScale(db and db.scale or 1)
	self.style = db and db.style or ns.STYLE_ICON

	local ringSize = size * RING_SCALE
	self.RingBack:SetSize(ringSize, ringSize)
	self.Ring:SetSize(ringSize, ringSize)

	local isIcon = self.style == ns.STYLE_ICON
	self.Icon:SetShown(isIcon)
	self.IconBorder:SetShown(isIcon and self.hasIconBorder)
	self.Cross:SetShown(not isIcon)
	if isIcon then
		self.Icon:SetTexture(ns.Range.icon or 136243) -- question mark until the shot is known
		self.IconBorder:SetSize(size * 1.45, size * 1.45)
	else
		self.Cross:SetSize(size * 1.5, size * 1.5)
	end
	self.state = nil -- force the next Render to restyle
end

function MarkerMixin:ResetMemo()
	wipe(self.memo)
	self.state = nil
end

function MarkerMixin:SetLook(state)
	local color = state == ns.STATE_IN and COLOR_IN or state == ns.STATE_CLOSE and COLOR_CLOSE or COLOR_OUT
	if self.style == ns.STYLE_ICON then
		self.Icon:SetDesaturated(state ~= ns.STATE_IN)
		self.Icon:SetVertexColor(color[1], color[2], color[3])
		self.IconBorder:SetDesaturated(state ~= ns.STATE_IN)
		self.IconBorder:SetVertexColor(color[1], color[2], color[3])
	else
		SetAtlasOrHide(self.Cross, state == ns.STATE_IN and "crossIn" or "crossOut")
		self.Cross:SetVertexColor(color[1], color[2], color[3])
	end
	self:SetAlpha(state == ns.STATE_IN and 1 or 0.85)
end

-- state: ns.STATE_* or nil to hide. progress: 0..1 approach progress, or nil.
function MarkerMixin:Render(state, progress)
	local db = ns.db
	local showRing = state == ns.STATE_OUT and progress ~= nil and db.approachRing and self.hasRing
	if state == nil or (state ~= ns.STATE_IN and not db.showOutOfRange and not showRing) then
		self:Hide()
		self.state = nil
		return
	end

	if state ~= self.state then
		if state == ns.STATE_IN and self.state ~= nil and self:IsShown() then self.Pop:Restart() end
		self:SetLook(state)
		self.state = state
	end

	if showRing then
		self.Ring:SetRadialProgressBarPercent(progress)
		self.Ring:Show()
		self.RingBack:Show()
	else
		self.Ring:Hide()
		self.RingBack:Hide()
	end
	self:Show()
end
