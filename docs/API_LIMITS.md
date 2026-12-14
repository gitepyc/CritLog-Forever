# API Limits on WoW Forever

What CritLog Forever can do on WoW Forever (client 1.60.1, Midnight API),
what only works through a workaround, and what the API rules out. The
facts come from the CritLogProbe runs (issue #2) and the debug log of the
test builds.

## Data sources

The combat log (`COMBAT_LOG_EVENT_UNFILTERED`) is closed for addons
everywhere: open world, dungeons, raids, battlegrounds. Many values are
"secret": an addon may show them on screen (`SetText`) but cannot compare,
store or calculate with them.

| Source | What it gives | Secret | Missing |
| --- | --- | --- | --- |
| `C_DamageMeter` (Blizzard's built-in meter) | Per session: own damage, healing, DPS/HPS; per spell: spell ID, name, total | Everything during combat; readable after combat | Single hits, largest hit, crit count, crit amount (`combatSpellDetails` is always empty). A session is a Blizzard segment, not always one pull. |
| `UNIT_COMBAT` on `target`, `player` | Live per hit: event (`WOUND`, `HEAL`), flag (`CRITICAL`, ...), school | Amount, always (also out of combat); target GUID in instances | Who caused the hit, spell ID |
| Unit API (`UnitIsDeadOrGhost`, `UnitGroupRolesAssigned`, ...) | Death state and role of group members | Not secret in the tested cases | Killer, cause of death |
| `ENCOUNTER_START` / `ENCOUNTER_END` | Boss pull and kill/wipe | No | Killing blow |
| Chat events, `READY_CHECK` | Text of raid/party/guild/system chat | No | - |
| `GetStatistic` (combat statistics) | Would give all-time largest hit/heal | - | The server leaves the values empty (`--`) |

Damage meter addons such as Details use the same `C_DamageMeter` data.
They show live numbers in combat because secret values can be displayed,
not because they get more data.

## Works

| Feature | Source | Notes |
| --- | --- | --- |
| Fight damage, fight healing, boss DPS highscores | `C_DamageMeter` totals | Read after combat, retried while still secret |
| New highscore sound and chat line | Same | Only after combat, never live |
| Boss fight summary (damage, DPS, healing) | `C_DamageMeter` + `ENCOUNTER_END` | |
| Live crit sound and splash for crits on the target | `UNIT_COMBAT` `target` | The splash can show the secret amount |
| Own death sound | `PLAYER_DEAD` | |
| Group death sounds by role (tank, healer, dps) | Unit API | Fires for every raid member, also in battlegrounds |
| Boss kill sound | `ENCOUNTER_END` | |
| Ready check, raid-leader chat, lottery, roll sounds | Chat events | Unchanged from CritLog |
| Debug log | SavedVariables | Silent in game |

## Possible with a workaround

| Feature | Workaround | Limit |
| --- | --- | --- |
| Highscore per spell (all ticks of a DoT/HoT summed) | `C_DamageMeter` per-spell totals per session | Only fight totals per spell, never a single tick or hit |
| Fewer crit sounds from other players | Toggle for crit sound in group/raid, or solo only | Turns crits off in groups, does not filter them |
| Crit sound in groups as "probably mine" | Match `UNIT_SPELLCAST_SUCCEEDED` of the player with crits on the target shortly after | Fails in raids (someone always crits), misses DoTs, HoTs, auto attacks |
| Less death sound spam in battlegrounds/raids | Disable group death sounds by instance type (`pvp`, `raid`) | Configuration only |
| Level filter for crits | `UnitLevel("target")` instead of the combat log destination | Only for the target; untested whether readable in instances |
| Aura sounds (Bloodlust, Innervate, Power Infusion, Blessing of Protection, ...) on the player | `UNIT_AURA` on `player` | Untested: aura data may be secret in combat; only buffs on the player, not who cast them |
| Largest single hit/heal highscore | `GetStatistic` combat statistics, increase = new best | Only once the server fills the statistics (roadmap #2) |

## Not possible

| Feature | Reason |
| --- | --- |
| Crit sound only for the player's own crits | `UNIT_COMBAT` has no source; the damage meter has no crit data |
| Highscore of a single crit or tick (amount) | `UNIT_COMBAT` amount is always secret; the damage meter has no largest hit |
| Crit count of the player | No source attributes crits; the target count includes everyone |
| Spell name of a crit | `UNIT_COMBAT` has no spell ID |
| Crits on mobs other than the target | `UNIT_COMBAT` only reports the target and the player |
| Live highscore during combat | Damage meter values are secret until combat ends |
| White-hit (melee/ranged) records | Needs per-hit source and amount |
| Boss killing-blow output | No killer information outside the combat log |
| Aura sounds for buffs cast on other players | Needs the combat log |
