# Springline

**What is left on every AI plan, and where your tokens go.** A Mac app that lives in your menu bar.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/pictures/panel-dark.webp">
  <img src="docs/pictures/panel-light.webp" width="380" align="right" alt="The menu bar panel: a bar for each limit of each agent, with a mark where an even pace would be, and when it resets. One limit runs out in 30 minutes.">
</picture>

You pay for a plan, and the plan has limits: so much in five hours, so much in a week. Springline shows them all in one
place, says which one runs out before it resets, and counts where your tokens went.

- **Six agents:** Claude Code, Codex, OpenCode, Antigravity, Devin and ZCode.
- **One glance:** the icon in the menu bar says `+18%`, and that is what's left of your tightest limit.
- **A forecast:** "Codex runs out in about 30 minutes, two hours before it resets."
- **Your whole history:** by day, project, model and session, and what it would have cost at API prices.
- **On your Mac:** no account, no analytics and no server of ours. See [what leaves this Mac](#what-leaves-this-mac).

The pictures here show made-up numbers, and letters where the app shows each agent's own icon.

<br clear="right">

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
Xcode's command line tools (`xcode-select --install`). It was made and tested on macOS 27.

Springline is written in [Blood](https://github.com/anomalyco/blood), a young language. This is how its makers install it:

```sh
curl -fsSLO https://github.com/anomalyco/blood/raw/HEAD/tools/install/install.sh && sh install.sh
export PATH="$HOME/.blood/bin:$PATH"
```

Springline needs exactly Blood 0.0.21. `workspace.blood` says so, and Blood fetches that version by itself. Then:

```sh
git clone https://github.com/manini-1/springline.git
cd springline
scripts/package.sh
open build/Springline.app
```

You can move `build/Springline.app` to your Applications folder.

The first time, Springline shows which agents it found and waits. It opens none of their files before you choose what it
may read. Then it reads this week first, and the rest of your history after that.

You can also look around with sample numbers before you decide, there or later from the Help menu. They are made up on the
spot and kept in memory only. A line below every page says so, and one click leads back to your own.

To remove it, quit it, throw the app away and delete the folder `~/.springline`. Keys that you saved are in Keychain
Access, under names that begin with `springline`.

## What leaves this Mac

Nothing goes to us, because there is no us to send it to: no server, no analytics, no crash reports, no check for
updates. Springline's own server listens on `127.0.0.1:4797`, which only your Mac can reach, and wants a token there.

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
[`analytics.enabled=false`](https://learn.chatgpt.com/docs/config-file/config-advanced) for Codex. With the first one we saw
Claude Code no longer reach the logging service that it uses otherwise. Antigravity has no such switch, only a setting
that you can change there yourself.

They are asked every 5 minutes. In the settings you can make that anything from 2 minutes to an hour, or only when you
press Refresh. An agent that is asked too often can stop answering for a while, so one that gives no answer sits out the
next rounds.

A link that you click opens in your browser.

## Where the numbers come from

**Tokens** are counted from the files that the agents keep on this Mac. No maker promises that their form stays the
same. Antigravity, Devin and ZCode don't document theirs at all, and a file that doesn't fit shows as an error instead of
a wrong number. Not everything can be counted:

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

Counts, times, and the names of plans, models and folders, in `~/.springline/springline.db`, with the ids of sessions and
replies, and which files were read and how far. Tokens stay there for good, also when an agent deletes its own files.
Readings of the limits go after 40 days. Prompts, replies and email addresses are dropped on arrival.

## Good to know

- **The menu bar.** A warning sign means that a limit runs low, a filled one that it is used up. The tooltip says it in
  words. "Limits show" in the settings makes everything count what is used instead of what is left.
- **Less in the Dock.** "Start with only the menu bar icon" opens it without a window. Quit with a right click on the icon.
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
has approved it. Claude, Codex, Antigravity, Devin, ZCode and OpenCode are their makers' names. Their icons aren't in this
repository: macOS gives them from the apps on your Mac.

[MIT](LICENSE) © 2026 Mosab Anini. What others wrote is named in [THIRD-PARTY-NOTICES.md](THIRD-PARTY-NOTICES.md).
