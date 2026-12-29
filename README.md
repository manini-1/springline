# Springline

What is left on every AI plan, and where your tokens go. A Mac app with its own local server,
written in [Blood](https://github.com/anomalyco/blood). No analytics, no tracking and no account.

New to the code, or to Blood? Start with [docs/reading-guide.md](docs/reading-guide.md).

- `core/` holds the rules that every part shares: reading each agent's format, the forecast, every sentence.
- `server/` is `springline`, the server and the command line. It listens on 127.0.0.1:4777 only.
  `collect/` reads the agents' files and asks for limits, `store/` is the database.
- `client/` finds the server and asks it. The command line and the app both use it.
- `app/` is the Mac app: the window, the menu bar item and its panel. It only talks to the server.
  `screens/` draws, and `mac/` holds what is the system's own.
- `shots/` draws the window's screens into pictures, so that a change that shows is noticed.
- `fixtures/` holds answers in the form that each agent gives them. Every name, id, count and time is made up.

```sh
scripts/package.sh                        # makes build/Springline.app, or in the folder you name
open build/Springline.app
```

The app starts the server it carries and ends it on quitting. A server that already runs is used and
left alone. With the window closed the menu bar item stays; click it with the right button to quit.

The first time, Springline shows which agents it found on this Mac and waits. It opens none of their files before you
choose what it may read. Then it reads this week first and the rest of your history after that.

## Checking a change

```sh
scripts/check-all.sh
```

This runs every check in about a minute and a half, on made-up data and with servers of its own. It needs
Python 3.14 or newer and Xcode's command line tools. While you work, `blood check && blood test` is enough.

| Check | What it looks at |
| --- | --- |
| `blood test` | The rules, the store and the app's state |
| `scripts/check-live.py` | The real server on a made-up home folder |
| `scripts/check-first.py` | The first minute: nothing is opened before the choice, and the order changes no total |
| `scripts/check-faults.py` | Damaged files, a full disk, a locked database |
| `scripts/check-bridge.py` | Whether Blood and `app/mac/` know the same commands, values and numbers |
| `scripts/check-window.py` | The real app: its window, menus and what it asks the server |
| `shots/shoot.sh` | Pictures of every screen. `check-all.sh --accept` takes new ones for right |

To try the first minute, `scripts/first_minute.py` makes a test app with made-up agents in `build/first-minute-test/`.

To look at the app yourself without anyone's own numbers, build it into another folder and drive it:

```sh
scripts/package.sh build/next
scripts/sample-server.py /tmp/springline-sample 4795 &
APP=build/next/Springline.app scripts/drive.sh open /tmp/springline-sample 4795
scripts/drive.sh do "menu Tokens" "wait 1" "shot /tmp/tokens.png" quit
```

`drive.sh` clicks, types and takes pictures from inside the app's own process, behind your other windows.
`scripts/drive.m` lists its commands.

The page is drawn by Blood. The toolbar, the menus and the settings beside it are the
system's own, from `app/mac`.

Blood is pinned in `workspace.blood`. Its language still changes, so move the pin on purpose.

## What leaves this Mac

Springline sends a request of its own only where you save a key for it, which it keeps in Keychain. macOS's own
`curl` then asks. For the others it asks the agent's own program, which uses its own login and contacts its maker:

| Agent | How its limits are asked |
| --- | --- |
| Codex | `codex app-server`, which asks OpenAI |
| Claude Code | a `get_usage` request to `claude`, which asks Anthropic. No prompt is sent |
| Antigravity | `agy usage --json`, which asks Google |
| OpenCode Go | with your Go key at opencode.ai |
| ZCode | with the key of your GLM Coding Plan, at the site you say it is from: api.z.ai or open.bigmodel.cn |

All of them are asked at the same time, every 5 minutes. "Check limits" in Settings makes that anything from 2
minutes to an hour, or only when you press Refresh. Asked too often, an agent can stop answering for a while. One
that gives no answer sits out the next rounds, for up to an hour.

Springline never reads an agent's login. `get_usage` is experimental, so it can stop working.
So can ZCode's limits: Z.ai's own usage plugin asks that address, but Z.ai doesn't document it.

Tokens are counted from the agents' own files on this Mac. Antigravity's are SQLite files in a form
that nobody documents. `core/agents/antigravity_files.blood` says what is known about it, and a file that doesn't fit
shows as an error on its page. Its oldest conversations, in `.pb` files, are encrypted and can't be counted.

The first run reads every file there is, and after that only what is new in them. That happens when
Springline starts and when you press Refresh on the Tokens page. In Settings you can have it look every 10
seconds instead.

Devin's tokens come from the database of its command line tool, in a form that isn't documented either. Its cloud
agents leave no counts on this Mac, and its limits only show in Devin itself, so Springline has neither.
ZCode's come from its database too, which nobody documents. A reply counts from its table of requests, or for
the time before it had one, from the message.

Codex's files changed their form in late 2026. The older ones give a reply's tokens and
the thread's total, and a fork repeats its parent's, so `core/agents/codex.blood` tells replies apart by
those figures.

## Names and icons

Claude, Codex, OpenCode, Antigravity, Devin and ZCode belong to their makers, who have nothing to do with Springline.
Their icons aren't in this repository: macOS gives them from the apps on your Mac. Without the app you see a letter.

Springline's own icon is `app/icon/Springline.icon`, for light, dark, clear and tinted. Icon Composer opens it. After
a change run `scripts/icon.sh`, which needs Xcode, and commit what it writes.

The menu bar shows the icon and what is left: `+18%` means that 18% of the limit is left. A warning sign
means that it runs low, a filled one that it is used up. The tooltip has the words.

"Limits show" in Settings decides whether everything counts what is used or what is left. With "Used" the menu bar
says `82%`, without the plus. "Auto" lets each look choose, and the menu bar shows what is left.

"Start with only the menu bar icon" in Settings opens Springline without its window and without a Dock icon.
To see the window, click the icon and choose Open Springline, or open the app again.

An agent's name opens a page of its own: its limits, its tokens by project or model, and where those numbers come from,
with the switch and the key. That last part comes first when the agent is off or something is wrong. The arrow in the
toolbar, Command-[ or Escape leads back.

The Tokens page shows a year of days, each as large as what was used on it. Click a day or a month, or drag over some
days, and everything below is about those. A click on an agent, a project or a model looks only at that. Escape takes
the last step back. The chart shows lines, bars or a table. In the lines a day that isn't over is dashed, and pointing
at a name brings its line forward. The chart counts tokens, their cost, sessions or replies. Tokens are new ones, until "Count
cache reads" at the top adds what was read again from the cache, for the whole page and the agents' own pages. When
today is among the days, the ones before count up to the same time of day. A single day shows its hours, or its
sessions on a timeline, where a click opens one in the list below. File > Export as CSV… saves what the page shows. A
session's length goes from its first reply to its last one on each day, pauses included, so it isn't the time that you
worked.

A limit says how far away its reset is, such as "Resets in 2 days". Point at it for the exact time, or open it.

In Classic's window and panel the mark on a bar is where an even pace would be now. The slim line up to it is
your headroom, and what is past it is amber. A limit that runs out before its reset says when, at the tip of its
bar.

"What your plans give you" sets what you pay for your plans against what their tokens would cost at API prices, for the
days that show. Enter what you pay under Agents in the settings, per month or per year. Springline offers the maker's list
price where it knows the plan, and enters nothing by itself. "Add an Earlier Price" is for a change of plan. An agent's
own page says when its plan has paid for itself this month. Only the tokens on this Mac count, not the website, the phone
or another computer. What you enter stays in the settings on this Mac.

"At API prices" is what the tokens would cost at the prices that the models' makers ask for their API. It isn't what you
paid: with a plan you pay for the plan. The small "i" beside it opens the prices that count, each with its source and the
day it was looked up, and the models that no price is known for. The prices are part of the app, in `core/prices.blood`.
Springline never asks for them over the network.

## What is kept

Counts, times, plan names, model names and folder names, in `~/.springline/springline.db`, with the ids of sessions
and replies, and which files were read and how far. Tokens stay there for good, also
when an agent deletes its own files. Readings of the limits go after 40 days. Prompts, replies and
email addresses are dropped on arrival. The keys you save are in Keychain.
