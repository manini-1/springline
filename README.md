# Headroom

What is left on every AI plan, and where your tokens go. A Mac app with its own local server,
written in [Blood](https://github.com/anomalyco/blood). It sends nothing anywhere: no analytics, no
tracking, and no account.

- `core/` holds what every part shares: the parsers for each agent, the forecast and every sentence.
- `server/` is `headroom`, the server and the command line. It listens on 127.0.0.1:4777 only.
- `client/` finds the server and asks it. The command line and the app both use it.
- `app/` is the Mac app: the window, the menu bar item and its popover. It only talks to the server.
- `shots/` draws the window's screens into pictures, for comparing them with the design.
- `fixtures/` holds answers in the form that each agent gives them. Every name, id, count and time is made up.

```sh
scripts/package.sh                        # makes build/Headroom.app, or in the folder you name
open build/Headroom.app
```

The app starts the server it carries and ends it on quitting. A server that already runs is used and
left alone. With the window closed the menu bar item stays; click it with the right button to quit.

## Checking a change

```sh
blood check && blood test
blood build headroom.server.main -o build/headroom && scripts/check-live.py build/headroom
blood build headroom.shots.main -o build/shots && shots/shoot.sh build/shots build/pictures
scripts/drive.sh open /tmp/headroom-test 4790    # the real app on data of its own
scripts/drive.sh do "menu Tokens" "shot /tmp/tokens.png" quit
```

`check-live.py` runs the server against a made-up home folder. `drive.sh` clicks, types and takes
pictures from inside the app's own process; `scripts/drive.m` lists its commands.

The page is drawn by Blood. The toolbar, the sidebar, the menus and the settings window are the
system's own, from `app/mac`. To look at all of it without anyone's own numbers, start
`node scripts/sample-server.mjs /tmp/headroom-sample 4795` and open the app on that folder and port.

Blood is pinned in `workspace.blood`. Its language still changes, so move the pin on purpose.

## What leaves this Mac

Headroom sends one request of its own, and only if you save an OpenCode Go key: `curl` asks OpenCode
for that plan's limits. For the others it asks the agent's own program, which uses its own login and
contacts its maker:

| Agent | How its limits are asked | When |
| --- | --- | --- |
| Codex | `codex app-server`, which asks OpenAI | every 2 minutes |
| Claude Code | a `get_usage` request to `claude`, which asks Anthropic. No prompt is sent | every 10 minutes |
| Antigravity | `agy usage --json`, which asks Google | only when you press Refresh |

Headroom never reads an agent's login. `get_usage` is experimental, so it can stop working.

Tokens are counted from the agents' own files on this Mac. Antigravity's are SQLite files in a form
that nobody documents. `core/agy_files.blood` says what is known about it, and a file that doesn't fit
shows as an error in Sources. Its oldest conversations, in `.pb` files, are encrypted and can't be counted.

The first run reads every file there is, and after that only what is new in them. Codex's files changed
their form in late 2026. The older ones give a reply's tokens and the thread's total, and a fork repeats
its parent's, so `core/codex.blood` tells replies apart by those figures.

## What is kept

Counts, times, model names and folder names, in `~/.headroom/headroom.db`. Tokens stay there for good, also
when an agent deletes its own files. Readings of the limits go after 40 days. Prompts, replies and
email addresses are dropped on arrival. The OpenCode Go key is in Keychain.
