This is a Blood workspace (`workspace.blood` lists member packages).
Run `blood guide` for syntax/laws, `blood guide std` for typed stdlib signatures, and `blood guide list` for all topics.
Run `blood check` and `blood test` after edits (both auto-sync disk).

- Run one `blood` build at a time in this folder: a second one cancels the first.
- `HEADROOM_HOME` and `HEADROOM_PORT` keep a test away from the real data. Always set both.
- Never put a real answer from an agent into `fixtures/` without taking out names, ids and addresses.
- `http.ClientFetch` waits for a whole answer. Only `http.Client.Reactor` can follow the server's stream.
- A second window, even a hidden one, makes Blood wake 60 times a second. Declare the popover only while it is open.
- Blood reports Cmd-Q as a closed window, so `app/mac/headroom_mac.m` takes the Quit item over.
- A label drawn with `v.text` has no background.
- The toolbar, the sidebar, the menus and the settings window are AppKit, in `app/mac/chrome.m` and `settings.m`. Blood draws the page beside the sidebar and leaves a hole (`Style.vibrancy`) where the system's own views show. `said.shown` tells them what to show, `State.read` hears what someone did.
- Blood paints whatever has the keyboard as if it were pressed: `Look.ringed` makes that a focus ring.
- See the real window with `scripts/sample-server.mjs` and `scripts/drive.sh`, never with someone's own numbers. Off-screen shots show no toolbar, sidebar or material.
- Objective-C that Blood calls needs its own `@autoreleasepool`: its loop has none, so what is left over is never freed.
- `scripts/drive.sh` keeps the app behind other windows. Set `HEADROOM_FRONT=1` only when the front itself is under test.
- A row that listens with `v.on_input` gets a Tab stop and swallows clicks. For hover use `parts.rested`.
