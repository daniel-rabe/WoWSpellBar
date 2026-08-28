local ADDON, ns = ...

ns.name = ADDON

local defaults = {
	version = 1,
	rotations = {},
	active = 1,
	autoStart = false,
	minimap = { angle = 200, radius = 105, hide = false },
	bar = { point = "CENTER", relPoint = "CENTER", x = 0, y = -180, locked = false, scale = 1 },
}

local function CopyDefaults(src, dst)
	for k, v in pairs(src) do
		if type(v) == "table" then
			if type(dst[k]) ~= "table" then dst[k] = {} end
			CopyDefaults(v, dst[k])
		elseif dst[k] == nil then
			dst[k] = v
		end
	end
end

function ns.Print(fmt, ...)
	local msg = select("#", ...) > 0 and fmt:format(...) or fmt
	DEFAULT_CHAT_FRAME:AddMessage("|cff8ac6ffSpellBar|r: " .. msg)
end

-- Formats seconds as m:ss. Negative values clamp to 0.
function ns.FormatTime(seconds)
	if not seconds or seconds < 0 then seconds = 0 end
	return ("%d:%02d"):format(math.floor(seconds / 60), math.floor(seconds % 60))
end

-- Accepts "90", "1:30" or "1:3" and returns seconds. nil when unparseable.
function ns.ParseTime(text)
	text = (text or ""):gsub("%s+", "")
	if text == "" then return nil end

	local minutes, seconds = text:match("^(%d+):(%d%d?)$")
	if minutes then return tonumber(minutes) * 60 + tonumber(seconds) end

	return tonumber(text)
end

local spellCache = {}

-- Resolves a spell ID or name to { id, name, icon }. Returns nil while the
-- client is still streaming spell data in, so callers must re-resolve lazily
-- rather than caching the miss.
function ns.GetSpell(idOrName)
	if not idOrName then return nil end
	local cached = spellCache[idOrName]
	if cached then return cached end

	local info = C_Spell.GetSpellInfo(idOrName)
	if not info or not info.name then return nil end

	local entry = {
		id = info.spellID or tonumber(idOrName),
		name = info.name,
		icon = info.iconID or C_Spell.GetSpellTexture(info.spellID or idOrName) or 134400,
	}
	spellCache[idOrName] = entry
	if entry.id then spellCache[entry.id] = entry end
	return entry
end

-- GetCursorInfo has changed shape across expansions. Modern retail returns
-- "spell", spellIndex, spellBank, spellID, but older signatures stop at a
-- string book type, so never trust a fixed position: take the first return
-- that is a number AND resolves to a real spell. Also returns the raw tuple
-- as text, plus the cursor kind, so a failed drag can report what the client
-- actually handed over.
function ns.ReadCursorSpell()
	local kind, a, b, c = GetCursorInfo()
	local raw = ("%s, %s, %s, %s"):format(tostring(kind), tostring(a), tostring(b), tostring(c))

	if kind ~= "spell" then return nil, raw, kind end

	if type(c) == "number" and ns.GetSpell(c) then return c, raw, kind end

	if C_SpellBook and C_SpellBook.GetSpellBookItemInfo and type(a) == "number" then
		local ok, info = pcall(C_SpellBook.GetSpellBookItemInfo, a, b)
		if ok and type(info) == "table" and info.spellID then return info.spellID, raw, kind end
	end

	if type(a) == "number" and ns.GetSpell(a) then return a, raw, kind end

	return nil, raw, kind
end

-- Both the bar and the editor open the same picker, so the list, the tag
-- suffix and the checked state stay identical between them.
function ns.ShowRotationMenu(owner)
	if not MenuUtil then
		ns.Print("this client has no MenuUtil, so the rotation picker is unavailable")
		return
	end

	MenuUtil.CreateContextMenu(owner, function(_, root)
		for i, rotation in ipairs(ns.db.rotations) do
			local label = rotation.name
			if rotation.tags and rotation.tags ~= "" then
				label = label .. "  |cff8a8172" .. rotation.tags .. "|r"
			end

			if root.CreateRadio then
				root:CreateRadio(label, function() return ns.db.active == i end, function()
					ns.SelectRotation(i)
				end)
			else
				root:CreateButton(label, function() ns.SelectRotation(i) end)
			end
		end
	end)
end

-- Switching rotations mid-run would leave the playhead on a timeline that no
-- longer matches, so stop first. "manual" keeps the bar on screen.
function ns.SelectRotation(index)
	if not ns.db.rotations[index] then return end
	ns.db.active = index

	if ns.Timer.running then ns.Timer:Stop("manual") end

	ns.Editor:Error(nil)
	ns.Editor:Refresh()
	ns.Bar:Refresh()
end

local eventFrame = CreateFrame("Frame")
eventFrame:RegisterEvent("ADDON_LOADED")
eventFrame:SetScript("OnEvent", function(self, event, arg1)
	if event == "ADDON_LOADED" and arg1 == ADDON then
		SpellBarDB = SpellBarDB or {}
		CopyDefaults(defaults, SpellBarDB)
		ns.db = SpellBarDB

		if #ns.db.rotations == 0 then
			ns.Rotation:Create("New rotation")
		end
		ns.db.active = math.min(math.max(ns.db.active or 1, 1), #ns.db.rotations)

		ns.Timer:Init()
		ns.Bar:Init()
		ns.Minimap:Init()
		self:UnregisterEvent("ADDON_LOADED")
	end
end)

SLASH_SPELLBAR1 = "/spellbar"
SLASH_SPELLBAR2 = "/sb"
SlashCmdList.SPELLBAR = function(msg)
	msg = (msg or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")

	if msg == "start" then
		ns.Timer:Start(ns.db.active, true)
	elseif msg == "stop" then
		ns.Timer:Stop("manual")
	elseif msg == "lock" then
		ns.db.bar.locked = not ns.db.bar.locked
		ns.Print(ns.db.bar.locked and "bar locked" or "bar unlocked")
	elseif msg == "edit" then
		ns.Editor:Toggle()
	elseif msg:match("^minimap") then
		local radius = msg:match("^minimap%s+(%d+)$")
		if radius then
			ns.Minimap:SetRadius(radius)
		else
			ns.Minimap:Toggle()
		end
	elseif msg == "cursor" then
		local spellID, raw = ns.ReadCursorSpell()
		ns.Print("GetCursorInfo() -> %s", raw)
		ns.Print(spellID and ("resolved spell " .. spellID) or "no spell resolved")
	elseif msg == "help" then
		ns.Print("/sb — show or hide the bar")
		ns.Print("/sb edit — open the editor (or press Edit on the bar)")
		ns.Print("/sb start | stop — run the active rotation")
		ns.Print("/sb cursor — report what a spell on your cursor looks like")
		ns.Print("/sb lock — lock or unlock the bar position")
		ns.Print("/sb minimap — show or hide the minimap button")
		ns.Print("/sb minimap <number> — how far out it sits (default 105)")
	else
		-- The bar is the primary surface, so a bare /sb puts it on screen. The
		-- editor hangs off its Edit button and /sb edit.
		ns.Bar:Toggle()
	end
end
