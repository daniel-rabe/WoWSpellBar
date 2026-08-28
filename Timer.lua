local ADDON, ns = ...

local Timer = {}
ns.Timer = Timer

local TICK = 0.05
-- Anything at or under this is the global cooldown, not a real cooldown.
local GCD_THRESHOLD = 1.5
-- Only warn once the spell will still be down by more than this at cue time.
local LATE_THRESHOLD = 0.5
-- Two starts closer together than this are the same pull seen twice.
local DOUBLE_START_GUARD = 1.5

Timer.running = false
Timer.armed = false
Timer.manual = false
Timer.startedAt = nil
Timer.rotationIndex = nil
Timer.nextIndex = 1

local frame = CreateFrame("Frame")
local sinceTick = 0
local lastStart = 0

function Timer:Elapsed()
	if not self.running then return 0 end
	return GetTime() - self.startedAt
end

function Timer:Rotation()
	return ns.Rotation:Get(self.rotationIndex)
end

function Timer:Start(index, isManual)
	local now = GetTime()
	if now - lastStart < DOUBLE_START_GUARD and self.running then return end

	local rotation = ns.Rotation:Get(index or ns.db.active)
	if not rotation then
		ns.Print("no rotation to run")
		return
	end

	lastStart = now
	self.running = true
	self.manual = isManual and true or false
	self.startedAt = now
	self.rotationIndex = index or ns.db.active
	self.nextIndex = 1

	ns.Bar:OnStart(rotation)
	frame:SetScript("OnUpdate", Timer.OnUpdate)
end

-- reason is "manual" when the player pressed Stop, which leaves the bar on
-- screen so the plan stays readable and can be restarted. Anything else (combat
-- ending, the rotation running out) hides it.
function Timer:Stop(reason)
	if not self.running then return end
	self.running = false
	self.manual = false
	frame:SetScript("OnUpdate", nil)
	ns.Bar:OnStop(reason)
end

function Timer:Toggle()
	if self.running then self:Stop("manual") else self:Start(ns.db.active, true) end
end

function Timer:SetArmed(armed)
	self.armed = armed and true or false
	ns.db.autoStart = self.armed
end

function Timer.OnUpdate(_, elapsed)
	sinceTick = sinceTick + elapsed
	if sinceTick < TICK then return end
	sinceTick = 0

	local self = Timer
	local rotation = self:Rotation()
	if not rotation then
		self:Stop()
		return
	end

	local t = self:Elapsed()

	local cue = rotation.cues[self.nextIndex]
	while cue and cue.t <= t do
		ns.Bar:OnCueDue(self.nextIndex, cue)
		self.nextIndex = self.nextIndex + 1
		cue = rotation.cues[self.nextIndex]
	end

	ns.Bar:OnTick(t, rotation, self.nextIndex)

	if t >= rotation.length then
		self:Stop()
	end
end

-- Returns "ready" | "late" | "unknown", plus how many seconds short the spell
-- will be at its cue. Charges count as ready: one in the bank is castable now.
function Timer:CueReadiness(cue, cueAbsoluteTime)
	if not cue or not cue.spell then return "unknown", 0 end

	local charges = C_Spell.GetSpellCharges and C_Spell.GetSpellCharges(cue.spell)
	if charges and charges.maxCharges and charges.maxCharges > 1 then
		if (charges.currentCharges or 0) >= 1 then return "ready", 0 end
		local readyAt = (charges.cooldownStartTime or 0) + (charges.cooldownDuration or 0)
		local lateBy = readyAt - cueAbsoluteTime
		return lateBy > LATE_THRESHOLD and "late" or "ready", math.max(lateBy, 0)
	end

	local cd = C_Spell.GetSpellCooldown and C_Spell.GetSpellCooldown(cue.spell)
	if type(cd) ~= "table" or not cd.startTime then return "unknown", 0 end
	if cd.isEnabled == false then return "unknown", 0 end
	if cd.startTime == 0 or (cd.duration or 0) <= GCD_THRESHOLD then return "ready", 0 end

	local lateBy = (cd.startTime + cd.duration) - cueAbsoluteTime
	if lateBy > LATE_THRESHOLD then return "late", lateBy end
	return "ready", 0
end

-- Absolute GetTime() moment a cue fires, so readiness can be checked before
-- the run starts as well as during it.
function Timer:CueAbsoluteTime(cue)
	if self.running then return self.startedAt + cue.t end
	return GetTime() + cue.t
end

function Timer:OnEvent(event)
	if event == "PLAYER_REGEN_DISABLED" or event == "ENCOUNTER_START" then
		if self.armed and not self.running then
			self:Start(ns.db.active, false)
		end
	elseif event == "PLAYER_REGEN_ENABLED" or event == "ENCOUNTER_END" then
		if self.running and not self.manual then
			self:Stop()
		end
	end
end

function Timer:Init()
	self.armed = ns.db.autoStart and true or false

	frame:RegisterEvent("PLAYER_REGEN_DISABLED")
	frame:RegisterEvent("PLAYER_REGEN_ENABLED")
	frame:RegisterEvent("ENCOUNTER_START")
	frame:RegisterEvent("ENCOUNTER_END")
	frame:SetScript("OnEvent", function(_, event) Timer:OnEvent(event) end)
end
