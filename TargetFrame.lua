local _, ns = ...

-- A marker on the default target frame, sitting on the rim of the portrait at about
-- seven o'clock, clear of the raid icon (top) and the quest/rare badge (bottom).
local TargetMarker = {}
ns.TargetMarker = TargetMarker

local SIZE = 20

function TargetMarker:Init()
	if self.marker then return end
	local frame = TargetFrame
	local portrait = frame and frame.TargetFrameContainer and frame.TargetFrameContainer.Portrait
	if not portrait then return end -- default target frame replaced or reshaped; nothing to attach to

	local content = frame.TargetFrameContent
	local parent = content and content.TargetFrameContentContextual or frame
	local marker = ns.Marker.Create(parent, SIZE)
	marker:SetPoint("CENTER", portrait, "BOTTOMLEFT", 8, 8)
	marker:SetFrameLevel(parent:GetFrameLevel() + 5)
	self.marker = marker

	ns.On("PLAYER_TARGET_CHANGED", function() marker:ResetMemo() end)
end

function TargetMarker:Refresh()
	if self.marker then self.marker:ApplySettings() end
end

function TargetMarker:Update()
	local marker = self.marker
	if not marker then return end
	if ns.db.targetFrame and UnitExists("target") and ns.Filter:ShouldShow("target", true, ns.SHOW_TARGET) then
		local state, progress, aoe = ns.Range:Evaluate("target", marker.memo)
		marker:Render(state, progress, aoe)
	else
		marker:Hide()
		marker.state = nil
	end
end
