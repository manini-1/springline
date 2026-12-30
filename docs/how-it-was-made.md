# How it was made

Springline is a small Mac app with a panel that springs out of the menu bar. It is written in a language that few people
have used, and Claude wrote most of it while one person, Mosab Anini, decided what it should be. This page is for
developers who know neither Blood nor Mac apps and want to know how such a thing is made: what was hard, what went
wrong, and what we'd do again.

It was called Headroom until the end of December 2026, so the older commits say that. Every commit here is linked, and
the figures are from the commits or were measured on an M1 Max with macOS 27.

## Why Blood, and what it couldn't do

[Blood](https://github.com/anomalyco/blood) compiles to native code, has no garbage collector and brings a server, SQL
and a user interface that draws with the graphics chip. One language could do the rules, the server and the pictures.
Two of its ideas shaped the code:

- **A function says what it needs.** `needs { std.sys.Fs }` in its first line means that it touches files. `core/` has
  no such line for files, network or clock, so all of its rules can be tested without a Mac around them.
- **An overflow ends the program.** That is safe, and it was a problem at once: one reset time in milliseconds instead
  of seconds stopped the server, and since the time was stored, it stopped again after every start. Now everything that
  another program wrote goes through one file, [`core/bounds.blood`](../core/bounds.blood)
  ([1752607](../../../commit/1752607)).

The first window was drawn by Blood alone, down to the sidebar, and it looked like a website in a frame. A Mac app has a
toolbar, menus and sheets that people use without thinking. Blood has none of them, so they are AppKit, in Objective-C,
one file for each part ([c911cff](../../../commit/c911cff)). Blood still draws the page. What that costs us is
[`blood_views.m`](../app/mac/blood_views.m): the one file that knows how Blood builds its windows inside, which Blood
doesn't promise to keep. If that changes, a line in the log says so.

## The panel that springs out

![Eight moments of the panel opening: the icon leaves the menu bar, a small drop grows into the panel, the words come up
row by row, and the bars fill](pictures/panel-opens.webp)

Most panels appear. This one grows out of its own icon, and closing takes it back ([58e9d86](../../../commit/58e9d86)).
The pictures above are the real app with made-up numbers, and the times count from the first one. The moving picture in
the [README](../README.md) is filmed from the real app too, at its real speed. What is drawn there is only what is
around it: the desktop, the strip of menu bar and the pointer.

- **Three windows take part.** One has the words, on glass. One above it has only the flying icon, and one below it the
  shadow, because both reach out of the panel ([`stage.m`](../app/mac/stage.m)).
- **Springs, not curves.** Width, height and the icon's place each have a spring with a speed of its own. A click
  halfway gives the springs a new goal and they turn around where they are. With a fixed curve that would be a jump.
- **Closing is quicker, and it doesn't swing.** Opening may be fun to watch, but whoever closes it wants to go on
  working.
- **Then the bars fill, one after the other.** The figure beside each is right from the first moment: nobody should have
  to wait for an animation to read a number ([d81abd1](../../../commit/d81abd1)).
- **Reduce Motion** turns all of it into a short fade.

The hardest lesson was a click on the icon. The menu bar of macOS 27 keeps the second click to itself, so our panel
opened but didn't close. Our tests pressed the button in code, skipped exactly the step that was missing, and passed.
Since then they take the whole way of a real click ([3d3f55b](../../../commit/3d3f55b),
[224457f](../../../commit/224457f)).

## Why a small app needed 125 MB, and what helped

Nobody wants a menu bar app that uses much memory or battery. The code is small, but the pictures that it draws aren't:
one of the whole window takes up to 27 MB, and the system often keeps three. What helped, in the order in which we found
it:

| What we found | What we did |
| --- | --- |
| Two windows, even a hidden one, make Blood run its loop 60 times a second | The app waits in between by itself: 4.4% of a processor became 0.8% ([8a7c883](../../../commit/8a7c883)) |
| Waiting for a tooltip was an animation, and drew the window 120 times a second | A timer counts now: 22 to 28% became 3 to 6% ([ed05fd6](../../../commit/ed05fd6)) |
| A window that nobody sees was drawn all the same | It isn't any more ([8dcf9df](../../../commit/8dcf9df)) |
| Closing the window only hid it, with all its pictures | Closing ends it, and opening makes a new one ([e19241a](../../../commit/e19241a)) |
| Freed memory stayed with the app | macOS takes it back at once ([506b48d](../../../commit/506b48d)) |
| With only the icon, the graphics were loaded for nothing | They aren't, until something is drawn: 11 MB in place of 25 ([6152115](../../../commit/6152115)) |
| The window was drawn again for words that the Mac itself draws, and its spare pictures stayed for seconds | Only for what it shows, and the spares go back after a quarter of a second ([9ce97d2](../../../commit/9ce97d2)) |

That last step alone took the app from 121 to 75 MB while its panel was open over a large window. In a move the pictures
still need room: app and server together reach about 120 MB for a moment when the settings open or close.

**What we learned:** the number that you see isn't the memory that you use. Several times it looked like a leak, and it
was macOS keeping pictures for a moment. Counting the pictures told us more than watching the megabytes. And a limit in
a test ([a488a18](../../../commit/a488a18)) makes sure that it stays that way.

## Counting everything twice

A wrong number is worse than none, because nobody notices it. The agents' files make it easy to count wrong: a reply is
written several times while it grows, a copied session repeats its replies, one agent counts the cache as input and
another doesn't, and one had its reasoning in the output already, so that we counted it twice
([e631678](../../../commit/e631678)).

So everything is counted a second time, by something that shares no code with the app. The checks make up a home folder
with more than a year of sessions and add them up in Python. Then they let the real server read them, stop it halfway
and let it go on. Both have to come to the same number, to the last token
([`check-first.py`](../scripts/check-first.py)). Another check damages the files, locks the database and fills the disk
([1732c01](../../../commit/1732c01)).

The same idea holds for prices. Each has the maker's page and the day beside it. A model that isn't in the list has no
price, and the app says how much is missing, instead of guessing ([87b8822](../../../commit/87b8822)).

## Asking for limits without borrowing anyone's sign-in

The easy way to somebody's limits is to take the login that an agent keeps on the Mac and call its maker with it.
Springline never does that. It isn't ours to use, and the more programs hold a sign-in, the easier it is to steal.

Instead it asks the agent. Codex, Claude Code and Antigravity each have a program that can tell its own limits, and it
uses its own login to do so. For OpenCode Go and ZCode you can save a key, and it goes only to the site that it is from
([66e3fab](../../../commit/66e3fab)). Devin tells nobody, so the app says that it doesn't know.

We also take care not to ask too often. All are asked in one round, every five minutes at first. One that gives no
answer is left out of the next rounds, and one that says "too often" gets ten minutes at least
([6736e1c](../../../commit/6736e1c)).

Before the choice in the first minute the app opens none of the agents' files, not even a folder. A check proves it:
macOS writes down when a file was last opened, so the check sets those times back, starts the server and looks again
([3fa820d](../../../commit/3fa820d)).

## What we tried and threw away

- **Warm paper, three fonts of our own and floating cards.** The first design came from a design system for the web. On
  a Mac it looked out of place. Only its colours for the data are left ([c911cff](../../../commit/c911cff)).
- **The sidebar, built twice.** First painted, then the system's own. Two pages don't need one. Tabs in the toolbar do
  it, and the settings stand beside the page, so that you see at once what a switch does
  ([5d5c86f](../../../commit/5d5c86f)).
- **The first icon.** macOS 27 put it into a grey frame, because it had only one look. That is when we drew the
  arch ([87130ae](../../../commit/87130ae)).
- **JavaScript in the tests.** It came with the first prototype. The same made-up day in Python gave the same pictures,
  so nobody needs Node now ([252f587](../../../commit/252f587)).
- **Two pictures in place of three.** It would have saved 27 MB while something moves. More than twice as many pictures
  came late, 2.5 instead of 1.1 in a hundred. We kept the smooth one.
- **A framework for agents.** Each agent has a plain reader of its own. They have less in common than it seems, and one
  entry with everything about an agent is enough for the compiler to say what a new one lacks
  ([6cbf2ab](../../../commit/6cbf2ab)).

## Working with Claude

Claude wrote the code, the tests and the commits, and is named as co-author in each. Mosab said what was wanted, tried
every version in the real app, chose between drawings and sent things back. The best finds often came from using it: a
flicker nobody had seen in a test, a panel that didn't close, a line that vanished just when there was an error.

What made that work wasn't trust but checks. A machine writes much, and quickly, also when it is wrong. So there are
more than 500 tests, more than 250 compared pictures, and a driver that clicks through the real app. When something
broke that they hadn't seen, the first question was why, and the check was mended before the fault.
