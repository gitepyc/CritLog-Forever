# Behavior and Triggers

This page describes when CritLog Forever reacts and which sound file the
current code requests. All sounds live under `media/sounds/`.

WoW Forever blocks `COMBAT_LOG_EVENT_UNFILTERED` for addons, so every
combat feature uses other sources: the built-in damage meter
(`C_DamageMeter`), `UNIT_COMBAT` on the target, the unit API for deaths
and `ENCOUNTER_END` for bosses. Most combat numbers are "secret values"
during combat and only become readable afterwards.

## Event flow

```text
WoW event
  -> registered CritLog Forever handler (Events.lua)
  -> configuration flag and hard-coded condition
  -> database change and/or chat output
  -> PlaySoundFile(CritLogForever/media/sounds/<filename>, "Master")
```

All sounds use the `Master` audio channel, no independent volume control.
`CritLogForeverDB.MasterSoundFlag` (`/clf mute`, on by default) is checked
inside `CritLog:PlaySound()` (`Sounds.lua`) and mutes every sound in the
addon regardless of the individual toggles below.

## Login and ready check

| Event | Condition | Effect | Sound |
| --- | --- | --- | --- |
| `PLAYER_LOGIN` | Always | Initializes/migrates `CritLogForeverDB` and prints records. | None. |
| `PLAYER_ENTERING_WORLD` | Always (every login, reload and loading screen) | Re-reads group death states (death baseline). On initial login it also starts a new damage-meter epoch. | None. |
| `GROUP_ROSTER_UPDATE` | Always | Re-reads group death states (death baseline). | None. |
| `READY_CHECK` | `ReadySoundFlag = true` | No state change. | `Ready.mp3` |

## Fight highscores

Source: `C_DamageMeter` (`Core/DamageMeter.lua`). The game's damage meter
must be enabled. After `PLAYER_REGEN_ENABLED` the addon reads the most
recent damage-meter sessions (up to 20) and stores the local player's
values per session. While values are still secret, the read is retried
up to 5 times, one second apart; a read is dropped when a new fight
starts first.

| Record | Source | Notes |
| --- | --- | --- |
| `damage` - Fight damage | `DamageDone`, `totalAmount` | With the top spell of the fight. |
| `bossDps` - Boss DPS | `DamageDone`, `amountPerSecond` | Boss sessions only (name prefixed `(!)`). |
| `heal` - Fight healing | `HealingDone`, `totalAmount` | With the top spell of the fight. |

Each session is stored once (key: epoch, session id, session name); a
later read of the same session only raises its amount. A session that
becomes the new #1 prints `CritLog Forever: new highscore! ...` and plays
`at_bam_babam.mp3` once per scan (`/clf sound`). The epoch only changes
on initial login and on `DAMAGE_METER_RESET`, so a `/reload` doesn't
duplicate entries.

Deleting one highscore entry keeps that fight out of that category: the
session is added to `dismissedSessions[<kind>]` and later scans skip it.
Resetting a category (`/clf reset damage/bossdps/heal`, or `/clf reset`
for all) adds every session seen so far in the epoch (`seenSessions`) to
that category's dismissed set, so only fights after the reset are
recorded. Both sets are cleared when the epoch changes (initial login or
`DAMAGE_METER_RESET`); a `/reload` keeps the epoch and both sets. A scan
announces at most one new highscore line per category, in record order
(damage, bossDps, heal), and plays one sound for all of them.

## Critical hits

Source: `UNIT_COMBAT` for the unit `target` (`Core/UnitCombat.lua`). The
crit flag is readable, the amount is secret.

| Condition | Effect | Sound |
| --- | --- | --- |
| `CRITICAL` on `WOUND` or `HEAL`, target is not the player | Counted for the fight summary. | `at_bam_babam.mp3` with `/clf allcrits` (and `/clf sound`). |
| Same, `/clf splash` enabled | Shows a `CRIT <amount>` splash (green for heals) that fades out. | None. |

`UNIT_COMBAT` reports every crit on the target, not only the player's:
in a group, other players' crits count too. Crits on mobs other than the
target are not seen.

## Fight summary

Only on a boss kill: `ENCOUNTER_END` with success and `/clf summary` (on
by default). Once out of combat, the damage-meter read prints
`CritLog Forever: <boss> - damage X (Y DPS), healing Z, N crits on your target`
for the newest boss session.

## Not available in WoW Forever

These features need the combat log and are disabled. Their commands
(`/clf level`, `whitehit`, `xtreme`, `aura`, `bosskill`) only print a
notice:

- level filter for crits
- white-hit (melee/ranged) records
- extreme-hit sound (`Xtreme.mp3`)
- aura and ability sounds (Bloodlust, Innervate, Mana Tide, ...)
- boss killing-blow output

## Deaths

`PlayerSoundFlag` (`/clf player`, on by default) and `BossSoundFlag`
(`/clf boss`, off by default) are plain on/off flags. The Damage
Dealer/Tank/Healer groups each use a **detection mode**
(`CritLogForeverDB.<Kind>DetectionMode`, a dropdown in the Death Sounds
panel):

| Mode | Meaning |
| --- | --- |
| `none` | Sound never plays for this category. |
| `experimental` (shown as "Role" in the options panel) | Only the assigned group role counts; the name roster is ignored. |
| `roster` | Only a name in `CritLogForeverDB.playerGroups.<kind>` counts. |
| `both` | Either one counts - the default. |

`/clf healer`/`dps`/`tank` toggle between `none` and `both` only.

| Trigger | Condition | Sound |
| --- | --- | --- |
| `PLAYER_DEAD` | `/clf player` enabled | `Toni.mp3` |
| Party/raid member changes from alive to dead (`UNIT_HEALTH`/`UNIT_FLAGS`, `UnitIsDeadOrGhost`) | Role not Tank/Healer, or in the dps roster; `DpsDetectionMode` matches | `wilhelm.ogg` |
| Same | Role Tank or in the tank roster; `TankDetectionMode` matches | `Tank.mp3` |
| Same | Role Healer or in the heal roster; `HealDetectionMode` matches | `Angels.mp3` |
| `ENCOUNTER_END` with success | `/clf boss` enabled | `FFX.mp3` |

Feign Death (`UnitIsFeignDeath`) doesn't count. A member whose state
wasn't known yet (joined the group, loading screen) only gets a baseline,
never a sound. The rosters are editable via `/clf options` ->
"Death Sounds..." -> "Roster Settings...".

## Raid-leader chat

`CHAT_MSG_RAID_LEADER`, no feature flag (`/clf sound` doesn't disable
these).

| Case-insensitive message | Reaction |
| --- | --- |
| `raid ende` or `raid end` | Plays `raidend.mp3`. |
| `shit show` or `wipe` | Plays `wipe.mp3`. |

## Raid/party/guild chat (lottery)

`CHAT_MSG_RAID`, `CHAT_MSG_PARTY`, and `CHAT_MSG_GUILD`, gated by
`GambleSoundFlag` (`/clf gamble`). Reacts to a fixed announcement phrase
from a third-party lottery addon (e.g. CrossGambling) - a chat-string
match only, CritLog Forever does not run or understand any lottery itself.

| Raid/party/guild chat message contains | Reaction |
| --- | --- |
| `CrossGambling: A new game has been started! Type 1 to join!` | Plays `lottery.mp3`. |

## Rolls

`CHAT_MSG_SYSTEM`, gated by `RollSoundFlag` (`/clf roll`). Reacts to any
`/roll` starting at 1 - a plain 1-100 roll or a custom range (e.g.
`/roll 1-1000`); a loot roll with a different minimum (e.g. `/roll 1 5`)
is ignored. Matching requires a `"roll"`/`"ürfel"` substring anywhere in
the message (case-insensitive, covers self/other and English/German
phrasing) plus the trailing `"N (min-max)"` numbers.
`CritLog.Filters.classifyRoll` (pure, no WoW API) then classifies the
parsed numbers into a sound.

| Roll result | Sound |
| --- | --- |
| Exactly the maximum | `roll100.mp3` |
| Exactly 1 | `roll1.mp3` |
| Exactly 69 | `roll69.mp3` |
| >= 92% of max | `roll95.mp3` |
| < 8% of max | `roll5.mp3` |
| 8-12% of max | `roll10.mp3` |
| Anything else | No sound. |

The percentage bands are evaluated after the exact values, and are
unreachable for a small custom range.

## Stored data

`CritLogForeverDB` is stored per character:

- `records.damage`/`records.bossDps`/`records.heal`: up to
  `Constants.maxTrackedEntries` (10) fight entries each, sorted
  highest-first, with amount, top spell (all three categories) and fight
  name. The
  top `Constants.maxDisplayEntries` (5) are shown in the options panel's
  Highscore List popup, individually deletable there or cleared per
  category with `/clf reset damage/bossdps/heal`; `/clf reset` clears
  everything. Every delete and reset asks for confirmation.
- `dmEpoch`: damage-meter epoch used in the session keys
- `seenSessions`: session keys a scan looked at in the current epoch
- `dismissedSessions.<kind>`: session keys that must not be recorded for
  that category (deleted entries and reset categories); both session sets
  are cleared when the epoch changes
- `playerGroups.dps`/`tank`/`heal`: the name rosters for the death sounds
- `DpsDetectionMode`/`TankDetectionMode`/`HealDetectionMode`: `none`,
  `experimental` (Role), `roster` or `both` (default)
- `SchemaVersion`: index into the ordered `MIGRATIONS` list in
  `Persistence/Database.lua`; each migration runs once per character
- `Version`, `PostChannel` (default `FOR_ME`) and `PostWhisperTarget`
- all command toggles
