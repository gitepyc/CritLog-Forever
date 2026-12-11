local _, CritLog = ...

-- Live crit feedback from UNIT_COMBAT, the only per-hit signal WoW Forever
-- still gives addons. Its `flagText` ("CRITICAL", ...) is readable, the
-- amount is a secret value: it can be shown on screen, but not compared or
-- stored. UNIT_COMBAT reports every hit the unit takes, so in a group the
-- target's crits include other players' crits too.
CritLog.UnitCombat = {
    -- Crits on the target in the current fight, reset on every pull.
    fightCrits = 0,
}

local SPLASH_HOLD = 0.6
local SPLASH_FADE = 0.6

local splash

local function isSecret(value)
    return issecretvalue ~= nil and issecretvalue(value)
end

local function getSplash()
    if splash then
        return splash
    end

    splash = CreateFrame("Frame", "CritLogForeverSplashFrame", UIParent)
    splash:SetSize(400, 80)
    splash:SetPoint("CENTER", UIParent, "CENTER", 0, 180)
    splash:SetFrameStrata("HIGH")
    splash:EnableMouse(false)

    splash.text = splash:CreateFontString(nil, "OVERLAY")
    splash.text:SetFont(STANDARD_TEXT_FONT, 36, "THICKOUTLINE")
    splash.text:SetPoint("CENTER")

    local fade = splash:CreateAnimationGroup()
    local alpha = fade:CreateAnimation("Alpha")
    alpha:SetFromAlpha(1)
    alpha:SetToAlpha(0)
    alpha:SetStartDelay(SPLASH_HOLD)
    alpha:SetDuration(SPLASH_FADE)
    fade:SetScript("OnFinished", function()
        splash:Hide()
    end)
    splash.fade = fade

    splash:Hide()
    return splash
end

-- Shows "CRIT <amount>" (the secret amount can still be formatted into a
-- FontString), falling back to "CRIT!" if the client refuses it.
local function showSplash(event, amount)
    local frame = getSplash()
    if event == "HEAL" then
        frame.text:SetTextColor(0.3, 1, 0.3)
    else
        frame.text:SetTextColor(1, 0.35, 0.1)
    end
    if not pcall(frame.text.SetFormattedText, frame.text, "CRIT %s", amount) then
        CritLog.Debug.Log("ERR", "splash amount format failed, using fallback text")
        frame.text:SetText("CRIT!")
    end
    frame.fade:Stop()
    frame:SetAlpha(1)
    frame:Show()
    frame.fade:Play()
end

function CritLog.UnitCombat.OnCombatStart()
    CritLog.UnitCombat.fightCrits = 0
end

function CritLog:UNIT_COMBAT(unit, event, flagText, amount)
    if isSecret(unit) or isSecret(event) or isSecret(flagText) then
        return
    end
    if unit ~= "target" then
        return
    end
    if flagText ~= "CRITICAL" or (event ~= "WOUND" and event ~= "HEAL") then
        return
    end
    -- Targeting yourself turns "target" into damage/heals you receive. In
    -- instances the target's GUID is secret; the player's own GUID is not,
    -- so a secret target GUID means the target is someone else.
    local targetGUID = UnitGUID("target")
    if not isSecret(targetGUID) then
        local playerGUID = UnitGUID("player")
        local reason
        if isSecret(playerGUID) then
            reason = "secret player guid"
        elseif targetGUID == playerGUID then
            reason = "self target"
        end
        if reason then
            CritLog.Debug.Log("UC", "crit ignored unit=%s event=%s flag=%s counted=false reason=%s",
                unit, event, flagText, reason)
            return
        end
    end

    CritLog.UnitCombat.fightCrits = CritLog.UnitCombat.fightCrits + 1

    CritLog.Debug.Log("UC", "crit unit=%s event=%s flag=%s targetGuid=%s counted=true fightCrits=%d sound=%s splash=%s",
        unit, event, flagText, isSecret(targetGUID) and "secret" or "readable", CritLog.UnitCombat.fightCrits,
        CritLogForeverDB.AllCritFlag, CritLogForeverDB.CritSplashFlag)

    if CritLogForeverDB.AllCritFlag then
        self:PlayCritSound("crit on target")
    end
    if CritLogForeverDB.CritSplashFlag then
        showSplash(event, amount)
    end
end
