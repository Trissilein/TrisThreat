# TrisThreat

## Unreleased

### Added

- **Dungeon Mode** (own section in the settings, off by default): the health bar shows an enemy's category. Built in: Priority (purple), Caster (blue), Frontal (pink), Mini-boss (pale blue) and Trash (gray). Casters (has mana, or was seen casting), rare and lieutenant enemies are recognized by themselves; the skull marker counts as priority. In a fight the category color gives way to the threat color only when your threat is a problem; this can be changed to always or never. It works in dungeons, on request also in raids or everywhere. While it is active the safe enemy's purple bar is off.
- **Category panel** for Dungeon Mode: a small movable window that builds your own mob database while you play. Click a category to put your target into it. Categories can be renamed and recolored, and you can add your own. Outside, an enemy is stored by its id. In dungeons the game hides the id, so it is stored by dungeon, level, rank and power type: enemies that share all four share the category.
- The diagnostic log (`/trist log`) records by itself what the game reveals about the enemies you meet.
- ManaGo: dragging a bubble takes the bubbles to its right along and drops them on a snap grid. Hold Alt to place freely.

## 0.4.2

### Added

- Arrow settings (both groups) gain **Left arrow** and **Right arrow** sliders to move each arrow sideways by hand (slider left = arrow left) when another addon's level badge or icon still covers it.
- **My target**: your current target gets arrows left and right of its health bar and a larger nameplate (default 1.3, 1.0 to 2.0), for every role, tanks included. It has its own arrow look (default gold, dark outline) and is off by default; switch it on in the Threat Bar section under **Indicators > My target**.
- **Safe enemy** (the enemy a group tank holds with a clear lead while your threat is low; not for tanks) is now one thing: a single purple health bar (default blue-violet, no gradient), with a **Safe color** picker in the Safe enemy group. It can also get arrows with their own look (default cyan). As soon as the safe enemy is your target, its bar shows the normal threat colors again instead of the purple. The bar returns to normal when the enemy is no longer safe or the plate goes away.
- `/trist` opens the settings (`/tt` still works where the game does not claim it: in chat it whispers your target). The other commands are `/trist log`, `/trist safe` and `/trist dump`.

### Changed

- The arrows move outward past anything else beside the health bar (elite icon, level badge, threat element, raid marker, other addons' icons), keeping the Distance setting from the outermost one.
- The ManaGo pull warning text now reads "<healer> OOM" (up to three class-colored names, "HEALER OOM" when no name is readable) and pulses: it swells slightly and brightens about twice a second while it is shown, so it catches the eye.
- The ManaGo warning sound menu stays open after you pick a sound, so you can try several; a click elsewhere closes it.
- The group "Safe glow" in the Threat Bar section is now **Indicators**, built from nested accordions: two groups, **My target** and **Safe enemy**, each a header bar (+/-) with its own on/off switch. A group lists its indicators the same way, each with a switch in its header and its settings below when opened (My target: Arrows, Scale; Safe enemy: the Safe color and Arrows). One group is open at a time, and one indicator per group. The settings window's preview shows the open group's marks, the safe color on its mock health bar included. The old "Safe target glow" checkbox is the Safe enemy switch.
- Shorter, clearer tooltips; contradictory texts fixed.
- The purple bar only marks the enemy that is safe to attack (and the Arrows follow the same rule). The extra glow that lit every enemy you are on the threat list of, stronger the lower your threat, is gone. The threat element still grows on enemies worth attacking or picking up.
- The safe enemy is more careful: an enemy turns purple only after it has qualified for 5 seconds in a row (in combat the game hides the threat numbers, so right after a pull nearly every enemy looked safe), and an enemy you got threat on stays off the purple for 20 seconds, until the fight ends or its nameplate goes away.
- Threat list appearance: much wider ranges (bars 10-80, padding 0-20; the window itself can be dragged up to 800 x 800). The Frame Width and Frame Height sliders are gone, the drag handle in the corner does that. The list text now has its own settings in the Threat list section of the settings window: **Font** (the game's fonts plus every LibSharedMedia font), **Outline** (None, Outline, Thick Outline) and **Text size** in points (8-40) instead of a percentage. A new **Scale** slider (50-200 %) resizes the whole list. The dialog has a **Test mode** checkbox, so the demo rows can be switched off there. Your old text percentage is reset to 14 points. Padding 0 now really closes the gap between the bars (the bars used to keep a 2 px margin inside their row, so the default look is slightly tighter).
- Threat list: with Visibility "Always" the window no longer disappears when there is nothing to show (no target, no threat list). It keeps the last values, so you can still move it.
- Threat list: "Show in" says "Group only" like the Threat Bar's "Show". **Reset position** moved from the Appearance dialog to the Threat list section of the settings window and moves only the list back to its default place.

### Removed

- The safe enemy's glow and its settings (Glow color, Strength, Reach, Length, X, Y, Softness) and the larger nameplate for the safe enemy (the Scale switch and the Safe size slider). The glow color you chose before is not carried over to the purple. Your target can still get a larger nameplate.

### Fixed

- ManaGo can trigger its low-mana warning from a readable threshold-curve result even when WoW keeps the raw mana value protected.

- A group member whose assigned role is Healer or Damage no longer counts as a tank just because of a tank form or aura (a healer Druid in Bear Form, a Paladin with Righteous Fury). Enemies such a player holds now show the healer or damage dealer color instead of the teal off-tank color; only players with the Tank role or no assigned role are recognized by their form.
- Tank colors tell the states apart: green while you hold the enemy with a big lead, yellow as the lead shrinks, and once you lost it orange when a damage dealer has it, deep dark red when a healer has it and teal (was blue) when another tank (or a pet) has it. Before, any group member holding the enemy turned it blue, and a shrinking lead went to red.
- The settings preview shows the safe enemy's purple bar only while the Safe enemy group is open.
- A damage-dealer Paladin with Righteous Fury (or a Warrior in a tank stance) holding the enemy no longer counts as another tank: a tank who lost the enemy to one sees orange, not teal. On Forever the shield decides, as for your own role. The settings legend now also names red (nobody readable holds it).
- Closing the settings window while dragging the element in the preview no longer leaves the drag running in the background (it kept changing the position settings with every mouse move).

## 0.4.1

### Added

- Threat list "Show in": show the list everywhere (default), only while you are in a party or raid, or only in dungeons and raids. It combines with Visibility and Mode, and the open settings window, the options dialog, test mode and moving the list always show it. Until now the list could seem to hide and reappear on its own as you changed zones or groups; now you choose where it appears.
- ManaGo warning sound: the list now offers 18 built-in game sounds plus, if you use LibSharedMedia-3.0 (for example through a sound pack addon), every sound registered there under "SharedMedia". The menu scrolls and is grouped (Built-in, SharedMedia); picking a sound plays it, and the Play button plays the current one. Your saved choice carries over. A shared sound whose addon you remove falls back to None without errors.
- ManaGo alarm threshold: a slider sets the mana percent below which the alarm fires, 5 to 60 % in steps of 5 (default 25 %). The pulse on protected values follows it.
- ManaGo pull warning: when combat starts and a shown healer's mana is readable and below the threshold, the game can speak "<name> is low on mana" (option "Speak when a healer is low at the pull", off by default) and show a large "HEALER LOW ON MANA: <name>" text near the top of the screen for about 3 seconds (option "Show a warning text at the pull", on by default). Both have a Test button.

### Changed

- Settings window: Threat Bar, Threat list and ManaGo each have their on/off checkbox in the section header, so you can switch a feature on or off without opening its section; a feature that is off greys its title. The checkboxes "Show threat bar", "Show threat list" and "Enable ManaGo" inside the sections are gone, and the ManaGo rows moved up. The window now always opens with **Threat Bar** expanded instead of the section you last had open.
- Threat list: mode, visibility, lock position and test mode moved from the options dialog to the **Threat list** section of the main settings window, next to the new "Show in" setting. The dialog (now opened with "Appearance...") keeps the look: style, numbers, size, bar height, padding, transparency, background, text size, spec icon, class color, revert and reset position.
- ManaGo now shows only in dungeons and raids by default. The new setting "Show in" switches it to "Everywhere". The open settings window always shows the bubbles so you can edit them anywhere.
- The empty grey "Select character" placeholder bubble now appears only while the settings window is open; with no bubble and the settings closed, ManaGo shows nothing. Add the first bubble in the settings.
- ManaGo bubbles of players who left the group disappear. A bubble you moved, resized or docked from an auto healer is forgotten when that healer leaves; a character you picked by hand is only hidden and comes back when they rejoin. While the settings window is open such bubbles stay visible in grey so you can still edit or remove them.
- ManaGo no longer puts a bubble on you by default. Your group's healers appear automatically (healers first). Every bubble, including the first, can be removed with the x; the x is hidden only on the last bubble when nothing else is shown. With no bubble at all, a grey "Select character" placeholder bubble stays so you can add one again. Bubbles you already saved are kept, and Reset ManaGo returns to the new defaults.
- Left-click a ManaGo bubble to tell the group the healer's mana state (instance chat, raid or party), with a line that gets more dramatic the lower it is: "all good" from 75 %, "still fine" from 50 %, "careful" from 35 %, then "getting low", "running dry", "almost OOM" and finally "is OOM!!!". The new ManaGo setting **Chat language** (English by default, or Deutsch) picks the language of that line, independent of the game language. When the mana value is protected (group member in combat) it cannot go into a chat line, so a plain click announces "keep an eye on <name>'s mana", Shift-click "getting low" and Ctrl-click "OOM" (you pick by looking at the bubble) as a random joke line (10 / 6 / 6 per language, never the same twice in a row), and the line never claims a state it cannot read; "Healer" replaces the name when it is not readable. Dragging a bubble is not a click, and the line is sent at most once every 5 seconds. Without a group, a click only prints the line in your own chat window, so you can try the jokes (and Shift/Ctrl) alone.
- ManaGo lock now also locks the position: a locked bubble cannot be dragged. Clicking the name to pick a character still works, and right-click or the lock icon unlocks.
- ManaGo low-mana alarm now fires once when mana drops below the alarm threshold, 25 % by default (the bubble colors are unchanged), and re-arms when mana is 2 % above it. It also fires again when you pull while a shown bubble is below the threshold, in addition to the alarm at the end of combat.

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
