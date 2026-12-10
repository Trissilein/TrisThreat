# TrisThreat

## 0.4.0

### Added

- Threat list: a window in the style of Blizzard's Damage Meter that lists everyone in your group (and their pets) by threat on your target, with a class or spec icon, a bar and the percentage. Drag the window to move it, drag the corner grip to resize it, and open its options from the gear. The options mirror Blizzard's own: style (default, bordered, thin), numbers (compact or complete), size, bar height, padding, transparency, background, text size, visibility (always, in combat, hidden), spec icon, class color, revert changes, reset position, lock position and a test mode. Turn it on under **Threat list** in the settings.
- Threat list modes: **Sorted** re-orders the rows live. **Interactive** is for healers: every group member gets a row that you can left-click to target them, and mouseover and click-casting addons work on the rows. Interactive mode freezes the row order when combat starts, because the game does not allow secure buttons to change in combat; the bars and numbers keep updating, and players who join appear after combat. Interactive mode shows the first attackable unit among your target, focus and your target's target.
- ManaGo, rebuilt: a glossy mana "bubble" per healer or character. The color changes smoothly from red (below a third of mana) through yellow to green; the mana bar next to it is always blue and marked at one third and two thirds. Names are class-colored.
- ManaGo is edited on the bubble itself. Out of combat, hover a bubble for buttons beside it: add a bubble, remove it (from bubble 2 on), resize it, and move the bar or the name to another side. Click the name to pick which group member it shows. Right-click locks all bubbles.
- ManaGo low-mana warning: when a bubble drops into the red it flashes three times and plays a sound, and flashes and plays it once more when combat ends if it is still red. Pick the sound (None, Raid warning, Alarm, Ready check, Ping) and test it with the Play button. Only one sound plays per 1.5 seconds, however many bubbles turn red.
- ManaGo visibility: show the bubbles always, only in combat, or only out of combat, e.g. to check between pulls whether the healer is ready (they stay visible while the settings window is open, so you can still edit them).
- ManaGo can show your group's healers automatically (on by default; a bubble you remove stays gone until the next session).
- Tanks: the **Bars** setting (Absolute or Relative) lets the bar fill show each enemy's lead relative to the largest readable lead on the visible nameplates. A small yellow dot on the strip marks an enemy whose lead cannot be read and is shown on the absolute scale instead.
- ManaGo warning sound: choose the sound channel (Master, Effects, Music, Ambience, Dialog) and a volume. A volume below 100 % lowers that channel briefly while the sound plays and then restores your own setting.
- Titan Panel and other LibDataBroker displays show the current mode next to TrisThreat, e.g. "Tank · Relative" ("*" means the role is set by hand).
- `/tt log` turns the diagnostic log on or off.

### Fixed

- The safe glow is centered under the enemy's name again: it now spans the health bar and the level badge, the same span the name is centered on. Old saved glow width and position values from the removed sliders no longer narrow or lower it.
- Threat list text sizes render sharp at every size instead of scaling the 100 % font.

### Changed

- Settings window reorganized into four sections: Threat Bar (Visibility, Look, Role, Safe glow), Threat List, ManaGo and General. The nameplate preview shows while the Threat Bar section is open.
- The two Solo/Group checkboxes are one **Show** dropdown (Always, Solo only, Group only), and the number and background color options are one **Color** dropdown. The "Enable TrisThreat" checkbox is now **Show threat bar** in the Visibility group.
- The safe glow has two sliders (Reach and Strength) instead of five; width, height and feather keep their defaults.
- The diagnostic log is off by default (it was on). Turn it on with `/tt log`; while it is off, `/tt safe` and `/tt dump` print to chat but do not save a log. The "Write diagnostic log" checkbox is gone.

### Limits

- Threat values are secret values in WoW Forever. The threat list can only sort when every value is readable. If any value is secret it falls back to an unsorted list: the player holding the enemy first, then group order. The numbers still show, rounded to a whole percent.
- ManaGo cannot compare other players' mana in combat or in instances (the values are secret there). The bubble still shows the right color and bar, and a red bubble pulses, but the three-time flash and the warning sound need a readable value: they work for your own bubble and out of combat.

## 0.3.0

- `/tt safe`, `/tt dump` and the safe-glow on/off events write to a bounded log (`TrisThreatLogDB`: 72 hours, capped) that the separate TrisLogs addon saves to its own file; the settings file no longer holds diagnostics. The log records every change of the safe-glow decision per nameplate (role and why, tank, threat status, lead, tank target, verdict) without any command; the option "Write diagnostic log" (on by default) switches it off.
- Safe glow fix: in combat the game gives no answer to "does the tank target this enemy" (the live log showed `nil` for every plate), so no enemy ever qualified. A target that cannot be read is no longer a veto; only a verified different target is. The other conditions (clear tank lead, your threat low) still apply.
- Every enemy with a threat percentage now gets its own halo (with "Safe target glow" on): the lower your threat percentage, the stronger the glow, for damage dealers and tanks alike. The percentage is a secret value in combat, so the strength comes from a curve the game evaluates, never from comparing numbers. The threat element also grows by 30 % on enemies worth attacking (damage: nothing on you yet) or worth picking up (tank: not holding it).
- Settings window reorganized: below the preview, four sections (Appearance, Safe indicator, Role and value, General) as an accordion: one open at a time, sliding open and shut, the open one remembered; the window shrinks to fit.
- Hardening: a failing threat API or a secret player GUID (Forever instances) can no longer raise an error or break the manual tank choice.

## 0.2.0

- Replaced the red aggro-warning glow with a configurable safe-target glow along the top of the health bar. Each qualifying tank's target can glow when the tank has a clear threat lead and your threat is low. Choose automatic or manual tank selection.
- Customize glow color, width and vertical position. The settings preview shows changes live, and /tt safe reports the decision for each nameplate.
- Added separate Solo and Group visibility controls. Health-bar tint applies to the filled portion.
- Added badge snap spots above both corners of the bar. Existing badge-below positions still work.

## 0.1.0

- First version: a threat element attached to the health bar of every enemy nameplate that fights you, with the threat value. The nameplate bar itself can be tinted by threat (Platynator and Blizzard nameplates).
- Pulsing red aggro warning glow (tank loses the enemy, anybody else pulls it).
- Glows section in the settings: Aggro warning glow (red) and Safe target glow (green) are soft pill-shaped pulsing glows around the health bar (and the strip) with sliders for reach, strength and feather; each with a checkbox and a Test button (preview, plus your real target plate). Safe target glow: a green pulsing halo on the enemy that is safest to attack (a group tank or your pet holds it and you are not on its threat list; if the tank targets one of them, only that one). For damage dealers and healers, can be switched off. `/tt probe` also reports whether a tank's target is readable.
- Continuous color grading from green (0 %) over yellow to red (100 %), for tanks driven by the lead over the next player (the strip is full and green with a big lead and shrinks and reddens as it melts), evaluated on a color curve so secret threat values work. Automatic role detection with a manual override; blue off-tank color when another tank or your pet holds the enemy. `/tt probe` reports whether the curve works on your client.
- Blizzard's nameplate art: a badge (like the level badge, left/right/top/bottom of the bar, or dragged anywhere, with a size setting), a segment in the bar's left or right end, or a strip above/below the bar. No mode switch: drag the element in the settings preview; dots mark the spots that snap it to a badge position or turn it into the strip. Optional make-room moves name, raid icon and crowd-control icons aside.
- Color combinations: number, background, nameplate bar.
- Settings window with a live copy of the Blizzard nameplate and filters; while it is open, your target gets a test element without combat.
- Titan Panel / LibDataBroker display showing the current mode (Tank, DPS or Healer mode; * = set by hand), addon compartment entry and a minimap icon that can be hidden with a right-click.
- WoW Forever (beta) only; there is no Retail build.
