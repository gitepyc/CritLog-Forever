# Roadmap

Open items only, in priority order.

### 1. In-game verification on WoW Forever

The first version is built on probe results (solo dungeon run). Still to
confirm in-game: highscore reads after trash and boss fights, the boss
summary, the crit splash with the secret amount, and group death sounds.

### 2. Blizzard statistics as a per-hit source

Blizzard's own character statistics (Achievements UI, "Statistics" tab,
combat category: largest hit dealt, largest heal cast, ...) would give
real per-hit highscores again, which the damage meter can't. In WoW
Forever `GetStatistic` is callable, but the combat statistics are still
empty (`--`), the server doesn't fill them yet. They only hold all-time
maximums, so a new best shows up as an increase. Preparation:

- probe the combat statistics on login and after combat, log whether
  they are filled and readable or secret
- once readable: read the values after each fight, compare against the
  stored value and treat an increase as a new per-hit highscore (sound,
  chat line, record entry alongside the fight records)
- seed the records from the current statistic values on first read so an
  old best doesn't trigger a highscore

### 3. Group behavior of target crits

`UNIT_COMBAT` on `target` includes other players' crits on the same mob.
A group run decides whether the crit sound/splash/count need a solo-only
option or another filter.

### 4. Crits on mobs other than the target

`UNIT_COMBAT` only covers `target` (plus `player`/`pet`), so crits on other
mobs (cleave, AoE, DoTs after a target switch) are not counted. No other
allowed per-hit source is known yet.

## Known constraint

There is no headless WoW client. The busted specs cover the pure rules in
`Core/Filters.lua` and `Core/Records.lua`; everything that touches the game
API needs an in-game test.
