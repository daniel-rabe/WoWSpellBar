local ADDON, ns = ...

local Bar = {}
ns.Bar = Bar

local WIDTH = 520
local TRACK_WIDTH = WIDTH - 24
local TRACK_HEIGHT = 14
local ICON_SIZE = 32
-- Every element below the header is anchored top-down off the one above it, so
-- nothing can land on top of anything else the way a bottom-anchored row can.
local ROW_HEIGHT = 27
local UPCOMING = 2
local HEIGHT = 186
-- Seconds before a cue that the icon starts flashing and the countdown reddens.
local WARN_AT = 5
local FLASH_AT = 3
-- Readiness is a cooldown query per upcoming cue; it does not need tick rate.
local READINESS_INTERVAL = 0.25

local COLOR_FILL = { 0.23, 0.37, 0.34 }
local COLOR_HEAD = { 0.94, 0.75, 0.42 }
local COLOR_TEXT = { 0.91, 0.87, 0.79 }
local COLOR_MUTED = { 0.54, 0.51, 0.45 }
local COLOR_WARN = { 0.89, 0.29, 0.29 }
local COLOR_LATE = { 0.94, 0.62, 0.16 }

local icons = {}
local lastReadinessCheck = 0
local previewMode = false

local function Backdrop(frame, r, g, b, a)
	frame:SetBackdrop({
		bgFile = "Interface\\Buttons\\WHITE8X8",
		edgeFile = "Interface\\Buttons\\WHITE8X8",
		edgeSize = 1,
	})
	frame:SetBackdropColor(r, g, b, a or 1)
	frame:SetBackdropBorderColor(0.29, 0.26, 0.21, 1)
end

-- One row of the upcoming list. The first row is the spell you act on next, so
-- it gets the larger type; later rows are context and stay quieter.
local function CreateUpcomingRow(parent, index)
	local row = CreateFrame("Frame", nil, parent)
	row:SetHeight(ROW_HEIGHT)
	row:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -(index - 1) * ROW_HEIGHT - 2)
	row:SetPoint("TOPRIGHT", parent, "TOPRIGHT", 0, -(index - 1) * ROW_HEIGHT - 2)

	local primary = index == 1

	row.icon = row:CreateTexture(nil, "ARTWORK")
	row.icon:SetSize(primary and 22 or 18, primary and 22 or 18)
	row.icon:SetPoint("LEFT", 6, 0)
	row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

	row.name = row:CreateFontString(nil, "OVERLAY", primary and "GameFontNormalSmall" or "GameFontHighlightSmall")
	row.name:SetPoint("LEFT", row.icon, "RIGHT", 7, 0)
	row.name:SetJustifyH("LEFT")
	row.name:SetWordWrap(false)

	row.time = row:CreateFontString(nil, "OVERLAY", primary and "GameFontNormalLarge" or "GameFontNormalSmall")
	row.time:SetPoint("RIGHT", -8, 0)

	row.warn = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	row.warn:SetPoint("RIGHT", row.time, "LEFT", -10, 0)
	row.warn:SetTextColor(unpack(COLOR_LATE))
	row.warn:Hide()

	-- The name gets whatever horizontal room the countdown and warning leave.
	row.name:SetPoint("RIGHT", row.warn, "LEFT", -8, 0)

	if index > 1 then
		local divider = row:CreateTexture(nil, "ARTWORK")
		divider:SetHeight(1)
		divider:SetPoint("TOPLEFT", 6, 0)
		divider:SetPoint("TOPRIGHT", -6, 0)
		divider:SetColorTexture(0.20, 0.19, 0.16, 1)
	end

	return row
end

function Bar:Init()
	if self.frame then return end

	local db = ns.db.bar

	local f = CreateFrame("Frame", "SpellBarFrame", UIParent, "BackdropTemplate")
	f:SetSize(WIDTH, HEIGHT)
	f:SetPoint(db.point or "CENTER", UIParent, db.relPoint or "CENTER", db.x or 0, db.y or -180)
	f:SetScale(db.scale or 1)
	f:SetClampedToScreen(true)
	f:SetMovable(true)
	f:EnableMouse(true)
	f:RegisterForDrag("LeftButton")
	f:SetScript("OnDragStart", function(self)
		if not ns.db.bar.locked then self:StartMoving() end
	end)
	f:SetScript("OnDragStop", function(self)
		self:StopMovingOrSizing()
		local point, _, relPoint, x, y = self:GetPoint()
		ns.db.bar.point, ns.db.bar.relPoint, ns.db.bar.x, ns.db.bar.y = point, relPoint, x, y
	end)
	Backdrop(f, 0.11, 0.10, 0.09, 0.92)
	f:Hide()
	self.frame = f

	local picker = CreateFrame("Button", nil, f, "BackdropTemplate")
	picker:SetSize(200, 20)
	picker:SetPoint("TOPLEFT", 10, -7)
	Backdrop(picker, 0.07, 0.07, 0.06, 1)
	picker:SetScript("OnClick", function(self) ns.ShowRotationMenu(self) end)
	self.picker = picker

	local title = picker:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	title:SetPoint("LEFT", 7, 0)
	title:SetPoint("RIGHT", -16, 0)
	title:SetJustifyH("LEFT")
	title:SetWordWrap(false)
	title:SetTextColor(0.78, 0.66, 0.37)
	self.title = title

	local pickerArrow = picker:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	pickerArrow:SetPoint("RIGHT", -6, 0)
	pickerArrow:SetText("v")
	pickerArrow:SetTextColor(0.54, 0.51, 0.45)

	local clock = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	clock:SetPoint("LEFT", picker, "RIGHT", 8, 0)
	clock:SetTextColor(unpack(COLOR_MUTED))
	self.clock = clock

	local closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
	closeBtn:SetPoint("TOPRIGHT", -3, -3)
	closeBtn:SetScript("OnClick", function() Bar:Close() end)
	self.closeBtn = closeBtn

	local startBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
	startBtn:SetSize(64, 20)
	startBtn:SetPoint("TOPRIGHT", -34, -7)
	startBtn:SetText("Start")
	startBtn:SetScript("OnClick", function() ns.Timer:Toggle() end)
	self.startBtn = startBtn

	local auto = CreateFrame("CheckButton", nil, f, "UICheckButtonTemplate")
	auto:SetSize(20, 20)
	auto:SetPoint("RIGHT", startBtn, "LEFT", -60, 0)
	auto.text = auto:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	auto.text:SetPoint("LEFT", auto, "RIGHT", 1, 0)
	auto.text:SetText("in combat")
	auto.text:SetTextColor(unpack(COLOR_MUTED))
	auto:SetScript("OnClick", function(self) ns.Timer:SetArmed(self:GetChecked()) end)
	self.auto = auto

	-- The bar is what the player actually looks at, so the editor is reachable
	-- from here rather than only through a slash command.
	local editBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
	editBtn:SetSize(52, 20)
	editBtn:SetPoint("RIGHT", auto, "LEFT", -8, 0)
	editBtn:SetText("Edit")
	editBtn:SetScript("OnClick", function() ns.Editor:Toggle() end)
	self.editBtn = editBtn

	local iconHolder = CreateFrame("Frame", nil, f)
	iconHolder:SetPoint("TOPLEFT", 12, -30)
	iconHolder:SetSize(TRACK_WIDTH, 46)
	self.iconHolder = iconHolder

	local track = CreateFrame("Frame", nil, f, "BackdropTemplate")
	track:SetSize(TRACK_WIDTH, TRACK_HEIGHT)
	track:SetPoint("TOPLEFT", iconHolder, "BOTTOMLEFT", 0, -8)
	Backdrop(track, 0.07, 0.07, 0.06, 1)
	self.track = track

	local fill = track:CreateTexture(nil, "ARTWORK")
	fill:SetPoint("TOPLEFT", 1, -1)
	fill:SetPoint("BOTTOMLEFT", 1, 1)
	fill:SetWidth(1)
	fill:SetColorTexture(unpack(COLOR_FILL))
	self.fill = fill

	local head = track:CreateTexture(nil, "OVERLAY")
	head:SetSize(2, TRACK_HEIGHT + 6)
	head:SetPoint("CENTER", track, "LEFT", 0, 0)
	head:SetColorTexture(unpack(COLOR_HEAD))
	self.head = head

	self.axis = {}
	for i = 0, 4 do
		local label = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		label:SetTextColor(0.44, 0.40, 0.36)
		if i == 0 then
			label:SetPoint("TOPLEFT", track, "BOTTOMLEFT", 0, -3)
		elseif i == 4 then
			label:SetPoint("TOPRIGHT", track, "BOTTOMRIGHT", 0, -3)
		else
			label:SetPoint("TOP", track, "BOTTOMLEFT", TRACK_WIDTH * i / 4, -3)
		end
		self.axis[i] = label
	end

	local upcoming = CreateFrame("Frame", nil, f, "BackdropTemplate")
	upcoming:SetPoint("TOPLEFT", track, "BOTTOMLEFT", 0, -20)
	upcoming:SetPoint("TOPRIGHT", track, "BOTTOMRIGHT", 0, -20)
	upcoming:SetHeight(ROW_HEIGHT * UPCOMING + 4)
	Backdrop(upcoming, 0.07, 0.07, 0.06, 1)
	self.upcoming = upcoming

	self.rows = {}
	for i = 1, UPCOMING do
		self.rows[i] = CreateUpcomingRow(upcoming, i)
	end

	auto:SetChecked(ns.db.autoStart)
	self:Layout(ns.Rotation:Active())
end

local function AcquireIcon(index, parent)
	local icon = icons[index]
	if icon then return icon end

	icon = CreateFrame("Frame", nil, parent)
	icon:SetSize(ICON_SIZE, ICON_SIZE)

	icon.tex = icon:CreateTexture(nil, "ARTWORK")
	icon.tex:SetAllPoints()
	icon.tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)

	icon.border = icon:CreateTexture(nil, "OVERLAY")
	icon.border:SetPoint("TOPLEFT", -1, 1)
	icon.border:SetPoint("BOTTOMRIGHT", 1, -1)
	icon.border:SetColorTexture(0, 0, 0, 0)

	icon.label = icon:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	icon.label:SetPoint("BOTTOM", icon, "TOP", 0, 2)
	icon.label:SetTextColor(unpack(COLOR_MUTED))

	icon.flash = icon:CreateAnimationGroup()
	icon.flash:SetLooping("BOUNCE")
	local alpha = icon.flash:CreateAnimation("Alpha")
	alpha:SetFromAlpha(1)
	alpha:SetToAlpha(0.25)
	alpha:SetDuration(0.35)

	icons[index] = icon
	return icon
end

-- Rebuilds icon placement. Only called when the rotation changes, never per tick.
function Bar:Layout(rotation)
	if not self.frame then return end

	for _, icon in pairs(icons) do
		icon.flash:Stop()
		icon:SetAlpha(1)
		icon:Hide()
	end

	if not rotation then
		self.title:SetText("")
		return
	end

	self.title:SetText(rotation.name)
	for i = 0, 4 do
		self.axis[i]:SetText(ns.FormatTime(rotation.length * i / 4))
	end

	for i, cue in ipairs(rotation.cues) do
		local spell = ns.GetSpell(cue.spell)
		local icon = AcquireIcon(i, self.iconHolder)
		local x = TRACK_WIDTH * (cue.t / rotation.length)
		-- Keep icons at either end from hanging off the edge of the track.
		x = math.min(math.max(x, ICON_SIZE / 2), TRACK_WIDTH - ICON_SIZE / 2)

		icon:ClearAllPoints()
		icon:SetPoint("BOTTOM", self.iconHolder, "BOTTOMLEFT", x, 0)
		icon.tex:SetTexture(spell and spell.icon or 134400)
		icon.tex:SetDesaturated(false)
		icon.border:SetColorTexture(0, 0, 0, 0)
		icon.label:SetText(ns.FormatTime(cue.t))
		icon.label:SetTextColor(unpack(COLOR_MUTED))
		icon:SetAlpha(1)
		icon:Show()
	end

	self.fill:SetWidth(1)
	self.head:SetPoint("CENTER", self.track, "LEFT", 0, 0)
	self.clock:SetText(ns.FormatTime(0))
	self:UpdateUpcoming(0, rotation, 1)
end

function Bar:OnStart(rotation)
	previewMode = false
	self:Layout(rotation)
	self.startBtn:SetText("Stop")
	self.frame:Show()
end

function Bar:OnStop(reason)
	self.startBtn:SetText("Start")
	for _, icon in pairs(icons) do
		icon.flash:Stop()
		icon:SetAlpha(1)
	end

	-- A deliberate Stop leaves the bar up, reset to its pre-pull state, so the
	-- plan is still readable and Start picks it straight back up.
	if reason == "manual" then
		previewMode = true
		self:Layout(ns.Rotation:Active())
		return
	end

	if not previewMode then
		self.frame:Hide()
	end
end

-- Shows or hides the bar outside of a run. A run started while it is hidden
-- shows it anyway; this only controls whether it stays up when idle.
-- The X ends any run as well as hiding the frame. A timeline still counting
-- down off screen would keep firing alerts nobody can see.
function Bar:Close()
	previewMode = false
	if ns.Timer.running then ns.Timer:Stop("closed") end
	self.frame:Hide()
	ns.Print("bar hidden — /sb brings it back")
end

function Bar:Toggle()
	if previewMode then
		previewMode = false
		if not ns.Timer.running then self.frame:Hide() end
		return
	end

	previewMode = true
	self:Layout(ns.Rotation:Active())
	self.frame:Show()
end

function Bar:OnCueDue(index, cue)
	local icon = icons[index]
	if not icon then return end
	icon.flash:Stop()
	icon:SetAlpha(0.35)
	icon.tex:SetDesaturated(true)
	icon.border:SetColorTexture(0, 0, 0, 0)
end

function Bar:OnTick(t, rotation, nextIndex)
	local pct = math.min(t / rotation.length, 1)

	self.clock:SetText(ns.FormatTime(t))
	self.fill:SetWidth(math.max(1, TRACK_WIDTH * pct - 2))
	self.head:SetPoint("CENTER", self.track, "LEFT", TRACK_WIDTH * pct, 0)

	for i = nextIndex, #rotation.cues do
		local cue, icon = rotation.cues[i], icons[i]
		if not icon then break end
		local remaining = cue.t - t
		if remaining <= FLASH_AT and not icon.flash:IsPlaying() then
			icon.flash:Play()
		elseif remaining > FLASH_AT and icon.flash:IsPlaying() then
			icon.flash:Stop()
			icon:SetAlpha(1)
		end
		local c = remaining <= WARN_AT and COLOR_WARN or COLOR_MUTED
		icon.label:SetTextColor(c[1], c[2], c[3])
	end

	self:UpdateUpcoming(t, rotation, nextIndex)
end

local function ClearRow(row, message)
	row.icon:SetTexture(nil)
	row.name:SetText(message or "")
	row.name:SetTextColor(unpack(COLOR_MUTED))
	row.time:SetText("")
	row.warn:Hide()
	row:SetAlpha(1)
end

-- Fills the two upcoming rows. Row 1 is the cue you act on next; row 2 is the
-- one after it, so you can see a tight pair coming before it arrives.
function Bar:UpdateUpcoming(t, rotation, nextIndex)
	if not rotation then
		for _, row in ipairs(self.rows) do ClearRow(row) end
		return
	end

	local checkReadiness = false
	local now = GetTime()
	if now - lastReadinessCheck >= READINESS_INTERVAL then
		lastReadinessCheck = now
		checkReadiness = true
	end

	for offset = 1, UPCOMING do
		local row = self.rows[offset]
		local cueIndex = nextIndex + offset - 1
		local cue = rotation.cues[cueIndex]

		if not cue then
			if offset == 1 then
				ClearRow(row, #rotation.cues > 0 and "All cues used" or "No cues in this rotation")
			else
				ClearRow(row)
			end
		else
			local spell = ns.GetSpell(cue.spell)
			local remaining = cue.t - t

			row:SetAlpha(offset == 1 and 1 or 0.72)
			row.icon:SetTexture(spell and spell.icon or 134400)
			row.name:SetText(spell and spell.name or ("spell " .. tostring(cue.spell)))
			row.name:SetTextColor(unpack(offset == 1 and COLOR_TEXT or COLOR_MUTED))
			row.time:SetText(("in %ds"):format(math.max(math.ceil(remaining), 0)))

			local c = remaining <= WARN_AT and COLOR_WARN or COLOR_HEAD
			row.time:SetTextColor(c[1], c[2], c[3])

			if checkReadiness then
				self:UpdateReadiness(row, cue, cueIndex)
			end
		end
	end
end

-- Warns when a queued spell's own cooldown runs past its cue time, so the
-- player can re-plan instead of arriving at the cue with a dark button.
function Bar:UpdateReadiness(row, cue, cueIndex)
	local status, lateBy = ns.Timer:CueReadiness(cue, ns.Timer:CueAbsoluteTime(cue))
	local icon = icons[cueIndex]

	if status == "late" then
		row.warn:SetText(("on cooldown, ready %ds late"):format(math.ceil(lateBy)))
		row.warn:Show()
		if icon then icon.border:SetColorTexture(COLOR_LATE[1], COLOR_LATE[2], COLOR_LATE[3], 1) end
	else
		row.warn:Hide()
		if icon then icon.border:SetColorTexture(0, 0, 0, 0) end
	end
end

function Bar:Refresh()
	if not self.frame then return end
	self.auto:SetChecked(ns.db.autoStart)
	if not ns.Timer.running then
		self:Layout(ns.Rotation:Active())
	end
end
