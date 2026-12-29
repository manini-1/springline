# Making Springline a Mac app

Compared with Apple's Human Interface Guidelines and with a small SwiftUI window of the same content,
measured on macOS 27.3. Pictures come from the real window on made-up data (`scripts/sample-server.py`,
`scripts/drive.sh`), with a plain window of our own behind it.

## Scores, 0 to 5

| | Before | After | Why |
| --- | --- | --- | --- |
| Window | 1 | 5 | Was a flat painted sidebar. Now the system's toolbar, title, split view and sidebar material. It remembers its place, the sidebar hides, full screen works |
| Type | 2 | 5 | Was three bundled fonts at 13 to 30 points. Now the system font at macOS's sizes, and New York for the one headline |
| Colour and material | 2 | 4 | System greys and the Mac's accent colour. The greys are fixed values, so they don't follow a tinted desktop |
| Controls | 2 | 4 | Toolbar, menus and settings are the system's own. Switches and buttons on the page are drawn, in the system's sizes |
| Layout | 3 | 5 | Flat groups with hairlines, 36-point rows, nothing cut off from 800 to 1600 points wide |
| Charts and meters | 4 | 4 | Quieter lines, a legend at the top, a tooltip under each meter. The columns of the token chart still jump to new values |
| Motion | 2 | 4 | Rows slide open and shut, the sidebar slides, and with Reduce Motion a row only fades in. Given 4 too early in round 6, when rows still jumped and Reduce Motion was untested: that was a 3 |
| Behaviour | 2 | 4 | Full menu bar, shortcuts, right-click menus, tooltips, arrow keys. Text on the page can't be selected, so there is Copy instead |
| Menu bar item | 3 | 5 | Glass panel with room to read, Refresh and Settings in it |
| App icon | 3 | 4 | Apple's shape and light. Not made with Icon Composer, so it has no tinted or clear version |
| Accessibility | 2 | 4 | Every control has a name, a role and a sensible place in the order, and the token chart reads out its columns. Given 4 too early in round 6: testing found nameless buttons, meters without their figures and settings without labels, so that was a 3. Checked in the accessibility tree, not by ear |

## Rounds

1. Toolbar, split view, settings window, system type and colours. Faults: no selected row, a visible edge under the toolbar in dark mode, the settings window lost its right margin.
2. The sidebar became a real source list, which Blood's view lets clicks through to. The page fades under the toolbar. Faults: a crash before the first data, square shadow corners on the panel, tracks that vanished on glass.
3. Tables, tips, narrow window, inactive window. Faults: panel text too faint, no focus ring.
4. Panel tinted and its shadow fixed, wording for VoiceOver.
5. Focus rings, new icon and menu bar gauge, menus and shortcuts tested.
6. Release build looked at again in light and dark. Small alignment fixes only. Opening the panel many
   times showed that closed ones stayed in memory, about 2 MB each. Fixed, and level with the old build.
7. The meaning of the black mark is back, as a legend and as tooltips. Every row of the panel has one
   shape at any text length. Rows slide. The Phone section is gone until there is a phone app. The View
   menu can group tokens. The sidebar is dimmed on the first start, when it leads nowhere yet.
   Faults found by testing: see Accessibility above.

## How it was checked

- In the real window, light and dark: all screens, 800 to 1240 points wide, behind other windows, long
  names, a used-up limit, a stopped server, the first start. 1600 points wide only off screen.
- Increase Contrast, Reduce Transparency and Reduce Motion were pretended inside the test app
  (`wish` in `scripts/drive.m`), so no system setting was changed. What the system does by itself with
  the sidebar's material under Reduce Transparency can't be seen that way.
- The test app stays behind other windows and never takes the keyboard, unless `SPRINGLINE_FRONT` is set.

## Where Linen and macOS disagreed

- Warm paper, floating cards, capsules and ink buttons went. Linen's blue, coral, butter and teal stay for the data.
- The serif stays for the headline, as New York instead of Source Serif.
- Settings left the sidebar for its own window, under Command-comma. In December 2026 the sidebar went altogether: its
  screens are tabs in the toolbar, and the settings stand beside the page, where a change shows at once. An agent's
  explanation, switch and key moved to a page of its own, with everything else about it.

## Blood

Used now: vibrancy holes, SF Symbols, the system font, squircles, gradients, springs, `MotionPref`.
In Objective-C, because Blood has none: toolbar items, the source list, menus with ticks, right clicks,
the settings window, remembering the window's place, glass behind the panel.
Still missing in Blood 0.0.21: a focus ring of its own on custom rows, tooltips (ours are drawn), headings
for VoiceOver, and selectable text on the page. Thin colours over a hole mix wrongly.
