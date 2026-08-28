local ADDON, ns = ...

local Share = {}
ns.Share = Share

local B64 = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
local B64_INDEX = {}
for i = 1, #B64 do B64_INDEX[B64:sub(i, i)] = i - 1 end

local function Base64Encode(data)
	local out = {}
	for i = 1, #data, 3 do
		local a, b, c = data:byte(i, i + 2)
		local n = a * 65536 + (b or 0) * 256 + (c or 0)
		local chunk = {
			B64:sub(math.floor(n / 262144) % 64 + 1, math.floor(n / 262144) % 64 + 1),
			B64:sub(math.floor(n / 4096) % 64 + 1, math.floor(n / 4096) % 64 + 1),
			b and B64:sub(math.floor(n / 64) % 64 + 1, math.floor(n / 64) % 64 + 1) or "=",
			c and B64:sub(n % 64 + 1, n % 64 + 1) or "=",
		}
		out[#out + 1] = table.concat(chunk)
	end
	return table.concat(out)
end

local function Base64Decode(text)
	text = text:gsub("[^A-Za-z0-9+/=]", "")
	local out = {}
	for i = 1, #text, 4 do
		local c1, c2, c3, c4 = text:sub(i, i), text:sub(i + 1, i + 1), text:sub(i + 2, i + 2), text:sub(i + 3, i + 3)
		local n1, n2 = B64_INDEX[c1], B64_INDEX[c2]
		if not n1 or not n2 then return nil end

		local n3, n4 = B64_INDEX[c3], B64_INDEX[c4]
		local n = n1 * 262144 + n2 * 4096 + (n3 or 0) * 64 + (n4 or 0)
		out[#out + 1] = string.char(math.floor(n / 65536) % 256)
		if c3 ~= "=" and n3 then out[#out + 1] = string.char(math.floor(n / 256) % 256) end
		if c4 ~= "=" and n4 then out[#out + 1] = string.char(n % 256) end
	end
	return table.concat(out)
end

-- The name is the only free-text field, so escape the two delimiters it could
-- otherwise break: "!" between fields and "," between cues.
local function EscapeName(name)
	return (name:gsub("\\", "\\\\"):gsub("!", "\\1"):gsub(",", "\\2"))
end

local function UnescapeName(name)
	return (name:gsub("\\2", ","):gsub("\\1", "!"):gsub("\\\\", "\\"))
end

function Share:Export(index)
	local rotation = ns.Rotation:Get(index)
	if not rotation then return nil end

	local cues = {}
	for _, cue in ipairs(rotation.cues) do
		cues[#cues + 1] = ("%d:%d"):format(cue.t, cue.spell)
	end

	local payload = ("SB1!%s!%d!%s"):format(EscapeName(rotation.name), rotation.length, table.concat(cues, ","))
	return Base64Encode(payload)
end

-- Validates everything before touching the DB, and always imports as a new
-- rotation so a bad or stale string can never overwrite existing work.
function Share:Import(text)
	text = (text or ""):gsub("%s+", "")
	if text == "" then return false, "paste a string first" end

	local payload = Base64Decode(text)
	if not payload then return false, "that is not a SpellBar string" end

	local name, length, cueList = payload:match("^SB1!(.-)!(%d+)!(.*)$")
	if not name then return false, "that is not a SpellBar string" end

	length = tonumber(length)
	if not length or length < 10 or length > 3600 then return false, "the string has a broken fight length" end

	name = UnescapeName(name)
	if name == "" then return false, "the string has no name" end

	local cues = {}
	if cueList ~= "" then
		for entry in cueList:gmatch("[^,]+") do
			local t, spellID = entry:match("^(%d+):(%d+)$")
			if not t then return false, "the string is truncated or corrupt" end

			t, spellID = tonumber(t), tonumber(spellID)
			if t > length then return false, "the string has a cue past its fight length" end
			cues[#cues + 1] = { t = t, spell = spellID }
		end
	end

	local newIndex, rotation = ns.Rotation:Create(name, length)
	rotation.cues = cues
	ns.Rotation.Sort(rotation)
	return true, newIndex, rotation
end
