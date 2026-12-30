This is a Blood workspace (`workspace.blood` lists member packages).
Run `blood guide` for syntax/laws, `blood guide std` for typed stdlib signatures, and `blood guide list` for all topics.
Run `blood check` and `blood test` after edits (both auto-sync disk), and `scripts/check-all.sh` before a commit.
`docs/reading-guide.md` explains how the parts fit together.

- Run one `blood` build at a time in this folder: a second one cancels the first.
- `SPRINGLINE_HOME` and `SPRINGLINE_PORT` keep a test away from the real data. Always set both.
- Never put a real answer from an agent into `fixtures/` as it is. Keep its form, and make up every name, id, count and time.
- `http.ClientFetch` waits for a whole answer. Only `http.Client.Reactor` can follow the server's stream.
- Closing the window ends it, and opening makes a new one, because a hidden one would hold 60 MB. What belongs to it,
  such as its uploaded icons, is made again too. `State` keeps everything else.
- A second window, even a hidden one, makes Blood wake 60 times a second. Declare the popover only while it is open.
- A message from `sh.every` or `sh.fd` makes Blood draw every window, also a hidden one. So `run` in `app/main.blood`
  keeps the time itself, and draws the main window only while `State.is_seen`.
- A test's window counts as seen, although it is behind others, until `cover` or `minimise` in `scripts/drive.sh`.
- Quit comes from two sides: the menus tell `springline_events` (Blood's own Quit item needs a window), and what macOS
  asks comes from Blood as `on_quit`. `check-window.py APP starts` asks at the moments in between.
- A label drawn with `v.text` has no background.
- The app must build with the tools of Xcode 26 too, or nobody on macOS 15 or 26 can. What only macOS 27's know is
  declared in `app/mac/newer.h`.
- The toolbar, the menus and the settings are AppKit, one file each in `app/mac/`. The settings are a view over Blood's own
  in the same window: Blood sends such a view its clicks, and its keys while it has the keyboard. What Blood draws with
  `overlay: true` lies over even that view, and costs a second picture of the whole window. `State.chrome` tells them
  what to show, `State.read` hears what someone did. A new command goes into `app/mac/commands.h` too,
  and into `MENU_LINES` in `app/random_use_tests.blood`, which picks from the menus by chance.
- Blood paints whatever has the keyboard as if it were pressed: `Palette.ringed` makes that a focus ring,
  clear unless the keyboard was used last (`System.keys`).
- Agents are asked for their limits in rounds (`server/collect/rounds.blood`), all at once, as often as `check_every`
  says. A longer rest after no answer is never shortened by a setting, only passed over by a press of Refresh.
- Whatever the server starts must end with it at once: use `run_to_end` or `next_line`, not `Process.run_status`.
- How old figures are, when the next ones come and what a press of Refresh does is all in `app/freshness.blood`. A time
  there must be true for every figure it stands for, and nothing may hide it, an error least of all.
- The limits and the token count each have their own press (`State.check`, `State.count`), time and arrow. The Tokens page
  tells of the count, Limits and the panel of the limits, and an agent's page of both. So does who needs a look there
  (`State.to_look_at`).
- The order of the agents is one for the panel and the pages, see `app/order.blood`: whoever has limits comes first, and
  nothing moves while someone looks. `State.now` is kept in it, so never sort the plans anywhere else.
- The arrow on the Refresh buttons is a Core Animation layer (`app/mac/wheel.m`), so that turning costs no picture.
- `/v1/watch` tells the server whether someone looks. Only then does it send news of who is being asked.
- Paths between packages are always full: `core/` is the package `springline`. A subfolder adds nothing to a name.
- An agent's icon comes from its app on this Mac, see `app/agent_icon.blood`. It is a trademark: never put one,
  or a picture that shows one, into the repository, and never change its colours.
- Text in the data file and in JSON never changes. `core/wire_tests.blood` pins it. A new column is a new migration.
- Anything another program wrote goes through `core/bounds.blood` before arithmetic: overflow ends the program.
- Lines stay under about 110 characters. Blood has no formatter.
- See the real window with `scripts/sample-server.py` and `scripts/drive.sh`, never with someone's own numbers. Off-screen shots show no toolbar, settings or material.
- With "Start with only the menu bar icon" `app/mac/start.m` sets the app up without Blood, whose first window can be
  the panel. Until then there is no main menu, no Metal and no `with_window`. The app may take 16 MB there.
- Blood's loop has no autorelease pool. `Mac.sweep` stands in for one, once per turn. Objective-C that Blood calls
  keeps its own `@autoreleasepool` all the same, so that nothing waits for the turn to end.
- `scripts/drive.sh` keeps the app behind other windows. Set `SPRINGLINE_FRONT=1` only when the front itself is under test.
- `back off` in `scripts/drive.sh` takes the backdrop away. Do it before the next panel opens, which would else come up
  covered and not draw.
- `use` and `press` in `scripts/drive.sh` go round the mouse. Test a control with `down`, `up` or `click` too.
- Words that change go through `renewed` in `app/arrive.blood`, or they are gone for a moment.
  Inside it a text's key is its place, never its words: a new figure in a key fades in, which draws 40 pictures.
- `LimitView` in `app/overview.blood` already goes by "Limits show": a look draws its `fill`, `amount` and `even`, and
  turns curves with `way_round`. Never write "used" or "left" into a look. What to worry about always goes by use.
- Words that Blood draws on glass need solid colours behind them (`Palette.module`): it mixes thin ones wrongly there,
  and only the real panel shows that.
- A row that listens with `v.on_input` gets a Tab stop and swallows clicks. For hover use `is_rested`.
- `Style.animate` slides things to a new place but never grows a box. What a row opens onto goes in a `drawer`.
- Never time anything with an animation: `v.spring` draws 120 times a second until it settles. Use `sh.every`.
- A spring on anything that follows the clock needs steps, or it draws for half a second with every answer.
- What fills or rises when the panel or the window opens goes through `app/arrive.blood`, in every look.
- One canvas takes a few hundred lines and triangles and silently drops the rest: give each larger drawing its own.
- A wait with an end (`Semaphore.acquire_timeout`) wakes 20 times a second in Blood. `Channel.recv` really sleeps, so
  the server's loops wait for a ring, see `Bells` in `server/collect/found.blood`.
- A new agent: `docs/adding-an-agent.md`. Whatever lists the agents goes by `Agent.values()` and `Agent.facts`, never by
  a list of its own, and what differs is a `match` without `_`, so that the compiler asks.
- An agent's page lies over Limits or Tokens (`State.on_agent`) and has its own `Counts`. What is asked or chosen goes to
  the page that shows: `State.on_counts`, `State.opened_here`. Two parts with one key in one box mix up their order.
- White words on the Mac's accent colour need `Palette.deep`, and `deep_accent` in `app/mac/settings.m`.
- The Tokens page (`app/tokens/`) adds up everything from the ledger in memory. Never ask the server while someone drags.
- Whether cache reads count is one setting, and only `State.measure()` reads it for the Tokens page. Every sum and every
  word there takes that `Measure`. Its `part` moves while someone switches: `end()` is where it goes.
- Lines (`app/tokens/lines.blood`) keep one place for each colour, so that they move when what they show changes. What
  gives them other days sets `draws_in`. A part of the page that names a line says so with `names_line`.
- Before the choice in the first minute (`app/first/`) nothing of an agent is opened, not even a folder, and no program of
  one is started. The server's loops wait for `Wanted.begun`. `scripts/check-first.py` fails when something runs early.
- Try the first minute with `scripts/first_minute.py`, which makes a test app with a home of its own. Whoever has data or
  settings never sees it, so it can't be seen in the real app.
- While the history is read the newest files go first. The order must never change a total.
- `v.paint_rect` has no limit like a canvas has, and `v.tris` takes any number: use them for squares and bands.
- `priv` reaches the item's own folder and the folders below it, and a `priv` method only its own file.
- Whose tokens and which days are made up comes from `scripts/sample_tokens.py`, for the pictures and the sample server.
- "Look Around with Sample Numbers" (`app/samples.blood`) starts a second server, `springline sample`, at the next port,
  with its data in memory only. While `State.is_sample` holds the window and the panel have a `State` of their own, and
  the real one goes on in `run`. So nothing made up may reach the menu bar item, an alert, the real data or how the Mac
  starts the app. Only the look and light or dark stay. In the server it all hangs on `Places.sample`.
- `core/sample.blood` makes up the same year as `scripts/sample_tokens.py`, and a test pins its sums: change both.
- The pictures of the README come from `scripts/pictures.sh`, never from someone's own numbers. Only the moving ones
  (`panel-loop-*.webp`) were filmed by hand, from a test copy with made-up numbers on a drawn desktop. What Springline is made
  with is in `THIRD-PARTY-NOTICES.md`, which goes into the app with `LICENSE`.
- Blood's own SQLite engine can refuse a query on real data that passes in every small test, such as one over a view with
  joins. Try new SQL on a private copy of a real data file, never on the file itself.
- Blood gives a text one colour. `marked_text` in `app/parts.blood` puts one together from pieces and breaks its lines.
- Nothing in a view can scroll it. `State.follow_seek` in `app/tokens/seek.blood` does, between two turns of the loop.
- macOS lets no program press the buttons of a save panel. `save FOLDER` in `scripts/drive.sh` ends it instead, and
  names the folder itself: the panel's own answer is the folder that someone really saved to last.
- What tokens cost is worked out from `core/prices.blood` each time and never stored, so a price put right there puts the
  whole history right. Every price needs the maker's own page as its source, and the day it was looked up. A model that
  isn't in it has no price: never guess one, and say beside every sum how much is without. The app asks nobody for prices.
- The projects and models keep their colours. Only when a single one of those that show has none does `TokenPage.lend`
  give it a free one, and it goes by its name. Two or more are grey and one.
- Money is whole billionths of a dollar (`DOLLAR`), and only `money_text` and the like in `core/text.blood` write it. It is
  called "At API prices", never spent or paid. Cache reads always cost, whatever `State.measure()` says.
- What someone pays for their plans is in the settings (`plan_prices`) and nowhere else: not in Copy, a CSV or a log.
  `core/plans.blood` sets it against the tokens. A price is for each day a part of its month or year, today is a whole
  day, and nobody pays before the first reply. Never say "saved": at API prices nobody would have bought all that.
- `core/plan_prices.blood` has the makers' list prices, each with its page and the day. They are only offered. Never
  enter one without a click, and offer none where the maker has no fixed price.
- In "What your plans give you" each bar has room for 2, 4 or 8 times its plan's price, one scale for all, so that the
  marks stand below each other and never at the edge. A longer bar has a gap at its end, and the figure beside it is true.
- A picture of the main window costs up to 27 MB until macOS has it back, and any redraw takes one more or two. So
  draw that window only for what it shows: `panel_changed` in `app/main.blood` is for the panel alone, and what the Mac
  draws (toolbar, menus, settings) needs neither. `Mac.settle` gives the spares back 0.25 s after the last picture.
  Never let Blood have only two pictures to move with: twice as many then come late.
- Measure memory only in a window that is really on screen: macOS keeps more for one that is covered. `ghost` in
  `scripts/drive.sh` lays the test's window over all others, unseen, and `pictures` and `trace` count.
- A layer draws an `NSImage` later, with the Mac's appearance and not the view's: give it a plain colour, no dynamic one.
- What two looks need goes into `app/looks/drawing.blood`, not from one look's folder into another's.
