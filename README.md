# SpellBar

Plan your own cooldowns against a fight clock. Build a rotation of `time → spell`
cues, then run it as a timeline: a playhead sweeps the bar, icons sit at their cue
times, and the next two spells are listed underneath with countdowns.

BigWigs tells you what the boss is about to do. SpellBar tells you what *you* are
supposed to do.

## Commands

| Command | What it does |
|---|---|
| `/sb` or `/spellbar` | Show or hide the bar |
| `/sb edit` | Open or close the editor |
| `/sb start` | Run the active rotation now |
| `/sb stop` | Stop the run |
| `/sb cursor` | Report what a spell held on your cursor looks like to the addon |
| `/sb lock` | Lock or unlock the bar so it can't be dragged |
| `/sb minimap` | Show or hide the minimap button |
| `/sb minimap <n>` | How far out it sits from the minimap centre (default 105) |
| `/sb help` | List the commands |

## Building a rotation

1. `/sb` to bring up the bar, then press **Edit** on it (or `/sb edit`).
2. Name it, set the fight **Length** (accepts `300` or `5:00`), optionally add tags.
3. Type a time in the **At** box, then either drag a spell from your spellbook or
   an action bar onto the drop target, or type a spell name or ID and press Enter.
4. Cues sort themselves by time. Edit a cue's time in place and it saves when you
   click away, tab out or press Enter; Escape cancels the edit. The `x` on the
   right removes the cue. The name, tags and length fields save the same way.

The dropdown at the top switches between rotations, and the bar has the same
picker in its top-left corner so you can swap plans without opening the editor.
Switching while a run is going stops it first, since the old playhead position
means nothing on a different timeline. `New` adds one, `+` duplicates
the current one, `x` deletes it.

## Running it

Press **Start** on the bar or in the editor, or tick **in combat** on the bar to
arm it — it then starts on the next `PLAYER_REGEN_DISABLED` or `ENCOUNTER_START`,
whichever lands first, and stops when you leave combat. A manually started run
keeps going through combat transitions.

While running:

- The two upcoming rows show the cue you are on and the one after it, each with
  its own countdown. The second row is dimmed so the hierarchy is obvious.
- The countdown turns **red** 5 seconds before a cue.
- The icon **flashes** for the last 3 seconds.
- Used cues go grey and dim.
- If a queued spell's own cooldown will still be running at its cue time, its row
  reads **"on cooldown, ready Ns late"** and its icon on the track is outlined in
  orange. Both rows check independently. Spells with charges count as ready
  whenever a charge is banked.

Drag the bar to move it; the position is saved. The **X** in its corner hides it
and stops any run in progress.

## Minimap button

Left click shows or hides the bar, right click opens the editor, drag moves it
around the minimap edge. `/sb minimap` hides the button itself, and
`/sb minimap <n>` changes how far out it sits — 105 suits the default retail
minimap, other skins put their ring elsewhere.

## Sharing

**Export** produces a base64 string you can paste anywhere. **Import** validates
the whole string before touching anything and always creates a *new* rotation, so
a bad or stale string can't overwrite your work.

## Files

```
Core.lua        SavedVariables, spell lookup/cache, time parsing, slash commands
Rotation.lua    data model, mutation and validation
Share.lua       export/import string encoding
Timer.lua       run engine, combat auto-start, cooldown readiness check
UI/Bar.lua      the running timeline
UI/Editor.lua   the rotation editor and the share dialog
UI/Minimap.lua  the minimap button
```

No embedded libraries — plain Lua against the Blizzard API.
