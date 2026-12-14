# CritLog Forever

Crit sounds, fight highscores and group death sounds for **WoW Forever**
(interface `16001`). A port of [CritLog](https://github.com/gitepyc/CritLog)
to a client that blocks the combat log for addons: everything here is built
on the data sources WoW Forever still allows.

CritLog Forever uses its own folder (`CritLogForever`), slash command
(`/clf`) and SavedVariables (`CritLogForeverDB`, `CritLogForeverLog`), so it can be installed
next to the original CritLog without conflicts.

## Highlights

- **Fight highscores** - top 10 per category for fight damage, boss DPS and
  fight healing, each with the fight name
- **Highscore sound** - sound plus chat line when a fight beats your #1
- **Crit splash** - big `CRIT` text with the hit amount for crits on your
  target, optional sound on every crit
- **Boss fight summary** - damage, DPS, healing and crit count in chat
  after every boss kill
- **Death sounds** - for you, for party/raid members by role or name roster,
  and for a killed boss
- **Fun sounds** - ready check, `/roll` results (1, 69, 100, ...), lottery
  and raid-leader phrases ("wipe", "raid end")
- **Options panel and Titan Panel button** - highscore list with delete and
  post-to-chat, sound and roster settings

## Status

Early development (`0.1.0-dev.1`). The data sources were verified with a
probe addon on WoW Forever 1.60.1; the full in-game test of this version is
still open. See [docs/ROADMAP.md](docs/ROADMAP.md) for what comes next,
including real per-hit records from Blizzard's character statistics as soon
as WoW Forever fills them.

## Installation

1. Download `CritLogForever-<version>.zip` from the
   [latest release](https://github.com/gitepyc/CritLog-Forever/releases/latest).
2. Extract it into `World of Warcraft/<client folder>/Interface/AddOns/`, so
   that `AddOns/CritLogForever/CritLogForever.toc` exists afterwards.
3. Enable "CritLog Forever" in the character selection addon list.

The fight highscores read the client's built-in damage meter. If no
highscores appear after a fight, enable the damage meter in the game
options.

## Features

| Feature | Data source | Default |
| --- | --- | --- |
| Fight highscores: your total damage per fight, DPS per boss fight, your total healing per fight | Built-in damage meter (`C_DamageMeter`), read after combat | on |
| Highscore sound (`Xtreme.mp3`, once per scan) and chat line on a new #1 | same | on |
| Sound for every crit on your target | `UNIT_COMBAT` on `target` | off |
| Crit splash: big "CRIT" text with the hit amount | `UNIT_COMBAT` on `target` | on |
| Boss fight summary in chat: damage, DPS, healing, crits on your target | `ENCOUNTER_END` + damage meter | on |
| Player death sound | `PLAYER_DEAD` | on |
| Boss death sound | `ENCOUNTER_END` with a kill | off |
| DPS/tank/healer death sounds for party/raid members (assigned role and/or name roster) | Unit API dead state | on |
| Ready check, `/roll`, lottery and raid-leader chat sounds | Chat and ready-check events | on |
| Titan Panel button with the current #1 per category | optional | |

`UNIT_COMBAT` reports every hit the target takes, so in a group the crit
sound, splash and crit count also include other players' crits on your
target.

### Not available on WoW Forever

These CritLog features need the combat log. In the options, the rows for
the white-hit crit sound and the aura/spell sounds (master switch and the "Aura Sounds..." button, which includes the
ritual sounds) are grayed out. The level filter and the boss killing-blow
message have no options row. The commands `/clf level`, `whitehit`,
`xtreme`, `aura` and `bosskill` only print a notice. The extreme-hit
feature of the original (a sound for hits over 9000) is unavailable; its
sound file is now the highscore sound.

## Commands

| Command | Effect |
| --- | --- |
| `/clf` | Prints the current #1 per category. |
| `/clf options` (or `/clf opt`) | Opens/closes the options panel. |
| `/clf reset` | Clears every highscore list (with confirmation). |
| `/clf reset damage` / `bossdps` / `heal` | Clears one category's list. |
| `/clf splash` | Crit splash on/off. |
| `/clf summary` | Boss fight summary on/off. |
| `/clf mute` | Master sound switch. |
| `/clf sound` | "BAM" crit sound on/off (plays with `/clf allcrits`). |
| `/clf hssound` | New highscore sound on/off. |
| `/clf allcrits` | Sound for every crit on your target on/off. |
| `/clf ready` / `gamble` / `roll` | Ready check, lottery and roll sounds on/off. |
| `/clf player` / `boss` | Player and boss death sounds on/off. |
| `/clf dps` / `tank` / `healer` | That role's death sound between None and Both; the Death Sounds panel also offers Role-only and Roster-only. |
| `/clf config` | Prints the current settings. |
| `/clf help` | Lists every command. |
| `/clf debug` | Debug log on/off (silent in game, see [docs/BEHAVIOR.md](docs/BEHAVIOR.md)). |
| `/clf debug clear` | Empties the debug log. |

Single highscore entries can be deleted, and the list posted to chat, under
`/clf options` -> "Highscore List...".

## Repository layout

```text
├── CritLogForever.toc    # WoW metadata and SavedVariables declaration
├── CritLog.lua           # Addon namespace (private, not a global) and version
├── Core/
│   ├── Debug.lua         # Debug log written to CritLogForeverLog
│   ├── Constants.lua     # Sounds, record categories, chat triggers, help texts
│   ├── Filters.lua       # Pure role/roll rules (no WoW API calls)
│   ├── Records.lua       # Pure highscore rules and formatting (no WoW API calls)
│   ├── DamageMeter.lua   # Fight highscores and boss summary from C_DamageMeter
│   ├── UnitCombat.lua    # Crit sound, splash and crit count from UNIT_COMBAT
│   └── Deaths.lua        # Player, group member and boss death sounds
├── Persistence/
│   └── Database.lua      # Defaults, migrations, record reset, roster CRUD
├── UI/                   # Options panels (/clf options) and the Titan button
├── Sounds.lua            # Sound playback (master mute switch)
├── ChatTriggers.lua      # Chat trigger handling (lottery, rolls, raid-leader phrases)
├── Commands.lua          # Slash commands and chat output
├── Events.lua            # Event registration and dispatch
├── docs/                 # Behavior, sound catalog, API limits, roadmap
├── tests/                # busted specs and the lint/test container
├── scripts/              # lint.sh, release and sound tooling
├── .github/workflows/    # Lint/test and release workflows (GitHub and Forgejo)
└── media/                # Addon icon
    └── sounds/           # Sound files (see docs/SOUNDS.md)
```

`Core/Filters.lua` and `Core/Records.lua` take already-resolved values and
return a decision; the busted specs in `tests/spec` cover them outside the
game client.

## Development

- `scripts/lint.sh` runs `luacheck` and the busted specs (local tools if
  installed, otherwise a container). See [tests/README.md](tests/README.md).
- `CritLogForever.toc`'s `## Version:` is the single source of truth for the
  version.
- Behavior changes need an in-game test on WoW Forever; there is no headless
  client.

## CI and releases

GitHub is the primary forge; the same workflows also run on Forgejo as a
fallback.

- `.github/workflows/lint.yml`: luacheck and busted on pushes to `main`, pull
  request.
- `.github/workflows/release.yml`: on a tag push, packages the addon with
  the BigWigsMods packager, renders release notes with git-cliff and creates
  the release with the zip attached. It always runs on GitHub; on Forgejo
  only when the repository variable `FORGEJO_RELEASE` is `true`.

Changelog and release notes are generated by git-cliff from the commit
messages; they start after the last commit of the original CritLog. See
[CONTRIBUTING.md](CONTRIBUTING.md) for the release steps.

## Documentation

- [docs/BEHAVIOR.md](docs/BEHAVIOR.md) - every trigger, condition and sound
- [docs/SOUNDS.md](docs/SOUNDS.md) - sound catalog
- [docs/API_LIMITS.md](docs/API_LIMITS.md) - what the WoW Forever API allows, with workarounds
- [docs/ROADMAP.md](docs/ROADMAP.md) - open items in priority order
- [tests/README.md](tests/README.md) - automated checks and in-game checklist
- [CHANGELOG.md](CHANGELOG.md) - release history

## Credits

Based on [CritLog](https://github.com/gitepyc/CritLog) by Epyc, originally
by Kîtten aka Chabo.

## License

The Lua source code is MIT-licensed, see [LICENSE](LICENSE).
