# Springline

**What is left on every AI plan, and where your tokens go.** A Mac app that lives in your menu bar.
Have a look at it on [springline.fun](https://springline.fun).

You pay for a plan, and the plan has limits: so much in five hours, so much in a week. Springline shows them all in one
place, says which one runs out before it resets, and counts where your tokens went.

- **Six agents:** Claude Code, Codex, OpenCode, Antigravity, Devin and ZCode.
- **One glance:** the icon in the menu bar says `+18%`, and that is what's left of your tightest limit.
- **A forecast:** "Codex runs out in about 30 minutes, two hours before it resets."
- **Your whole history:** by day, project, model and session, and what it would have cost at API prices.
- **On your Mac:** no account, no analytics, nothing sent to us. See [what leaves this Mac](#what-leaves-this-mac).

<p align="center">
<picture>
  <source media="(prefers-reduced-motion: reduce) and (prefers-color-scheme: dark)" srcset="docs/pictures/panel-dark.webp">
  <source media="(prefers-reduced-motion: reduce)" srcset="docs/pictures/panel-light.webp">
  <source media="(prefers-color-scheme: dark)" srcset="docs/pictures/panel-loop-dark.webp">
  <img src="docs/pictures/panel-loop-light.webp" width="520" alt="A click on the menu bar icon, and the panel springs out of it: a bar for each limit of each agent, with a mark where an even pace would be, and when it resets. One limit runs out in 31 minutes. A second click takes it back.">
</picture>
</p>

All the numbers in the pictures are made up, and the agents have letters where the app shows their own icons. In the
moving one the app is the real one at its real speed. The desktop, the strip of menu bar and the pointer around it are
drawn.

## A look around

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/pictures/tokens-dark.webp">
  <img src="docs/pictures/tokens-light.webp" alt="The Tokens page: a year of days, each square as large as what was used on that day, and below it the figures and lines for the chosen week.">
</picture>

**Tokens.** A year of days, each as large as what you used on it. Click a day or drag over some, and everything below is
about those: the agents, projects, models and sessions, and what they come to at API prices. File > Export as CSV… saves
what the page shows.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/pictures/limits-dark.webp">
  <img src="docs/pictures/limits-light.webp" alt="The Limits page: each agent's limits with bars, and one of them opened onto a chart of how it was used and where it leads.">
</picture>

**Limits.** The mark on a bar is where an even pace would be now. The slim line up to it is your headroom, and what is
past it is amber. Open a limit to see how you got there and where it leads.

| Classic | Air | Instrument | Companion |
| --- | --- | --- | --- |
| <img src="docs/pictures/look-classic.webp" alt="Classic: a card of bars for each agent"> | <img src="docs/pictures/look-air.webp" alt="Air: each agent floats as high as what is left"> | <img src="docs/pictures/look-instrument.webp" alt="Instrument: a gauge with a needle, and small ones below it"> | <img src="docs/pictures/look-companion.webp" alt="Companion: round pebbles, as large as what is left"> |

**Four looks.** They say the same things, and you change between them in the settings.

## Installing it

There is no finished download yet, so you build it yourself. You need a Mac with Apple silicon, macOS 15 or newer and
the command line tools of Xcode 26 or newer (`xcode-select --install`). It was made and tested on macOS 27.

Springline is written in [Blood](https://github.com/anomalyco/blood), a young language. This is how its makers install
it:

```sh
curl -fsSLO https://github.com/anomalyco/blood/raw/HEAD/tools/install/install.sh && sh install.sh
export PATH="$HOME/.blood/bin:$PATH"
```

Springline needs exactly Blood 0.0.26, and the installer brings the newest. So this gets that version too, beside the
other, and builds the app:

```sh
blood toolchain install 0.0.26
git clone https://github.com/manini-1/springline.git
cd springline
scripts/package.sh
open build/Springline.app
```

You can move `build/Springline.app` to your Applications folder.

The first time, Springline shows which agents it found and waits. It opens none of their files before you choose what it
may read. Then it reads this week first, and the rest of your history after that.

You can also look around with sample numbers before you decide, there or later from the Help menu. They are made up on
the spot and kept in memory only. A line below every page says so, and one click leads back to your own.

To remove it, quit it, throw the app away and delete the folder `~/.springline`. Keys that you saved are in Keychain
Access, under names that begin with `springline`.

## What leaves this Mac

Nothing goes to us. We run no server that Springline talks to, and there are no analytics, no crash reports and no check
for updates. The app has a small server of its own on your Mac. It listens on `127.0.0.1:4797`, which only your Mac can
reach, and wants a token there.

To know your limits, somebody has to ask the makers:

| Agent | Who asks, and how | How official that is |
| --- | --- | --- |
| Codex | Codex itself: `codex app-server`, which asks OpenAI | A part of Codex, and documented |
| Claude Code | Claude Code itself: a `get_usage` request, which asks Anthropic. No prompt is sent | A part of Claude Code, marked experimental |
| Antigravity | Antigravity itself: `agy usage --json`, which asks Google | A command of its own |
| OpenCode Go | macOS's `curl`, with a Go key that you save, at opencode.ai | OpenCode's own address for it |
| ZCode | macOS's `curl`, with the key of your GLM Coding Plan, at api.z.ai or open.bigmodel.cn | Z.ai's own plugin asks there, but it isn't documented |
| Devin | Nobody. Its limits only show in Devin itself | |

Springline never reads an agent's login. The first three use their own, and the keys that you save are in Keychain.
OpenCode Go and ZCode are only asked once you save a key.

Codex, Claude Code and Antigravity are their makers' programs, and may send statistics of their own when they start.
Springline asks two of them not to, each time with their maker's own switch and without changing your settings:
[`CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC`](https://code.claude.com/docs/en/env-vars) for Claude Code, and
[`analytics.enabled=false`](https://learn.chatgpt.com/docs/config-file/config-advanced) for Codex. With the first one we
saw Claude Code no longer reach the logging service that it uses otherwise. Antigravity has no such switch, only a
setting that you can change there yourself.

They are asked every 5 minutes. In the settings you can make that anything from 2 minutes to an hour, or only when you
press Refresh. An agent that is asked too often can stop answering for a while, so one that gives no answer is left out
of the next rounds.

A link that you click opens in your browser.

## Where the numbers come from

**Tokens** are counted from the files that the agents keep on this Mac. No maker promises that their form stays the
same. Antigravity, Devin and ZCode don't document theirs at all, and a file that doesn't fit shows as an error instead
of a wrong number. Not everything can be counted:

- What you use on a website, a phone or another computer isn't on this Mac.
- Antigravity's oldest conversations are encrypted.
- Devin's cloud agents leave no counts here.

A reply is counted once, even when a session was copied, continued or split. Tokens are new ones, until "Count cache
reads" adds what was read again from the cache.

**At API prices** is what the tokens would cost at the prices that the models' makers ask for their API. It isn't what
you paid. Each price is in [`core/prices.blood`](core/prices.blood) with the maker's own page and the day it was looked
up. A model without a known price gets none, and the app says how much is missing. It never asks for prices over the
network, so they can be out of date.

**What your plans give you** sets that against what you pay, once you enter it. Your prices stay in the settings on
this Mac.

**The forecast** goes on at the pace of the current window. It is an estimate, and early in a window it says so.

## What is kept

Counts, times, and the names of plans, models and folders, in `~/.springline/springline.db`, with the ids of sessions
and replies, and which files were read and how far. Tokens stay there for good, also when an agent deletes its own
files. Readings of the limits go after 40 days. Prompts, replies and email addresses are dropped on arrival.

## What it takes from your Mac

| | |
| --- | --- |
| Memory with only the icon | 21 MB, and about 30 MB once the window was open |
| Memory with the panel open | 46 MB |
| Memory with the window open | 57 MB on the Tokens page, and up to about 120 MB for a moment, when the settings open or close |
| Processor with only the icon, no agent working | about 4 seconds an hour, or 10 with "Count new tokens automatically" |
| Processor with only the icon, while agents work | about 16 seconds an hour with "Count new tokens automatically", and about 10 more for the agents' own programs, which it starts to ask for limits |
| From the click to the panel's first picture | 0.1 seconds |
| Reading a history for the first time | 95,000 replies, about 1 GB of files, in 9 seconds |
| On the disk | 16 MB, and the data beside it |

Measured on 30 December 2026 on an M1 Max with 32 GB and macOS 27.3.1, with a made-up history of 95,000 replies from
four agents. Memory is what Activity Monitor shows, the app and its server together. The limits were checked every 5
minutes. The processor time without agents is from half an hour of that, doubled. It depends on what else the Mac does:
on another evening the same test took less than half. The one while agents work is from 40 minutes of one real day with
three agents, taken up to an hour, so yours will differ. That was the day before, with an older version of Blood that
took a little more in every test here.

## What hasn't been tried

- macOS 15 to 26. It is built for them, but it has only run on macOS 27.
- A second display.
- VoiceOver with somebody listening. Everything has a name for it, and the checks read those names, but nobody has used
  the app that way yet.
- The limits of ZCode with a real key.

If you try one of them, [tell us](../../issues) how it went.

Macs with an Intel processor aren't supported.

## Good to know

- **The menu bar.** A warning sign means that a limit runs low, a filled one that it is used up. The tooltip says it in
  words. "Limits show" in the settings makes everything count what is used instead of what is left.
- **Less in the Dock.** "Start with only the menu bar icon" opens it without a window. Quit with a right click on the
  icon.
- **A session's length** goes from its first reply to its last on each day, pauses included. It isn't your working time.
- **Agents' pages.** Click an agent's name for its limits, its tokens and where those numbers come from.

## Reading and changing the code

[docs/developing.md](docs/developing.md) says how the parts fit together and how to check a change.
[docs/reading-guide.md](docs/reading-guide.md) is for you if you have never seen Blood.
[docs/adding-an-agent.md](docs/adding-an-agent.md) is for an agent that is missing here, and
[CONTRIBUTING.md](CONTRIBUTING.md) for sending something back. [docs/how-it-was-made.md](docs/how-it-was-made.md) tells
the story: the panel, the memory, and what was thrown away.

Springline was made by Mosab Anini together with Claude, Anthropic's model, which wrote most of the code. The commits
name it as co-author.

## Names, icons and licence

Springline is not affiliated with Anthropic, OpenAI, Google, Cognition, Z.ai or the makers of OpenCode, and none of them
has approved it. Claude, Codex, Antigravity, Devin, ZCode and OpenCode are their makers' names. Their icons aren't in
this repository: macOS gives them from the apps on your Mac.

[MIT](LICENSE) © 2026 Mosab Anini. What others wrote is named in [THIRD-PARTY-NOTICES.md](THIRD-PARTY-NOTICES.md).
