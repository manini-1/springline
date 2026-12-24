# Making Headroom a Mac app

Compared with Apple's Human Interface Guidelines and with a small SwiftUI window of the same content,
measured on macOS 27.3. Pictures come from the real window on made-up data (`scripts/sample-server.mjs`,
`scripts/drive.sh`), with a plain window of our own behind it.

## Scores, 0 to 5

| | Before | After | Why |
| --- | --- | --- | --- |
| Window | 1 | 5 | Was a flat painted sidebar. Now the system's toolbar, title, split view and sidebar material. It remembers its place, the sidebar hides, full screen works |
| Type | 2 | 5 | Was three bundled fonts at 13 to 30 points. Now the system font at macOS's sizes, and New York for the one headline |
| Colour and material | 2 | 4 | System greys and the Mac's accent colour. The greys are fixed values, so they don't follow a tinted desktop |
| Controls | 2 | 4 | Toolbar, menus and settings are the system's own. Switches and buttons on the page are drawn, in the system's sizes |
| Layout | 3 | 5 | Flat groups with hairlines, 36-point rows, nothing cut off from 800 to 1600 points wide |
| Charts and meters | 4 | 4 | Quieter lines, no seams, bars slide to new values. The columns of the token chart still jump |
| Motion | 2 | 4 | Opened rows fade in, the sidebar slides, all of it still with Reduce Motion. A row's height still changes at once |
| Behaviour | 2 | 4 | Full menu bar, shortcuts, right-click menus, tooltips, arrow keys. Text on the page can't be selected, so there is Copy instead |
| Menu bar item | 3 | 5 | Glass panel with room to read, Refresh and Settings in it |
| App icon | 3 | 4 | Apple's shape and light. Not made with Icon Composer, so it has no tinted or clear version |
| Accessibility | 2 | 4 | Rows say plan, limit and use in one go. Focus ring, Increase Contrast. Not listened to with VoiceOver itself |

## Rounds

1. Toolbar, split view, settings window, system type and colours. Faults: no selected row, a visible edge under the toolbar in dark mode, the settings window lost its right margin.
2. The sidebar became a real source list, which Blood's view lets clicks through to. The page fades under the toolbar. Faults: a crash before the first data, square shadow corners on the panel, tracks that vanished on glass.
3. Tables, tips, narrow window, inactive window. Faults: panel text too faint, no focus ring.
4. Panel tinted and its shadow fixed, wording for VoiceOver.
5. Focus rings, new icon and menu bar gauge, menus and shortcuts tested.
6. Release build looked at again in light and dark. Small alignment fixes only. Opening the panel many
   times showed that closed ones stayed in memory, about 2 MB each. Fixed, and level with the old build.

## Seen only off screen

Increase Contrast and a 1600-point window. Reduce Transparency and Reduce Motion were not looked at: that
needs a change in System Settings.

## Where Linen and macOS disagreed

- Warm paper, floating cards, capsules and ink buttons went. Linen's blue, coral, butter and teal stay for the data.
- The serif stays for the headline, as New York instead of Source Serif.
- Settings left the sidebar for its own window, under Command-comma.

## Blood

Used now: vibrancy holes, SF Symbols, the system font, squircles, gradients, springs, `MotionPref`.
In Objective-C, because Blood has none: toolbar items, the source list, menus with ticks, right clicks,
tooltips, the settings window, remembering the window's place, glass behind the panel.
Still missing in Blood 0.0.21: a focus ring of its own on custom rows, thin colours over a hole mix
wrongly, and text on the page can't be selected.
