# TrisThreat

## Unreleased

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
