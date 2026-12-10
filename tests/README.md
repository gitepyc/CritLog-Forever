# Testing CritLog Forever

This is the single entry point for verifying changes before they ship. It
covers what is automated and what still requires a human in the game
client.

## Static analysis and unit tests (automated)

`tests/lint/Dockerfile` builds a small Alpine image with `luacheck` and
`busted` on Lua 5.1, matching the language version the WoW client embeds.
Neither has access to the real WoW API: `luacheck` validates syntax,
unused variables, shadowing and accidental globals; the `busted` specs in
`tests/spec/` cover the pure helpers in `Core/Records.lua` and
`Core/Filters.lua` (record upsert, color scaling, session names, detection
modes, roll classification). `tests/spec/damagemeter_spec.lua` covers the
damage-meter scan with a stubbed `C_DamageMeter` (retries, dismissed and
seen sessions, epochs) and `tests/spec/deaths_spec.lua` the group death
baseline and sound decisions.

Run both from the repo root (uses a local `luacheck`/`busted` if
installed, otherwise the Docker image):

```bash
scripts/lint.sh
```

The globals whitelist in `.luacheckrc` (`stds.wow`) only lists the WoW
API calls the addon actually uses. Add a new entry there when the code
calls a new API function.

### CI

`.github/workflows/lint.yml` runs `luacheck` and `busted` on pushes to `main`, pull requests and manual dispatch
and pull request. GitHub Actions is the primary CI; the same workflow
also runs on a Forgejo runner as a fallback (Lua is installed natively,
no Docker needed). Releases (`.github/workflows/release.yml`) run on
GitHub; on Forgejo only when the repository variable `FORGEJO_RELEASE`
is `true`.

## What cannot be automated here

The WoW client has no supported headless mode. Events, frames,
`C_DamageMeter` and `PlaySoundFile` can't run outside the real client,
so every behavior change must still be verified in-game.

## Manual in-game verification

Use [docs/BEHAVIOR.md](../docs/BEHAVIOR.md) as the checklist. Before
merging a behavior-affecting change:

1. Load a character on WoW Forever (see `## Interface` in
   `CritLogForever.toc`) with the built-in damage meter enabled. Enable
   `/clf debug` for every test run: the debug log (`CritLogForeverLog`,
   see docs/BEHAVIOR.md) records what the addon saw and did without
   any chat output. Attach the lines from the SavedVariables file to the
   test notes.
2. `/reload` and confirm `CritLogForeverDB` keeps its settings and
   records.
3. Fight a few mobs: after leaving combat, plain `/clf` should print the
   #1 entry per category; a new #1 prints a highscore line and plays
   `Xtreme.mp3` (`/clf hssound`).
4. With `/clf allcrits` and `/clf splash`, crits on the target play the
   sound and show the splash.
5. Kill a dungeon boss: fight summary line, boss sound with `/clf boss`,
   and a `Boss DPS` entry.
6. In a group: a member dying plays the role/roster sound; Feign Death
   doesn't. Your own death plays `Toni.mp3`.
7. Rolls, chat triggers and the ready check.
8. For UI changes, check the options panel, the Highscore List popup and,
   if Titan Panel is installed, the Titan button and tooltip.
9. Log out and back in, fight once: no duplicate highscore entries, and
   an entry deleted before the relog stays gone.
10. Watch for Lua errors with `/console scriptErrors 1` or an
   error-display addon enabled.

Record what you tested (client version, class/spec, solo/group) in the
pull request description.
