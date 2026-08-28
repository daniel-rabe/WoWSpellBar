local ADDON, ns = ...

local Minimap = {}
ns.Minimap = Minimap

-- LibDBIcon would do this, but the addon ships no libraries, and a single
-- button parented to the minimap is a small amount of maths.

-- Where the ring of buttons sits varies with the minimap skin in use, so this
-- is a saved setting rather than a constant. 100 matches the default retail
-- minimap ring; /sb minimap <number> tunes it.
local DEFAULT_RADIUS = 105
local ICON = "Interface\\Icons\\INV_Misc_PocketWatch_01"

local atan2 = math.atan2 or math.atan

local function Position(button)
	local angle = math.rad(ns.db.minimap.angle or 200)
	local radius = ns.db.minimap.radius or DEFAULT_RADIUS
	button:ClearAllPoints()
	button:SetPoint("CENTER", _G.Minimap, "CENTER", math.cos(angle) * radius, math.sin(angle) * radius)
end

-- Follows the cursor around the minimap edge rather than moving freely, so the
-- button can never end up somewhere it cannot be grabbed again.
local function OnDragUpdate(button)
	local mx, my = _G.Minimap:GetCenter()
	local scale = _G.Minimap:GetEffectiveScale()
	local px, py = GetCursorPosition()
	px, py = px / scale, py / scale

	ns.db.minimap.angle = math.deg(atan2(py - my, px - mx))
	Position(button)
end

function Minimap:Init()
	if self.button then return end

	local button = CreateFrame("Button", "SpellBarMinimapButton", _G.Minimap)
	button:SetSize(31, 31)
	button:SetFrameStrata("MEDIUM")
	button:SetFrameLevel(8)
	button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	button:RegisterForDrag("LeftButton")
	button:SetMovable(true)
	self.button = button

	local icon = button:CreateTexture(nil, "BACKGROUND")
	icon:SetSize(20, 20)
	icon:SetPoint("CENTER", -1, 1)
	icon:SetTexture(ICON)
	icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

	local border = button:CreateTexture(nil, "OVERLAY")
	border:SetSize(53, 53)
	border:SetPoint("TOPLEFT")
	border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")

	button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

	button:SetScript("OnDragStart", function(self)
		self:SetScript("OnUpdate", OnDragUpdate)
	end)
	button:SetScript("OnDragStop", function(self)
		self:SetScript("OnUpdate", nil)
	end)

	button:SetScript("OnClick", function(_, mouseButton)
		if mouseButton == "RightButton" then
			ns.Editor:Toggle()
		else
			ns.Bar:Toggle()
		end
	end)

	button:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_LEFT")
		GameTooltip:AddLine("SpellBar")
		local rotation = ns.Rotation:Active()
		if rotation then
			GameTooltip:AddLine(rotation.name, 0.78, 0.66, 0.37)
		end
		GameTooltip:AddLine(" ")
		GameTooltip:AddLine("Left click: show or hide the bar", 1, 1, 1)
		GameTooltip:AddLine("Right click: open the editor", 1, 1, 1)
		GameTooltip:AddLine("Drag: move this button", 0.6, 0.6, 0.6)
		GameTooltip:Show()
	end)
	button:SetScript("OnLeave", function() GameTooltip:Hide() end)

	Position(button)
	self:SetShown(not ns.db.minimap.hide)
end

function Minimap:SetShown(shown)
	if not self.button then return end
	ns.db.minimap.hide = not shown
	self.button:SetShown(shown)
end

function Minimap:SetRadius(radius)
	radius = tonumber(radius)
	if not radius or radius < 40 or radius > 200 then
		ns.Print("minimap radius must be between 40 and 200")
		return
	end

	ns.db.minimap.radius = radius
	if self.button then Position(self.button) end
	ns.Print("minimap radius set to %d", radius)
end

function Minimap:Toggle()
	self:SetShown(ns.db.minimap.hide and true or false)
	ns.Print(ns.db.minimap.hide and "minimap button hidden — /sb minimap shows it again"
		or "minimap button shown")
end
