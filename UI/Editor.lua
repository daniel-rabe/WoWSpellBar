local ADDON, ns = ...

local Editor = {}
ns.Editor = Editor

local WIDTH, HEIGHT = 470, 470
local ROW_HEIGHT = 26
local LIST_HEIGHT = 200

local rows = {}

local function Backdrop(frame, r, g, b, a)
	frame:SetBackdrop({
		bgFile = "Interface\\Buttons\\WHITE8X8",
		edgeFile = "Interface\\Buttons\\WHITE8X8",
		edgeSize = 1,
	})
	frame:SetBackdropColor(r, g, b, a or 1)
	frame:SetBackdropBorderColor(0.29, 0.26, 0.21, 1)
end

local function MakeInput(parent, width)
	local box = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
	box:SetSize(width, 20)
	box:SetAutoFocus(false)
	box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
	return box
end

-- Fields commit when they lose focus, so clicking away, tabbing out or closing
-- the window keeps the edit. Enter just drops focus and lets the same path run,
-- so there is only ever one commit. Escape cancels and restores the stored value.
-- Committing per keystroke is deliberately avoided: typing "1:04" passes through
-- "1", which would save as 1 second and re-sort the list mid-edit.
local function AutoCommit(box, commit)
	box:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)

	box:SetScript("OnEscapePressed", function(self)
		self.cancelled = true
		self:ClearFocus()
	end)

	box:SetScript("OnEditFocusLost", function(self)
		if self.cancelled then
			self.cancelled = nil
			Editor:Error(nil)
			Editor:Refresh()
			return
		end

		local ok, err = commit(self)
		Editor:Error(ok and nil or err)
		-- Refresh restores the stored value into any box that is not focused, so a
		-- rejected edit visibly reverts instead of leaving bad text on screen.
		Editor:Refresh()
	end)
end

function Editor:Error(message)
	if not self.errorText then return end
	if message then
		self.errorText:SetText(message)
		self.errorText:Show()
	else
		self.errorText:Hide()
	end
end

-- Every mutation funnels through here rather than patching rows in place.
function Editor:Refresh()
	if not self.frame or not self.frame:IsShown() then return end

	local rotation = ns.Rotation:Active()
	if not rotation then return end

	self.dropdownText:SetText(rotation.name)
	if not self.nameBox:HasFocus() then self.nameBox:SetText(rotation.name) end
	if not self.tagsBox:HasFocus() then self.tagsBox:SetText(rotation.tags or "") end
	if not self.lengthBox:HasFocus() then self.lengthBox:SetText(ns.FormatTime(rotation.length)) end

	for _, row in ipairs(rows) do row:Hide() end

	for i, cue in ipairs(rotation.cues) do
		local row = rows[i]
		if not row then
			row = self:CreateRow()
			rows[i] = row
		end

		local spell = ns.GetSpell(cue.spell)
		row.cueIndex = i
		row.time:SetText(ns.FormatTime(cue.t))
		row.icon:SetTexture(spell and spell.icon or 134400)
		row.name:SetText(spell and spell.name or ("Unknown spell " .. tostring(cue.spell)))
		row:ClearAllPoints()
		row:SetPoint("TOPLEFT", self.listContent, "TOPLEFT", 0, -(i - 1) * ROW_HEIGHT)
		row:SetPoint("TOPRIGHT", self.listContent, "TOPRIGHT", 0, -(i - 1) * ROW_HEIGHT)
		row:Show()
	end

	self.listContent:SetHeight(math.max(#rotation.cues * ROW_HEIGHT, LIST_HEIGHT))
	self.emptyText:SetShown(#rotation.cues == 0)

	ns.Bar:Refresh()
end

function Editor:CreateRow()
	local row = CreateFrame("Frame", nil, self.listContent, "BackdropTemplate")
	row:SetHeight(ROW_HEIGHT - 3)
	Backdrop(row, 0.07, 0.07, 0.06, 1)

	local time = MakeInput(row, 46)
	time:SetPoint("LEFT", 8, 0)
	AutoCommit(time, function(self)
		return ns.Rotation:SetCueTime(ns.db.active, row.cueIndex, ns.ParseTime(self:GetText()))
	end)
	row.time = time

	local icon = row:CreateTexture(nil, "ARTWORK")
	icon:SetSize(18, 18)
	icon:SetPoint("LEFT", time, "RIGHT", 8, 0)
	icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	row.icon = icon

	local name = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	name:SetPoint("LEFT", icon, "RIGHT", 7, 0)
	name:SetPoint("RIGHT", row, "RIGHT", -26, 0)
	name:SetJustifyH("LEFT")
	name:SetTextColor(0.91, 0.87, 0.79)
	row.name = name

	local remove = CreateFrame("Button", nil, row, "UIPanelCloseButton")
	remove:SetSize(20, 20)
	remove:SetPoint("RIGHT", -2, 0)
	remove:SetScript("OnClick", function()
		ns.Rotation:RemoveCue(ns.db.active, row.cueIndex)
		Editor:Error(nil)
		Editor:Refresh()
	end)

	return row
end

function Editor:AddSpell(spellID)
	local seconds = ns.ParseTime(self.newTimeBox:GetText())
	if not seconds then
		self:Error("enter a time first, like 1:04")
		return
	end

	local ok, err = ns.Rotation:AddCue(ns.db.active, seconds, spellID)
	if not ok then
		self:Error(err)
		return
	end

	self:Error(nil)
	self.newSpellBox:SetText("")
	self:Refresh()
end

function Editor:Build()
	local f = CreateFrame("Frame", "SpellBarEditor", UIParent, "BackdropTemplate")
	f:SetSize(WIDTH, HEIGHT)
	f:SetPoint("CENTER")
	f:SetMovable(true)
	f:EnableMouse(true)
	f:RegisterForDrag("LeftButton")
	f:SetScript("OnDragStart", f.StartMoving)
	f:SetScript("OnDragStop", f.StopMovingOrSizing)
	f:SetClampedToScreen(true)
	Backdrop(f, 0.11, 0.10, 0.09, 0.96)
	f:Hide()
	self.frame = f
	tinsert(UISpecialFrames, "SpellBarEditor")

	local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	title:SetPoint("TOPLEFT", 12, -11)
	title:SetText("SpellBar")
	title:SetTextColor(0.78, 0.66, 0.37)

	local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
	close:SetPoint("TOPRIGHT", -3, -3)
	close:SetScript("OnClick", function() f:Hide() end)

	local dropdown = CreateFrame("Button", nil, f, "BackdropTemplate")
	dropdown:SetSize(WIDTH - 130, 22)
	dropdown:SetPoint("TOPLEFT", 12, -34)
	Backdrop(dropdown, 0.07, 0.07, 0.06, 1)
	dropdown:SetScript("OnClick", function(self) ns.ShowRotationMenu(self) end)

	local dropdownText = dropdown:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	dropdownText:SetPoint("LEFT", 7, 0)
	dropdownText:SetPoint("RIGHT", -18, 0)
	dropdownText:SetJustifyH("LEFT")
	dropdownText:SetTextColor(0.85, 0.81, 0.71)
	self.dropdownText = dropdownText

	local arrow = dropdown:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	arrow:SetPoint("RIGHT", -6, 0)
	arrow:SetText("v")
	arrow:SetTextColor(0.54, 0.51, 0.45)

	local newBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
	newBtn:SetSize(52, 22)
	newBtn:SetPoint("LEFT", dropdown, "RIGHT", 6, 0)
	newBtn:SetText("New")
	newBtn:SetScript("OnClick", function()
		ns.db.active = ns.Rotation:Create()
		Editor:Error(nil)
		Editor:Refresh()
	end)

	local dupBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
	dupBtn:SetSize(24, 22)
	dupBtn:SetPoint("LEFT", newBtn, "RIGHT", 3, 0)
	dupBtn:SetText("+")
	dupBtn:SetScript("OnClick", function()
		ns.db.active = ns.Rotation:Duplicate(ns.db.active) or ns.db.active
		Editor:Error(nil)
		Editor:Refresh()
	end)

	local delBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
	delBtn:SetSize(24, 22)
	delBtn:SetPoint("LEFT", dupBtn, "RIGHT", 3, 0)
	delBtn:SetText("x")
	delBtn:SetScript("OnClick", function()
		local ok, err = ns.Rotation:Delete(ns.db.active)
		Editor:Error(ok and nil or err)
		Editor:Refresh()
	end)

	local nameLabel = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	nameLabel:SetPoint("TOPLEFT", 14, -66)
	nameLabel:SetText("Name")
	nameLabel:SetTextColor(0.54, 0.51, 0.45)

	local nameBox = MakeInput(f, 200)
	nameBox:SetPoint("TOPLEFT", 50, -62)
	AutoCommit(nameBox, function(self)
		return ns.Rotation:SetName(ns.db.active, self:GetText())
	end)
	self.nameBox = nameBox

	local lengthLabel = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	lengthLabel:SetPoint("LEFT", nameBox, "RIGHT", 14, 0)
	lengthLabel:SetText("Length")
	lengthLabel:SetTextColor(0.54, 0.51, 0.45)

	local lengthBox = MakeInput(f, 52)
	lengthBox:SetPoint("LEFT", lengthLabel, "RIGHT", 10, 0)
	AutoCommit(lengthBox, function(self)
		return ns.Rotation:SetLength(ns.db.active, ns.ParseTime(self:GetText()))
	end)
	self.lengthBox = lengthBox

	local tagsLabel = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	tagsLabel:SetPoint("TOPLEFT", 14, -92)
	tagsLabel:SetText("Tags")
	tagsLabel:SetTextColor(0.54, 0.51, 0.45)

	local tagsBox = MakeInput(f, WIDTH - 74)
	tagsBox:SetPoint("TOPLEFT", 50, -88)
	AutoCommit(tagsBox, function(self)
		return ns.Rotation:SetTags(ns.db.active, self:GetText())
	end)
	self.tagsBox = tagsBox

	local listFrame = CreateFrame("Frame", nil, f, "BackdropTemplate")
	listFrame:SetPoint("TOPLEFT", 12, -118)
	listFrame:SetSize(WIDTH - 24, LIST_HEIGHT)
	Backdrop(listFrame, 0.07, 0.07, 0.06, 1)

	local scroll = CreateFrame("ScrollFrame", "SpellBarEditorScroll", listFrame, "UIPanelScrollFrameTemplate")
	scroll:SetPoint("TOPLEFT", 4, -4)
	scroll:SetPoint("BOTTOMRIGHT", -26, 4)

	local content = CreateFrame("Frame", nil, scroll)
	content:SetSize(WIDTH - 56, LIST_HEIGHT)
	scroll:SetScrollChild(content)
	self.listContent = content

	local emptyText = listFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	emptyText:SetPoint("CENTER")
	emptyText:SetText("No cues yet. Set a time, then drag a spell in below.")
	emptyText:SetTextColor(0.44, 0.40, 0.36)
	self.emptyText = emptyText

	local addLabel = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	addLabel:SetPoint("TOPLEFT", listFrame, "BOTTOMLEFT", 2, -12)
	addLabel:SetText("At")
	addLabel:SetTextColor(0.54, 0.51, 0.45)

	local newTimeBox = MakeInput(f, 50)
	newTimeBox:SetPoint("LEFT", addLabel, "RIGHT", 12, 0)
	newTimeBox:SetText("0:00")
	self.newTimeBox = newTimeBox

	local drop = CreateFrame("Frame", nil, f, "BackdropTemplate")
	drop:SetPoint("LEFT", newTimeBox, "RIGHT", 12, 0)
	drop:SetSize(150, 24)
	Backdrop(drop, 0.09, 0.09, 0.08, 1)
	drop:SetBackdropBorderColor(0.42, 0.38, 0.30, 1)
	drop:EnableMouse(true)

	local dropText = drop:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	dropText:SetPoint("CENTER")
	dropText:SetText("drag a spell here")
	dropText:SetTextColor(0.44, 0.40, 0.36)

	local function ConsumeCursor()
		local spellID, raw, kind = ns.ReadCursorSpell()
		if kind ~= "spell" then return end
		ClearCursor()

		if spellID then
			Editor:AddSpell(spellID)
		else
			-- Surface the raw tuple so an unfamiliar client signature is reportable
			-- rather than just failing silently.
			Editor:Error("could not read that spell off the cursor: " .. raw)
		end
	end
	drop:SetScript("OnReceiveDrag", ConsumeCursor)
	drop:SetScript("OnMouseUp", ConsumeCursor)

	local newSpellBox = MakeInput(f, 150)
	newSpellBox:SetPoint("LEFT", drop, "RIGHT", 14, 0)
	newSpellBox:SetScript("OnEnterPressed", function(self)
		local text = (self:GetText() or ""):gsub("^%s+", ""):gsub("%s+$", "")
		if text == "" then
			Editor:Error("type a spell name or ID")
			return
		end
		Editor:AddSpell(tonumber(text) or text)
		self:ClearFocus()
	end)
	self.newSpellBox = newSpellBox

	local spellHint = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	spellHint:SetPoint("TOPLEFT", newSpellBox, "BOTTOMLEFT", -4, -2)
	spellHint:SetText("or type a name / ID, then Enter")
	spellHint:SetTextColor(0.38, 0.36, 0.32)

	local errorText = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	errorText:SetPoint("TOPLEFT", addLabel, "BOTTOMLEFT", 0, -22)
	errorText:SetPoint("RIGHT", f, "RIGHT", -12, 0)
	errorText:SetJustifyH("LEFT")
	errorText:SetTextColor(0.89, 0.29, 0.29)
	errorText:Hide()
	self.errorText = errorText

	local exportBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
	exportBtn:SetSize(80, 22)
	exportBtn:SetPoint("BOTTOMLEFT", 12, 12)
	exportBtn:SetText("Export")
	exportBtn:SetScript("OnClick", function()
		Editor:ShowShare("export", ns.Share:Export(ns.db.active))
	end)

	local importBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
	importBtn:SetSize(80, 22)
	importBtn:SetPoint("LEFT", exportBtn, "RIGHT", 6, 0)
	importBtn:SetText("Import")
	importBtn:SetScript("OnClick", function() Editor:ShowShare("import") end)

	local previewBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
	previewBtn:SetSize(90, 22)
	previewBtn:SetPoint("BOTTOMRIGHT", -12, 12)
	previewBtn:SetText("Show bar")
	previewBtn:SetScript("OnClick", function() ns.Bar:Toggle() end)

	local runBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
	runBtn:SetSize(70, 22)
	runBtn:SetPoint("RIGHT", previewBtn, "LEFT", -6, 0)
	runBtn:SetText("Start")
	runBtn:SetScript("OnClick", function() ns.Timer:Toggle() end)
end

function Editor:ShowShare(mode, text)
	if not self.shareFrame then
		local s = CreateFrame("Frame", "SpellBarShare", UIParent, "BackdropTemplate")
		s:SetSize(420, 190)
		s:SetPoint("CENTER", 0, 60)
		s:SetFrameStrata("DIALOG")
		s:SetMovable(true)
		s:EnableMouse(true)
		s:RegisterForDrag("LeftButton")
		s:SetScript("OnDragStart", s.StartMoving)
		s:SetScript("OnDragStop", s.StopMovingOrSizing)
		Backdrop(s, 0.11, 0.10, 0.09, 0.98)
		tinsert(UISpecialFrames, "SpellBarShare")

		local heading = s:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
		heading:SetPoint("TOPLEFT", 12, -11)
		heading:SetTextColor(0.78, 0.66, 0.37)
		s.heading = heading

		local close = CreateFrame("Button", nil, s, "UIPanelCloseButton")
		close:SetPoint("TOPRIGHT", -3, -3)
		close:SetScript("OnClick", function() s:Hide() end)

		local box = CreateFrame("EditBox", nil, s, "BackdropTemplate")
		box:SetPoint("TOPLEFT", 12, -34)
		box:SetPoint("BOTTOMRIGHT", -12, 44)
		box:SetMultiLine(true)
		box:SetAutoFocus(false)
		box:SetFontObject(ChatFontNormal)
		box:SetTextInsets(6, 6, 5, 5)
		Backdrop(box, 0.07, 0.07, 0.06, 1)
		box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
		s.box = box

		local status = s:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		status:SetPoint("BOTTOMLEFT", 12, 16)
		status:SetPoint("RIGHT", s, "RIGHT", -110, 0)
		status:SetJustifyH("LEFT")
		s.status = status

		local action = CreateFrame("Button", nil, s, "UIPanelButtonTemplate")
		action:SetSize(90, 22)
		action:SetPoint("BOTTOMRIGHT", -12, 12)
		s.action = action

		self.shareFrame = s
	end

	local s = self.shareFrame
	s.status:SetText("")

	if mode == "export" then
		s.heading:SetText("Export - copy this string")
		s.box:SetText(text or "")
		s.action:SetText("Close")
		s.action:SetScript("OnClick", function() s:Hide() end)
		s:Show()
		s.box:SetFocus()
		s.box:HighlightText()
	else
		s.heading:SetText("Import - paste a string")
		s.box:SetText("")
		s.action:SetText("Import")
		s.action:SetScript("OnClick", function()
			local ok, result = ns.Share:Import(s.box:GetText())
			if ok then
				ns.db.active = result
				s.status:SetTextColor(0.37, 0.79, 0.65)
				s.status:SetText("imported as a new rotation")
				Editor:Refresh()
			else
				s.status:SetTextColor(0.89, 0.29, 0.29)
				s.status:SetText(result)
			end
		end)
		s:Show()
		s.box:SetFocus()
	end
end

function Editor:Toggle()
	if not self.frame then self:Build() end

	if self.frame:IsShown() then
		self.frame:Hide()
	else
		self.frame:Show()
		self:Error(nil)
		self:Refresh()
	end
end
