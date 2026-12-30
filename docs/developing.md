# Developing Springline

Springline is two programs in [Blood](https://github.com/anomalyco/blood), and some Objective-C for what belongs to the
Mac. New to the code, or to Blood? [reading-guide.md](reading-guide.md) goes through it file by file.

- `core/` holds the rules that every part shares: reading each agent's format, the forecast, prices, every sentence.
- `server/` is `springline`, the server and the command line. It listens on 127.0.0.1:4797 only.
  `collect/` reads the agents' files and asks for limits, `store/` is the database.
- `client/` finds the server and asks it. The command line and the app both use it.
- `app/` is the Mac app: the window, the menu bar item and its panel. It only talks to the server.
  `screens/` draws, and `mac/` holds what is the system's own: the toolbar, the menus and the settings.
- `launch/` is only the app's `main`: a package that another one uses, as `shots/` uses `app/`, can't be a program itself.
- `shots/` draws the window's screens into pictures, so that a change that shows is noticed.
- `site/` is the website, springline.fun. The app doesn't use it. See [site/README.md](../site/README.md).
- `fixtures/` holds answers in the form that each agent gives them. Every name, id, count and time is made up.

The app starts the server it carries and ends it on quitting. A server that already runs is used and left alone.

Blood is pinned in `workspace.blood`. The language still changes, so move the pin on purpose,
and with it the version in the README.

## Building

```sh
scripts/package.sh                # makes build/Springline.app
scripts/package.sh build/next     # or in another folder, while the one in build/ is open
```

Run one `blood` build at a time in this folder: a second one cancels the first.

## Checking a change

While you work, `blood check && blood test` is enough. Before a commit:

```sh
scripts/check-all.sh
```

It runs every check on made-up data, with servers of its own, and takes about 9 minutes on an M1 Max. Most of that is the
real window, which stays behind yours. It needs Python 3.14 or newer and the command line tools of
Xcode 26 or newer.

| Check | What it looks at |
| --- | --- |
| `blood lint` | What Blood's own lint warns of, such as a needless copy. Its advice doesn't stop anything |
| `blood test` | The rules, the store and the app's state |
| `scripts/check-live.py` | The real server on a made-up home folder |
| `scripts/check-first.py` | The first minute: nothing is opened before the choice, and the order changes no total |
| `scripts/check-faults.py` | Damaged files, a full disk, a locked database |
| `scripts/check-bridge.py` | Whether Blood and `app/mac/` know the same commands, values and numbers |
| `scripts/check-window.py` | The real app: its window, menus, memory and what it asks the server |
| `shots/shoot.sh` | Pictures of every screen, compared by their sums. `check-all.sh --accept` takes new ones for right |

`blood-lint.json` turns one of the lint's rules off, `silent_catch`. It wants every kind of failure named where it is
caught. Here most have one and the same answer: a broken line is counted as strange, and a file that can't be opened as
closed. So look at a new `catch { _ => … }` yourself: does someone get to know what they need to?

The pictures' sums are from macOS 27. On another version the letters differ a little, and so do the sums.

## Looking at the app without anyone's own numbers

Build it into another folder and drive it:

```sh
scripts/package.sh build/next
scripts/sample-server.py /tmp/springline-sample 4795 &
APP=build/next/Springline.app scripts/drive.sh open /tmp/springline-sample 4795
scripts/drive.sh do "menu Tokens" "wait 1" "shot /tmp/tokens.png" quit
```

`drive.sh` clicks, types and takes pictures from inside the app's own process, behind your other windows.
`scripts/drive.m` lists its commands. `scripts/first_minute.py` makes a test app that shows the first minute, with made-up
agents, in `build/first-minute-test/`.

## The icon

`app/icon/Springline.icon` holds it for light, dark, clear and tinted, and Icon Composer opens it. After a change run
`scripts/icon.sh`, which needs Xcode, and commit what it writes. Building the app needs no Xcode.

## What is odd about the agents' files

- **Codex** changed its files in late 2026. The older ones give a reply's tokens and the thread's total, and a fork
  repeats its parent's, so `core/agents/codex.blood` tells replies apart by those figures.
- **Antigravity's** are SQLite files in a form that nobody documents. `core/agents/antigravity_files.blood` says what is
  known about it. Its oldest conversations, in `.pb` files, are encrypted.
- **Devin's** come from the database of its command line tool.
- **ZCode's** come from its database too. A reply counts from its table of requests, or for the time before it had one,
  from the message.

[adding-an-agent.md](adding-an-agent.md) says what one more needs.
