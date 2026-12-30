# Reading this code

This is for someone who can program and hasn't used Blood. It shows how the parts fit together, follows
one number from an agent's file to the screen, and then goes through the files in an order where each
one adds an idea or two. Every excerpt is from the code as it is now. `scripts/check-all.sh` fails when
one no longer matches its file.

## The parts

Two programs run. `springline` is the server: it reads the agents' files, asks for limits and owns the
database. `springline-app` is the window. They talk over HTTP on this Mac only.

| Folder | What it is | May it touch the outside? |
| --- | --- | --- |
| `core/` | Rules: reading each agent's format, the forecast, every sentence | No. No files, network or clock |
| `client/` | Finding the server and asking it | Yes |
| `server/` | The server and the command line | Yes |
| `app/` | The window, and the Objective-C beside it in `app/mac/` | Yes, but never the database |
| `launch/` | The app's `main`, a few lines that start what is in `app/` | No |
| `shots/` | A tool that draws the screens into pictures, for the checks | A little |

Each folder is a Blood package with one namespace. `core` is called plain `springline`, because the other
packages name it all the time: `springline.Agent` reads better than `springline.core.Agent`. The others are
`springline.client`, `springline.server`, `springline.app` and so on. A subfolder such as `server/store/` groups
files for the reader and changes nothing for the compiler.

## One reply, from a file to the screen

You ask Claude Code something. This is what happens to the tokens of its answer.

1. **Claude Code writes a line** to a `.jsonl` file under `~/.claude/projects`.
2. **`watch_files`** in `server/collect/watch.blood` looks when Springline starts and when you press Refresh, on a
   thread of its own. With "Count new tokens automatically" it looks every 10 seconds. `find_logs` finds the
   files: then only the recent ones, and all of them once a minute.
3. **`read_log`** in `server/collect/log_files.blood` reads what is new since the last position.
4. **`parse_claude_line`** in `core/agents/claude.blood` turns the line into a `Usage`: an id, a time,
   a model, a folder name and five counts. The text of the answer is dropped here.
5. **A channel** carries it as `Found.Replies` to the thread that owns the database.
6. **`save`** in `server/save.blood` stores the replies and the new reading position together.
7. **`tell_windows`** in `server/api.blood` sends `changed` to every open window.
8. **`follow_server`** in `app/link.blood` hears that, and the app asks for what it shows.
9. **`Store.ledger`** in `server/store/ledger.blood` adds up what each session used on each day with each model,
   and `PriceList.cost` in `core/cost.blood` says what that costs.
10. **`State.hear`** in `app/update.blood` puts the answer into the app's state, where `Ledger.take` keeps it.
11. **`TokenPage.sums`** in `app/tokens/sums.blood` adds up the chosen days from it, each time the page is drawn.
12. **`draw_tokens`** in `app/tokens/page.blood` draws the page, and `lines.blood` or `bars.blood` beside it the chart.

Limits take the same way, but start in `watch_limits` in `server/collect/rounds.blood`. It asks all agents at the same
time, as often as "Check limits" in the settings says, most of them through their own program.

## A reading order

### 1. `core/agent.blood`: types with a fixed set of values

```blood
@derive(Copy, Eq, Hash, std.Json, std.Variants) @std.Json(rename_all: "lowercase")
pub enum Agent {
    Claude
    Codex
```

An `enum` is a type with a fixed list of values. The code used to pass agents around as text like
`"claude"`, and a typing mistake was only noticed when something didn't work. Now the compiler finds it.

- `@derive(...)` asks the compiler to write the usual operations, here comparing and turning into JSON.
- `match` must handle every value. Add a fifth agent and the compiler lists each place where agents differ. What
  they have in common goes by `Agent.facts`, one entry for each. [Adding an agent](adding-an-agent.md) has the steps.
- A function named `Agent.id` is called as `a.id()`. That is all a method is.

The short texts (`go`, `agy`) are in people's databases already, so they can't change.
`core/wire_tests.blood` fails if one does.

### 2. `core/bounds.blood`: failures you can see

```blood
priv fn moment(at: i64) -> i64 fails { Strange } { if is_moment(at) { at } else { fail Strange {} } }
```

Blood has no exceptions that appear from nowhere. `fails { Strange }` is part of the function's type,
and a caller has to do something about it:

- `moment(at)?` passes the failure on to its own caller.
- `value ?? other` uses something else instead.
- `catch { ... }` handles it here.

This file matters more than it looks. Blood stops a program when a sum overflows, so one absurd number in
a file could end the server at every start. Everything that other programs wrote is checked here first.

### 3. `core/agents/claude.blood`: reading someone else's format

```blood
    let message = from.opt_field("message")? ?? fail Strange {}
    let model = message.str_or("model", "")?
    if model == "<synthetic>" { return .None }
    let id = from.str_or("requestId", "")?
    if id == "" { fail Strange {} }
```

`Option<T>` is either `.Some(value)` or `.None`, and Blood has no null. The function gives three
different answers, and the difference is the point: `.Some` is a reply, `.None` is a line that isn't one,
and a failure is a reply that couldn't be read. Only the last is reported, on the agent's own page.

Read `codex.blood`, `opencode.blood` and `antigravity.blood` next. They do the same job for formats that
have little in common, so they are four plain files with one result type and no framework over them.

### 4. `core/forecast.blood`: a rule with no surroundings

```blood
    let at_reset = used / elapsed
    let early = at_reset > 100.0
```

This decides whether a limit lasts. The time comes in as a number, because `core/package.blood` says
`caps: []`: nothing in the package can read a clock or a file, and the compiler enforces it. So every rule
here can be tested with plain values. `core/forecast_tests.blood` shows how, and its last test tries
random inputs.

### 5. `server/collect/log_files.blood`: what a function needs, and who owns what

```blood
priv fn read_log(
    source: springline.Agent, log: Log, from: CursorRow, until: u64, out: std.sync.Channel<Found>
) -> CursorRow needs { std.sys.Fs, std.sys.Clock } fails { std.sys.IoError } {
```

You can read what this does to the world from its first lines: it uses files and the clock, and it can
fail with a file error. `needs` is checked like the rest of a type, so nothing touches the network unseen.

```blood
    let fd = std.sys.Fs.open(log.path, std.sys.OpenHow.Read)?
    defer std.sys.Fs.close_quiet(move fd)
```

Three ideas about ownership meet here:

- A plain argument is lent: the function may look at it and not keep it. To keep it, it calls `.clone()`.
- `mut` lets the function change the caller's value. It is written at the call too: `mut codex`.
- `move` hands the value over for good. An open file must be handed to something that closes it, or the
  program doesn't compile. `defer` runs that at the end, however the function ends.

`take_lines` keeps a line that is still being written for the next look, by moving the position only past
whole lines.

### 6. `server/collect/watch.blood` and `found.blood`: threads that don't share data

```blood
priv enum Found {
    /// What an agent said at `at` about its limits.
    Limits { source: springline.Agent, at: i64, told: springline.Status }
    /// Replies read from an agent's own files, with how far the reading got.
    Replies { source: springline.Agent, usages: Vec<springline.Usage>, cursor: CursorRow }
```

Asking Codex takes seconds and a first look through all files takes minutes. Both run on their own
threads, and only send `Found` values through a channel. One thread owns the database, so no two can
write at once. The one thing that is shared, `Wanted`, sits behind a lock.

### 7. `server/store/`: SQL that can't be injected

```blood
    let is_new = sql"""
        INSERT OR IGNORE INTO agent_session (source_id, session, project, change)
        VALUES (${source.id()}, $session, $project, ${Store.last_change()? + 1})
        """.exec()? > 0
```

This looks like putting text together, but `sql"..."` sends `$session` as a value beside the query.
`schema.blood` holds the migrations. One that has run is never edited: the next change gets a new number.

In `save.blood`, `sql.tx_write` saves the replies and the position of the reading together or not at all.
A crash in between can then neither lose replies nor count them twice. In `replies.blood`,
`ON CONFLICT (id)` makes a reply that arrives by two ways count once.

Each saved reply also gives its day a new number in `ledger_day`. The app says which number it has seen, and gets
everything from the earliest day on that has a higher one. So a reply from last month that is found today still
reaches the Tokens page, and usually only today is sent.

### 8. `server/serve.blood` and `api.blood`: handing in the real world

`needs` says what a function uses. `provide` decides what it gets:

```blood
            provide {
                sql.sqlite.Open("${site.dir}/springline.db", busy_ms: LOCK_WAIT_MS)
                http.SseHub.Memory(http.SseHubConfig {})
            } {
```

The sample numbers that someone can look around with come from the same server with `sql.sqlite.Memory` in that place, see
`server/sample.blood` and `app/samples.blood`. The tests run the same functions with a database in memory and a clock
that stands still. Look at the first lines of any test in `server/store_tests.blood`: nothing in the store knows the
difference.

### 9. `app/messages.blood`, `state.blood` and `update.blood`: one way round

```blood
pub fn State.on(mut s: State, move msg: Msg, mut cmds: ui.Cmds<Msg>) {
```

The window works in a circle. `State` is everything it knows. The screens draw from it and change nothing.
A click becomes a `Msg`, and `State.on` is the only place that says what a message changes. What came from
the server goes through `State.hear`. Neither talks to anyone: a wish for the server is put in `s.asks`, one
for the Mac in `s.errands`. The main loop in `app/main.blood` sends both on. `link.blood` asks the server
on its own threads, and `mac_side.blood` runs the errands.

That is why `app/state_tests.blood` can test a switch that the server refused without a window or a server.

### 10. `app/screens/`: drawing

```blood
pub fn draw_window(mut v: ui.View<Msg>, s: State) {
```

The whole window is described again each time something changes, and Blood works out what is different.
`v.row` and `v.col` place things beside or under each other, and the `{ mut v => ... }` after them says what
goes inside. The text in the first place, such as `"root"`, is a name that lets Blood recognise the same
thing next time. Start with `window.blood`, then `agent.blood`. The small shared parts are in
`app/parts.blood`, the colours and sizes in `app/palette.blood`.

The Tokens page has a folder of its own, `app/tokens/`. `choice.blood` holds what someone chose and what each
click does to it, `sums.blood` adds up, `words.blood` says it, and each part of the page has a file: `year`,
`lines`, `bars`, `day`, `limits`, `groups`, `flow`, `sessions` and `habits`. The app has the whole ledger in
memory, a few thousand entries, so dragging over the year asks the server nothing. Only what goes by the hour
is asked for day by day, and `minutes.blood` keeps it: the timeline, a day's hours, a session's blocks, and
the days before up to the same time as now. `curve.blood` puts a smooth line through values without inventing
a hill or a dip, and is short enough to read first.

The first minute with Springline has a folder too, `app/first/`. `first.blood` holds its steps, `found.blood` draws whom
Springline found, `reading.blood` the first reading and the look back, `arch.blood` the mark that fills, and `words.blood`
says it all. Before the choice on its first page the server only looks whether folders and apps are there.
`scripts/check-first.py` watches the made-up files to prove it.

### 11. `app/overview.blood`, `app/looks.blood` and `app/looks/`: one content, several looks

```blood
priv fn limits_page(mut v: ui.View<Msg>, s: State, pal: Palette, room: Room, view: Overview) {
```

The limits can be drawn in more than one look. What there is to say is the same in all of them, so it is worked
out once: `State.overview` turns the state into plain words and parts of a whole, and `app/overview_tests.blood`
tests it without drawing anything. A look gets that `Overview` and decides only where things go.
`looks.blood` is the one place that knows which looks there are. Each has a folder in `app/looks/`; read
`classic/` first.

How the figures arrive when the panel or the window opens is shared too: `app/arrive.blood` lets one part follow
the other, and `app/arrive_tests.blood` measures the bars in every picture until they stand on their values.

### 12. `app/native.blood` and `app/mac/`: what Blood can't do

```blood
pub extern service Mac {
    fn rest(ms: u32) = "springline_rest"
```

Blood draws the page. The toolbar, the menus, the settings and the menu bar item are Apple's own,
written in Objective-C. This file lists the C functions that Blood may call, and `app/mac/springline_mac.h`
explains each one. Start in that header, then read `window.m`. `blood_views.m` is the only file that relies on
Blood's private classes. If a new Blood changes them, the log says so and that file is the one to mend.

The two sides exchange text: the app sends its state as JSON, and a click comes back as a line such as
`by model`, which `State.read` in `app/chrome.blood` turns into a `Msg`. All of those lines are listed in
`app/mac/commands.h`. `scripts/check-bridge.py` fails when one side knows a line that the other doesn't.

A test can't put anything in the place of an extern service like `Mac`. So the lines come through `app/menus.blood`, an
ordinary service with two layers: `Menus.Live` asks `Mac`, and `Menus.Played` in `app/menus_tests.blood` has a list.

One setting never crosses over: whether to start with only the menu bar icon. macOS keeps it for the app, and
`start.m` reads it before the first window, long before the server could answer. Opening at login is kept by macOS too:
`login.m` asks for it and says how it stands. `flight.m` is the arch's way up to the menu bar, in a window of its own.

The app's icon is no code but a drawing in `app/icon/`: three shapes and their colours. `scripts/icon.sh`
compiles it, and `scripts/package.sh` only copies the result.

## Who may use what

`pub` is for other packages. `priv` on a function or a type keeps it inside its package. A method, whose name
has a dot, would then be hidden from the other files of its own package too, so those are `pub`, and so is a
type that has such methods.

## Trying things

- `blood test -k limit` runs the tests with that word in their name.
- `blood show springline.forecast` prints a function, and `--callers` who uses it.
- `blood guide language`, `effects` and `ownership` explain the language in more depth.
- Break something on purpose, such as `elapsed < 0.1` in `core/forecast.blood`, and see which test notices.
- `scripts/check-all.sh` runs everything. The app you use and its data are never touched by it.
