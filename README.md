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
scripts/package.sh                        # makes build/Headroom.app
open build/Headroom.app
```

The app starts the server it carries and ends it on quitting. A server that already runs is used and
left alone. With the window closed the menu bar item stays; click it with the right button to quit.

## Checking a change

```sh
blood check && blood test
blood build headroom.main -o build/headroom && scripts/check-live.py build/headroom
blood build headroom.shots.main -o build/shots && shots/shoot.sh build/shots build/pictures
scripts/drive.sh open /tmp/headroom-test 4790    # the real app on data of its own
scripts/drive.sh do "click 68 109" "shot /tmp/tokens.png" quit
```

`check-live.py` runs the server against a made-up home folder. `drive.sh` clicks, types and takes
pictures from inside the app's own process; `scripts/drive.m` lists its commands.

`scripts/make-fonts.py` cuts the fonts in `app/fonts` from the Linen design system.

Blood is pinned in `workspace.blood`. Its language still changes, so move the pin on purpose.

## What leaves this Mac

One request, and only if you save an OpenCode Go key: `curl` asks OpenCode for that plan's limits.
Codex is asked through its own local server, with its own login.

## What is kept

Counts, times, model names and folder names, in `~/.headroom/headroom.db`. Prompts, replies and
email addresses are dropped on arrival. The OpenCode Go key is in Keychain.
