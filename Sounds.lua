local _, CritLog = ...

-- Every real in-game sound trigger routes through this one function, so
-- MasterSoundFlag is a genuine "mute everything" switch. The options
-- panel's preview buttons deliberately do NOT go through here - see
-- UI/Shared.lua's previewSound() - since a preview needs to be audible
-- even while muted. `reason` only feeds the debug log (SOUND lines).
function CritLog:PlaySound(soundFile, reason)
    if not CritLogForeverDB.MasterSoundFlag then
        CritLog.Debug.Log("SOUND", "muted file=%s reason=%s", soundFile, reason)
        return
    end
    CritLog.Debug.Log("SOUND", "play file=%s reason=%s", soundFile, reason)
    PlaySoundFile(self.soundPath..soundFile, "Master")
end

function CritLog:PlayCritSound(reason)
    if CritLogForeverDB.SoundFlag then
        self:PlaySound(self.Constants.sounds.crit, reason or "crit")
    end
end

-- A new highscore is only known after combat, so it has its own sound
-- instead of the crit sound.
function CritLog:PlayHighscoreSound()
    if CritLogForeverDB.HighscoreSoundFlag then
        self:PlaySound(self.Constants.sounds.highscore, "new highscore")
    end
end
