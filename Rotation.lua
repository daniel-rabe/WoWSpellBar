local ADDON, ns = ...

local Rotation = {}
ns.Rotation = Rotation

local MAX_LENGTH = 3600
local MIN_LENGTH = 10

local function SortCues(rotation)
	table.sort(rotation.cues, function(a, b)
		if a.t == b.t then return (a.spell or 0) < (b.spell or 0) end
		return a.t < b.t
	end)
end

function Rotation:Get(index)
	return ns.db and ns.db.rotations[index or ns.db.active]
end

function Rotation:Active()
	return self:Get(ns.db.active)
end

function Rotation:Count()
	return ns.db and #ns.db.rotations or 0
end

function Rotation:Create(name, length)
	local rotation = {
		name = name or "New rotation",
		tags = "",
		length = length or 300,
		cues = {},
	}
	table.insert(ns.db.rotations, rotation)
	return #ns.db.rotations, rotation
end

function Rotation:Delete(index)
	if self:Count() <= 1 then
		return false, "you need at least one rotation"
	end
	table.remove(ns.db.rotations, index)
	if ns.db.active > #ns.db.rotations then
		ns.db.active = #ns.db.rotations
	end
	return true
end

function Rotation:Duplicate(index)
	local src = self:Get(index)
	if not src then return nil end

	local copy = { name = src.name .. " (copy)", tags = src.tags, length = src.length, cues = {} }
	for i, cue in ipairs(src.cues) do
		copy.cues[i] = { t = cue.t, spell = cue.spell }
	end
	table.insert(ns.db.rotations, copy)
	return #ns.db.rotations, copy
end

-- Adds a cue. Returns true, or false plus a reason the caller shows inline.
function Rotation:AddCue(index, seconds, spellID)
	local rotation = self:Get(index)
	if not rotation then return false, "no rotation selected" end

	seconds = tonumber(seconds)
	if not seconds then return false, "enter a time" end
	if seconds < 0 then return false, "time cannot be negative" end
	if seconds > rotation.length then
		return false, ("time is past the fight length (%s)"):format(ns.FormatTime(rotation.length))
	end

	local spell = ns.GetSpell(spellID)
	if not spell then return false, "that spell does not exist" end

	table.insert(rotation.cues, { t = math.floor(seconds + 0.5), spell = spell.id })
	SortCues(rotation)
	return true
end

function Rotation:RemoveCue(index, cueIndex)
	local rotation = self:Get(index)
	if not rotation or not rotation.cues[cueIndex] then return false end
	table.remove(rotation.cues, cueIndex)
	return true
end

function Rotation:SetCueTime(index, cueIndex, seconds)
	local rotation = self:Get(index)
	local cue = rotation and rotation.cues[cueIndex]
	if not cue then return false, "no such cue" end

	seconds = tonumber(seconds)
	if not seconds then return false, "enter a time" end
	if seconds < 0 then return false, "time cannot be negative" end
	if seconds > rotation.length then
		return false, ("time is past the fight length (%s)"):format(ns.FormatTime(rotation.length))
	end

	cue.t = math.floor(seconds + 0.5)
	SortCues(rotation)
	return true
end

function Rotation:SetLength(index, seconds)
	local rotation = self:Get(index)
	if not rotation then return false, "no rotation selected" end

	seconds = tonumber(seconds)
	if not seconds then return false, "enter a fight length" end
	if seconds < MIN_LENGTH or seconds > MAX_LENGTH then
		return false, ("fight length must be between %ds and %ds"):format(MIN_LENGTH, MAX_LENGTH)
	end

	seconds = math.floor(seconds + 0.5)
	for _, cue in ipairs(rotation.cues) do
		if cue.t > seconds then
			return false, "some cues sit past that length — move them first"
		end
	end

	rotation.length = seconds
	return true
end

function Rotation:SetName(index, name)
	local rotation = self:Get(index)
	if not rotation then return false end
	name = (name or ""):gsub("^%s+", ""):gsub("%s+$", "")
	if name == "" then return false, "enter a name" end
	rotation.name = name
	return true
end

function Rotation:SetTags(index, tags)
	local rotation = self:Get(index)
	if not rotation then return false end
	rotation.tags = (tags or ""):gsub("^%s+", ""):gsub("%s+$", "")
	return true
end

Rotation.Sort = SortCues
