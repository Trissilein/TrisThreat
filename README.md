# TrisThreat

TrisThreat is a small World of Warcraft addon for **WoW Forever** that shows how much threat you hold on every enemy nameplate. Retail is not supported.

## Version

Current stable version: **0.4.0**.

WoW Forever compatibility (beta): interface **16001** (`TrisThreat_Camelot.toc`). Forever only: there is no Retail TOC, so Retail does not list the addon.

## What it does

TrisThreat has three parts: the threat bar on enemy nameplates, a threat list for your target, and ManaGo, a mana display for healers. Each can be switched on or off on its own.

### Threat bar

- A threat element on each enemy nameplate that fights you, with the threat value (for example `70%`).
- The color grades continuously with your threat, one step per percent: green at 0 %, yellow at 50 %, red at 100 %. As a tank holding the enemy it follows your lead over the next player instead: full and green with a big lead, shrinking and turning red as they close in. With **Bars: Relative** (tanks only) the fill compares your lead on each enemy with the largest readable lead on the visible nameplates; a small yellow dot on the strip marks an enemy whose lead cannot be read and is shown on the absolute scale.
- The number is chosen automatically: threat to pull aggro (0 to 100 %) while you do not hold the enemy, your lead over the next player (above 100 %) while you hold it as a tank.
- Role detection is automatic (stance, form or aura of a tank, then the assigned group role, then your specialization role; on WoW Forever a Warrior or Paladin is a tank when a shield is equipped and no other tank is in the group, whatever aura or stance is active; the tooltip and the settings show which rule decided) and can be overridden in the settings.
- When another tank or your pet holds the enemy, the element turns blue instead of red (tank only).
- Safe target glow highlights enemies held by a tank or your pet with a clear threat lead while your own threat is low. A known different tank target suppresses the safe indicator. Enemies with a threat percentage can also show a halo that gets stronger as your threat drops. Glow color, reach and strength can be changed.
- Blizzard's own nameplate art: a second level badge (beside the health bar, or above its top-left or top-right corner, or dragged anywhere), a segment in the bar's left or right end that pushes the health text aside, or a thin strip above or below the bar (top or bottom center) whose fill is your threat. There is no mode switch: drag the element in the settings preview, dots mark the spots that snap it to a badge position or turn it into the strip, anywhere else places it freely. **Auto adjust elements** moves the name, raid icon and crowd-control icons aside to make room.
- Color the number, the background, the nameplate bar, or any combination.

### Threat list

A window in the style of Blizzard's Damage Meter that lists your group members and their pets by threat on your target: icon, class-colored bar, name and percentage. Turn it on under **Threat list** in the settings. Drag the window to move it, drag its corner grip to resize it, and open its options from the gear.

- Options follow Blizzard's own: style (default, bordered, thin), numbers (compact or complete), size, bar height, padding, transparency, background, text size, visibility (always, in combat, hidden), spec icon, class color, revert changes, reset position, lock position and test mode.
- **Sorted** mode re-orders the rows live.
- **Interactive** mode is for healers. Each row is a button: left-click targets that player, and mouseover and click-casting addons work on the rows. The row order is frozen when combat starts (the game does not allow secure buttons to change in combat); bars and numbers keep updating, and new players appear after combat.

### ManaGo

A glossy mana bubble for each healer or character you choose. The bubble goes from red (below a third) through yellow to green; the bar beside it is always blue and marked at one third and two thirds. Names are class-colored.

- Everything is edited on the bubble. Drag it to move it. Out of combat, hover it for buttons beside it: add a bubble, remove it (bubble 2 and up), resize it, and move the bar or the name to another side. Click the name to pick a group member or character. Right-click locks the bubbles.
- A bubble that drops into the red flashes three times and plays a warning sound (None, Raid warning, Alarm, Ready check or Ping; the settings have a Play button). It flashes and sounds once more when combat ends if it is still red.
- **Automatically show group healers** adds a bubble for every healer in your group. A bubble you remove stays gone until the next session.

### Settings and commands

- The settings window has four sections: Threat Bar (Visibility, Look, Role, Safe glow), Threat List, ManaGo and General. While the Threat Bar section is open, it shows a live copy of the Blizzard nameplate, and your target gets a test element without combat.
- Open the settings with `/tristhreat` or `/tt`, the addon compartment, a Titan Panel / LibDataBroker button or the minimap icon. Right-click the minimap icon to hide it; **Show minimap icon** in General brings it back.

| Command | What it does |
| --- | --- |
| `/tt` | Opens or closes the settings. |
| `/tt log` | Turns the diagnostic log on or off. It is off by default. The log is saved by the separate TrisLogs addon, keeps the last 72 hours and is written to disk on `/reload` or logout. |
| `/tt safe` | Prints why the safe glow is or is not shown for each nameplate. |
| `/tt dump` | Prints the state of your target's nameplate element. |
| `/tt probe` | Checks whether the color curve and threat reads work on your client, for your target and group. |

`/tt safe` and `/tt dump` only save to the log while it is on.

### Known limits

- Threat values are secret values in current clients: the addon can show them but not compare or calculate with them. The color therefore comes from the threat status (0 to 3), the number and bar come from the value.
- Because of that, the threat list sorts only when every value is readable. If any value is secret it shows an unsorted list: the holder first, then group order. The numbers are rounded to a whole percent.
- ManaGo cannot compare other players' mana in combat or in instances. The color and bar still follow their mana and a red bubble pulses, but the three-time flash and the warning sound only work for readable values: your own bubble and out of combat.
- Interactive threat list mode freezes the row order at the start of combat.
- WoW Forever only. A tank's strip fill on the relative scale needs readable leads; otherwise it falls back to the absolute scale.

## Installation

Copy this folder as `Interface/AddOns/TrisThreat` (inside `_forever_`), then run `/reload`.

## Development

Textures are generated by `python tools/Build-Assets.py` (Pillow). Checks, from the repository root:

```
bash tools/Run-BuildHarnesses.sh                    # Lua 5.1 syntax + all Fengari harnesses
node tools/Test-Core.js                             # one harness per tools/Test-*.js
pwsh tools/Test-DailyRelease.ps1 -Version <v>       # version, README, CHANGELOG, tag, repo hygiene
pwsh tools/New-ReleaseArchive.ps1 -Version <v>      # builds release/TrisThreat-<v>.zip and checks it against the TOCs
```

## License

MIT. See [LICENSE](LICENSE). The embedded libraries in `Libs/` keep their own licenses.

## Releases

A tag `v<version>` on `main` runs `.github/workflows/release.yml`: it verifies the tagged commit, builds the ZIP, uploads it to Wago and CurseForge (project IDs from the TOC fields `X-Wago-ID` / `X-Curse-Project-ID`, Forever game version) and creates the GitHub release for WowUp. One stable release per Europe/Berlin day; a failed platform is resumed with **Actions → Release TrisThreat → Run workflow** for the same version.
