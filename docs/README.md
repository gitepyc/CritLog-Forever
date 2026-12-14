# CritLog Forever Docs

This documentation describes the current behavior of CritLog Forever; see
[`../CHANGELOG.md`](../CHANGELOG.md) for what changed when.

## Client

`CritLogForever.toc` declares interface `16001` (WoW Forever). WoW Forever
uses the Midnight addon API:

- The combat log is blocked for addons. Registering
  `COMBAT_LOG_EVENT_UNFILTERED` raises `ADDON_ACTION_FORBIDDEN`.
- Many values are secret (`issecretvalue`): they can be displayed but not
  compared or stored. Damage meter values are secret while in combat and
  readable shortly after it.
- `UNIT_COMBAT` still fires for `player`, `target` and `pet`; its event and
  flag text are readable, the amount is secret and there is no spell ID.

## Pages

| Page | Content |
| --- | --- |
| [Behavior and triggers](BEHAVIOR.md) | Which event and condition cause which state change or sound. |
| [Sound catalog](SOUNDS.md) | Every audio file and its code usage. |
| [API limits](API_LIMITS.md) | What works, what needs a workaround, what is impossible. |
| [Roadmap](ROADMAP.md) | Open items. |
| [Project README](../README.md) | Installation, commands, layout. |

## Maintenance rule

Any behavior change updates `BEHAVIOR.md` and, if a sound is involved,
`SOUNDS.md` in the same commit. Record observed in-game behavior with the
client build and reproduction steps.
