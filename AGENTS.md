This is a Blood workspace (`workspace.blood` lists member packages).
Run `blood guide` for syntax/laws, `blood guide std` for typed stdlib signatures, and `blood guide list` for all topics.
Run `blood check` and `blood test` after edits (both auto-sync disk).

- Run one `blood` build at a time in this folder: a second one cancels the first.
- `HEADROOM_HOME` and `HEADROOM_PORT` keep a test away from the real data. Always set both.
- Never put a real answer from an agent into `fixtures/` without taking out names, ids and addresses.
- `http.ClientFetch` waits for a whole answer. Only `http.Client.Reactor` can follow the server's stream.
- A second window, even a hidden one, makes Blood wake 60 times a second. Declare the popover only while it is open.
- Blood reports Cmd-Q as a closed window, so `app/mac/headroom_mac.m` takes the Quit item over.
- A label drawn with `v.text` has no background, and only some line heights keep the last line of a wrapped text. `scripts/make-fonts.py` says which.
