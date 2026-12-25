#!/usr/bin/env python3
"""Checks the packaged app itself: its window, menus, menu bar item and what it asks the server.

    python3 scripts/check-window.py [build/next/Headroom.app]

The app runs on a made-up day from sample-server.py, behind other windows and without taking the
keyboard. A second menu bar item shows for the few seconds that it takes. The app in build/ and its
server stay as they are.
"""
import json, os, pathlib, platform, re, socket, subprocess, sys, tempfile, time, urllib.request

from footprint import megabytes

ROOT = pathlib.Path(__file__).resolve().parent.parent
APP = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else ROOT / "build/next/Headroom.app").resolve()
failures = 0
port = 0  # where the made-up server listens


def check(name, ok, seen=""):
    global failures
    print(("ok    " if ok else "FAIL  ") + name + ("" if ok else f"\n      saw {seen!r}"))
    failures += not ok


def drive(*commands):
    return subprocess.run(
        ["scripts/drive.sh", "do", *commands], cwd=ROOT, capture_output=True, text=True,
    ).stdout


def until(ask, seconds=6):
    """The first answer that isn't empty, or the last one."""
    end = time.time() + seconds
    while not (got := ask()) and time.time() < end:
        time.sleep(0.1)
    return got


def free_port():
    with socket.socket() as s:
        s.bind(("127.0.0.1", 0))
        return s.getsockname()[1]


def back_of(picture):
    """How bright the panel is behind its words, from 0 to 255: the middle of its upper edge."""
    size = subprocess.run(["sips", "-g", "pixelWidth", picture], capture_output=True, text=True).stdout
    middle = str(int(size.split()[-1]) // 2)
    dot = picture.with_suffix(".bmp")
    subprocess.run(
        ["sips", "-s", "format", "bmp", "-c", "2", "2", "--cropOffset", "66", middle, picture, "--out", dot],
        capture_output=True,
    )
    data = dot.read_bytes()
    return data[int.from_bytes(data[10:14], "little")]


def glass():
    """The panel's background lies between the two that app/look_tests.blood checks the text against."""
    text = (pathlib.Path(__file__).parent.parent / "app/palette.blood").read_text()
    pairs = re.search(r"PANEL_BACKS.*?= \[(.*)\]", text)[1]
    ends = [int(x[:2], 16) for x in re.findall(r"0x(\w+)", pairs)]
    with tempfile.TemporaryDirectory(prefix="headroom-glass-") as d:
        for mode, low, high in (("light", *ends[:2]), ("dark", *ends[2:])):
            for over in ("white", "black"):
                shot = pathlib.Path(d) / f"{mode}-{over}.png"
                # Whoever uses this Mac can switch to another app meanwhile, and then the panel closes.
                for _ in range(3):
                    drive(
                        mode, "wait 0.2", "tray", "wait 0.8", f"back {over} pop", "wait 0.4", f"shot {shot} pop",
                        "tray", "wait 0.4",
                    )
                    if shot.exists():
                        break
                    print("      the panel closed before its picture was taken, so once more")
                    if '"Headroom limits" visible 1' in drive("windows"):
                        drive("tray", "wait 0.4")
                seen = back_of(shot) if shot.exists() else -1
                check(f"the {mode} panel can be read over {over}", low - 3 <= seen <= high + 3, (low, seen, high))
        drive("auto")


def motion(is_open, look):
    """The panel grows out of the item, comes to rest and leaves nothing behind. Leaves it open."""
    parts = ("Headroom icon", "Headroom limits", "Headroom shadow")
    left = lambda: [w for w in parts if f'"{w}" visible 1' in drive("windows")]
    with tempfile.TemporaryDirectory(prefix="headroom-film-") as d:
        drive(f"film {d} 3600", "tray")
        check("the menu bar item opens its panel", until(is_open), drive("windows"))
        check("the item's icon is in the panel", drive("icon").strip() == "panel", drive("icon"))
        time.sleep(4.0)
        # The app itself writes the pictures, which takes it a while and would count as its work below.
        count, seen = -1, []
        while len(seen) != count:
            count = len(seen)
            time.sleep(0.5)
            seen = sorted(pathlib.Path(d).glob("*.png"))
        # Taking pictures holds the app up, by up to a second. So when it rests is not to be seen here.
        rest = [p for p in seen if int(p.name[:4]) >= 3200]
        check("it shows its way there", len(seen) > len(rest) + 10, len(seen))
        moves = [b.name for a, b in zip(rest, rest[1:]) if a.read_bytes() != b.read_bytes()]
        check(f"{look} comes to rest", rest and not moves, moves)
    before, drawn = cpu_seconds(), int(drive("frames"))
    time.sleep(10)
    share, drawn = (cpu_seconds() - before) * 10, int(drive("frames")) - drawn
    check(f"while {look} is open it only draws what the clock changes", drawn < 40, drawn)
    check(f"while {look} is open and nothing moves the app takes less than 2% of a processor", share < 2, share)
    drive("tray")
    check("it closes and leaves nothing behind", until(lambda: not left()), left())
    check("the icon is back in the menu bar", drive("icon").strip() == "menu bar", drive("icon"))
    drive("tray", "wait 0.8")


def cpu_seconds():
    """How long the app has kept a processor busy so far."""
    pid = (ROOT / "build/parts/app.pid").read_text().strip()
    text = subprocess.run(["ps", "-o", "time=", "-p", pid], capture_output=True, text=True).stdout.strip()
    minutes, seconds = text.split(":")[-2:]
    return int(minutes) * 60 + float(seconds)


def memory(log):
    """Needs an app of its own: filming the window, as the other checks do, takes hundreds of MB in the app itself.
    macOS takes a while to free what is let go."""
    held = lambda: megabytes(int((ROOT / "build/parts/app.pid").read_text()))
    for look in ("Air", "Instrument", "Companion", "Classic"):
        drive("menu Settings…", "wait 0.6", f"use {look}", "wait 0.4", "close settings", "wait 0.4")
    drive("behind", "wait 1")
    check("a window that is still holds less than 90 MB", until(lambda: held() < 90, 15), held())
    drive("close", "wait 1")
    # About 28. It is 50 when macOS no longer heeds the setting in scripts/package.sh.
    check("without its window the app holds less than 40 MB", until(lambda: held() < 40, 15), held())
    before = held()
    for _ in range(4):
        drive("menu Limits", "wait 0.6", "close", "wait 0.4", "tray", "wait 0.6", "tray", "wait 0.6")
    grown = lambda: held() - before
    check("opening everything again and again adds less than 8 MB", until(lambda: grown() < 8, 15), grown())


def panel():
    """Opens and closes the menu bar item's panel in every way there is. Leaves it open."""
    is_open = lambda: '"Headroom limits" visible 1' in drive("windows")
    is_lit = lambda: drive("lit").strip() == "lit"
    new = int(platform.mac_ver()[0].split(".")[0]) >= 27
    motion(is_open, "Classic")
    # Only from macOS 27 on does the menu bar say so.
    if new:
        check("the item stays lit while the panel is open", is_lit(), drive("lit"))
    for how, does in {
        "the item": "tray", "Escape": "key esc 53 pop", "a click on the window": "click 700 60",
        "another app": "other-app", "another Space": "other-space", "Open Headroom": "click 75 596 pop",
    }.items():
        drive(does)
        check(f"{how} closes the panel", until(lambda: not is_open()), drive("windows"))
        if new:
            check("and the item is no longer lit", until(lambda: not is_lit()), drive("lit"))
        if how == "the item":
            idle = until(lambda: "watches 0" in drive("states"))
            check("clicks in other apps are none of its business then", idle, drive("states"))
        drive("tray")
        check("it opens again", until(is_open), drive("windows"))
        drive("wait 0.3")
    if new:
        real_clicks(is_open, is_lit)


def real_clicks(is_open, is_lit):
    """The same with the mouse, whose click on an open item macOS 27 tells the app nothing about."""
    def stays(open_, name):
        time.sleep(1.2)
        check(name, is_open() == open_ and is_lit() == open_, drive("windows", "lit"))

    drive("real-click")
    stays(False, "a second click on the item closes the panel")
    drive("real-click")
    stays(True, "and a third opens it")
    drive("real-click 700")
    stays(False, "a long press closes it too")
    drive("real-click 700")
    stays(True, "a long press opens it, and letting go doesn't close it")
    drive("real-click 60 eager")
    stays(False, "the click that closes it never opens it again")
    drive("real-click", "wait 0.15", "real-click")
    stays(False, "a click while it opens closes it")
    drive("real-click", "wait 0.6", "real-click", "wait 0.15", "real-click")
    stays(True, "a click while it closes opens it again")
    drive("control-press")
    stays(False, "Control-click puts the panel away for the menu")
    drive("real-click")
    stays(True, "and it opens after that")


def walk(log):
    asked = lambda what: until(lambda: what in log.read_text().splitlines())
    sent = lambda part: until(lambda: part in log.read_text())
    says = lambda words: until(lambda: drive("subtitle").strip() == words)
    shows = lambda *words: until(lambda: all(w in (tree := drive("tree")) for w in words) and tree)

    check(
        "the window opens on Limits", shows("Codex, 5-hour: 82% used", "4 sources on"), drive("tree"),
    )
    screens_are_full()
    said = "Codex, 18% left, running low, 5-hour limit"
    check("the menu bar shows the tightest limit", drive("title").startswith("+18%"), drive("title"))
    check(
        "its tooltip and VoiceOver have the words",
        f'tooltip "{said}", read out as "Headroom, {said}"' in drive("item"), drive("item"),
    )

    # An animation that times something draws the window 120 times a second for as long as it lasts.
    drive("size 1060 740", "move 900 60", "key-window", "wait 1")
    frames = lambda: int(drive("frames"))
    before = frames()
    drive("move 700 204", "move 701 204", "wait 0.3")
    moved = frames() - before
    check("the pointer on a row costs a few redraws, not a stream of them", 0 < moved <= 10, moved)
    drive("wait 1.5")
    check("its tooltip comes after a while", frames() - before > moved, frames() - before)
    drive("move 900 60", "behind")

    drive("menu Tokens")
    check(
        "Tokens asks for seven days, by agent",
        until(lambda: re.search(r"GET /v1/usage\?from=\d+&to=\d+&by=agent&bucket=day", log.read_text())),
    )
    check("Tokens shows its chart", shows("Tokens over time", "Written by models"), drive("tree"))
    check("and how old they are", says("Updated 3 hours ago"), drive("subtitle"))
    drive("use Refresh")
    check("the toolbar's Refresh counts the tokens", asked("POST /v1/refresh/tokens"), log.read_text()[-400:])
    check("it says so meanwhile", says("Counting new tokens…"), drive("subtitle"))
    drive("menu Refresh Tokens")
    check("and then that they are new", says("Updated just now"), drive("subtitle"))
    lines = log.read_text().splitlines()
    check(
        "a second press meanwhile does nothing, and no agent was asked for its limits",
        (lines.count("POST /v1/refresh/tokens"), lines.count("POST /v1/refresh")) == (1, 0), log.read_text()[-400:],
    )
    drive("menu As Table")
    check(
        "the menu turns the chart into a table", shows("Total") and "Tokens over time" not in drive("tree"),
        drive("tree"),
    )

    drive("use All", "use Show as Chart")
    check("the toolbar's period reaches the server", sent("from=0&"), log.read_text()[-400:])
    check("and its view shows the chart again", shows("Tokens over time"), drive("tree"))

    drive("menu Sources")
    row = until(lambda: re.search(r'AXButton "(Claude Code .*?)" =', drive("tree")))
    drive(f"press {row[1]}" if row else "tree")
    # The letter that stands in for a missing icon is a picture too, so VoiceOver doesn't read it.
    drive("wish no-apps", "key-window", "wait 0.5")
    check("a source's name is read without its icon", 'AXButton "Claude Code' in drive("tree"), drive("tree"))
    drive("wish no-apps off", "behind")
    check("an opened source asks for its lines", asked("GET /v1/connect/claude"), log.read_text()[-400:])
    check("and shows them", shows("~/.agent/settings.json"), drive("tree"))
    drive("press Codex on")
    check(
        "a switch reaches the server", asked('PATCH /v1/sources/codex {"enabled":false,"key":null,"site":null}'),
        log.read_text()[-400:],
    )
    check("and is counted", shows("3 sources on"), drive("tree"))

    glass()
    panel()

    drive("menu Settings…")
    check(
        "Settings opens and the panel closes",
        until(lambda: '"Headroom Settings" visible 1' in (w := drive("windows")) and '"Headroom limits" visible 1' not in w),
        drive("windows"),
    )

    drive("use Dark")
    check("a choice in Settings is saved", sent('"appearance":"dark"'), log.read_text()[-400:])
    drive("use When a used-up limit opens again")
    check("and so is a switch", sent('"alert_back":false'), log.read_text()[-400:])

    drive("use Count new tokens automatically")
    check("and the one for the tokens", sent('"counts_by_itself":true'), log.read_text()[-400:])

    drive("use Auto")
    clicks_on_looks()
    looks(log)

    drive("menu Refresh Limits")
    # The menu is open for a moment, as when someone reads it.
    items = lambda: drive("item-menu", "wait 0.5")
    busy = items()
    check("Refresh asks once", asked("POST /v1/refresh"), log.read_text()[-400:])
    check("the item's own menu can't refresh meanwhile", "(Refresh Limits)" in busy, busy)
    check("and shows all of its items", "all shown" in busy, busy)
    again = until(lambda: "  Refresh Limits" in items())
    check("and can again after it", again, items())


def filmed(ms, *commands):
    """What `watch` in drive.m saw of the window: the time, and how much was drawn in the headline and below it."""
    with tempfile.TemporaryDirectory(prefix="headroom-watch-") as d:
        drive(f"watch {d} {ms}", "wait 0.2", *commands)
        time.sleep(ms / 1000 + 0.3)
        lines = (pathlib.Path(d) / "ink.txt").read_text().splitlines()
        return [tuple(map(int, line.split())) for line in lines]


def steady(look):
    """Nothing disappears for a moment, neither when an answer comes in nor when the window opens again."""
    seen = filmed(2600, "menu Refresh Limits")
    heads = [head for _, head, _ in seen]
    check(f"{look}'s headline never goes blank for a new forecast", min(heads) > 0.7 * heads[0], heads)
    drive("close", "wait 0.8")
    seen = filmed(2200, "menu Limits")
    most, fallen = 0, []
    for ms, _, page in seen:
        most = max(most, page)
        if page < 0.75 * most:
            fallen.append(ms)
    check(f"{look}'s window never empties while it opens", len(seen) > 30 and not fallen, (len(seen), fallen))
    if look == "Companion":
        # Its circles start small. They are full only if the picture from before the window closed is shown.
        first, last = seen[0][2], seen[-1][2]
        check("a window that opens again doesn't show its old picture first", first < 0.6 * last, (first, last))


def news(**what):
    body = json.dumps(what).encode()
    urllib.request.urlopen(urllib.request.Request(f"http://127.0.0.1:{port}/v1/news", body), timeout=5).close()


def unseen(look):
    """A window that nobody can see isn't drawn, whatever the server says. It has the newest figure when it is back."""
    frames = lambda: int(drive("frames"))
    item = lambda left: until(lambda: drive("title").startswith(f"+{left}%"))
    page = lambda left: until(lambda: re.search(rf"Codex, 5-hour: ({left}% left|{100 - left}% used)", drive("tree")))
    for hides, returns, left in (("close", "menu Limits", 21), ("cover", "cover off", 25)):
        # A moving figure has to come to rest first, and macOS takes a moment to say that a window is covered.
        drive(hides, "wait 3.5")
        before, told = frames(), []
        for step in range(3):
            news(used=100 - left + step - 2)
            told.append(item(left - step + 2))
        drawn = frames() - before
        gone = "closed" if hides == "close" else "covered"
        check(f"{look} draws nothing while its window is {gone}", drawn == 0, drawn)
        check("and the menu bar still has each new figure", all(told), (told, drive("title")))
        before = frames()
        drive(returns, "wait 0.6")
        check("the window has the newest one when it is back", page(left), drive("tree"))
        if hides == "cover":
            check("and nothing moves there first", frames() - before < 4, frames() - before)
    news(used=82)


def alerts_while_closed():
    before = int(drive("alerts"))
    drive("close", "wait 1")
    news(alert={"title": "Codex runs out soon", "body": "Made up for a test"})
    came = until(lambda: int(drive("alerts")) > before)
    check("an alert comes while the window is closed", came, drive("alerts"))
    drive("menu Limits", "wait 1")


def settings_alone():
    """The settings window stays when the main one closes, and takes the appearance that is chosen in it."""
    states = lambda: drive("states")
    drive("behind", "menu Settings…", "wait 0.5")
    for choice, name in (("Dark", "NSAppearanceNameDarkAqua"), ("Light", "NSAppearanceNameAqua")):
        drive(f"use {choice}")
        check(f"{choice} is for the settings window too", until(lambda: f"settings {name} " in states()), states())
    drive("use Auto", "close", "wait 0.8")
    check(
        "it stays open when the main window closes",
        '"Headroom Settings" visible 1' in drive("windows") and "hidden 0" in states(), drive("windows", "states"),
    )
    drive("close settings", "wait 0.3", "front", "wait 1")
    check("the main window can't be made too narrow for its page", "least 720x400" in states(), states())
    drive("size 560 420", "wait 0.4", "close", "wait 0.8", "front", "wait 1")
    check("one that was left narrower opens wide enough", " visible 1 720x" in drive("windows"), drive("windows"))
    drive("size 1060 740", "wait 0.4")


def screens_are_full():
    """No screen is empty for a moment, not even the first time."""
    for screen in ("Tokens", "Sources", "Limits"):
        seen = filmed(900, f"menu {screen}")
        empty = [ms for ms, _, page in seen if page < 300]
        check(f"{screen} is there at once", len(seen) > 30 and not empty, (len(seen), empty))


def tiles():
    """The tiles of the looks in Settings: whether each is chosen, and its place on the screen."""
    found = re.findall(r'AXRadioButton "(\w+)" =(\d) \((-?\d+),(-?\d+) (\d+)x(\d+)\)', drive("tree settings"))
    return {name: (on == "1", *map(int, place)) for name, on, *place in found}


def clicks_on_looks():
    """A look is chosen by a click anywhere on its tile, however quick, slow or unsteady the hand is."""
    drive("menu Settings…", "wait 0.6")
    size = r'"Headroom Settings" visible 1 \d+x(\d+) at (-?\d+),(-?\d+)'
    frame = until(lambda: re.search(size, drive("windows")))
    high, left, top = map(int, frame.groups())
    high -= 32  # its title bar
    all_tiles = tiles()
    missed = []
    ways = {
        "quick": "down {x} {y} settings|up {x} {y} settings",
        "slow": "down {x} {y} settings|wait 0.4|up {x} {y} settings",
        "unsteady": "down {x} {y} settings|wait 0.05|drag {x2} {y2} settings|wait 0.05|up {x2} {y2} settings",
    }
    for name in ("Air", "Instrument", "Companion"):
        _, x, y, wide, tall = all_tiles[name]
        for across, up, way in (
            (0.05, 0.95, "quick"), (0.95, 0.95, "quick"), (0.5, 0.5, "quick"), (0.05, 0.05, "quick"),
            (0.95, 0.05, "quick"), (0.2, 0.7, "slow"), (0.8, 0.3, "unsteady"),
        ):
            drive("use Classic", "wait 0.05")
            at = {"x": round(x + wide * across - left), "y": round(high - (y + tall * up - top))}
            at |= {"x2": at["x"] - 5, "y2": at["y"] - 4}
            drive(*ways[way].format(**at).split("|"), "wait 0.1")
            if not tiles()[name][0]:
                missed.append((name, across, up, way))
    check("a click anywhere on a look chooses it", not missed, missed)
    drive("close settings")


def looks(log):
    """The look can be changed at once, and the panel and the page of the others work like Classic's."""
    shows = lambda *words: until(lambda: all(w in drive("tree") for w in words))
    gear = re.search(r'AXButton "Settings" =.*\((-?\d+),(-?\d+) (\d+)x(\d+)\)', drive("tree all"))
    check("the sidebar has a button for Settings", gear, drive("tree all"))
    if gear:
        left, low, wide, tall = map(int, gear.groups())
        high, x, y = map(int, re.search(r'visible 1 \d+x(\d+) at (-?\d+),(-?\d+)', drive("windows")).groups())
        # In a window behind others the first click only brings it forward, as everywhere on the Mac.
        drive("key-window", f"click {left + wide // 2 - x} {high - (low + tall // 2 - y)}")
        opened = until(lambda: '"Headroom Settings" visible 1' in drive("windows"))
        check("a click on it opens them", opened, drive("windows"))
        drive("close settings", "behind")
    drive("menu Limits", "use Air")
    saved = until(lambda: '"look":"air"' in log.read_text())
    check("another look is saved", saved, log.read_text()[-400:])
    check("and is there at once", until(lambda: "5-hour: 18% left" in drive("tree")), drive("tree"))
    check("it has no use for Classic's two ways", "Used So Far" not in drive("tree all"), drive("tree all"))
    limit = re.search(r'AXButton "(Claude, Weekly: 39% left[^"]*)"', drive("tree"))
    drive(f"press {limit[1]}" if limit else "tree", "wait 1")
    check("a limit shows its way through the sky", "At this pace" in drive("tree"), drive("tree"))
    is_open = lambda: '"Headroom limits" visible 1' in drive("windows")
    motion(is_open, "Air")
    drive("tray")
    until(lambda: not is_open())

    drive("use Instrument")
    limit = re.search(r'AXButton "(Codex, Weekly: 73% left[^"]*)"', drive("tree"))
    drive(f"press {limit[1]}" if limit else "tree")
    check("Instrument turns its large gauge to another limit", shows("Codex, weekly"), drive("tree"))
    motion(is_open, "Instrument")
    drive("tray")
    until(lambda: not is_open())

    drive("use Companion")
    limit = re.search(r'AXButton "(Claude, 5-hour: 62% left[^"]*)"', drive("tree"))
    drive(f"press {limit[1]}" if limit else "tree")
    check("Companion tells the story of another limit", shows("Claude, 5-hour"), drive("tree"))
    motion(is_open, "Companion")
    drive("tray")
    until(lambda: not is_open())

    for look in ("Air", "Instrument", "Companion", "Classic"):
        choose(look)
        drive("wait 1.5")
        steady(look)
        unseen(look)
        used_or_left(look, log)
    alerts_while_closed()
    settings_alone()


def choose(choice):
    """Makes a choice in Settings, which has to be open for it."""
    drive("behind", "menu Settings…", "wait 0.5")
    said = drive(f"use {choice}")
    check(f"Settings offers {choice}", "no control" not in said, said)
    drive("close settings", "behind", "wait 0.3")


def used_or_left(look, log):
    """"Limits show" holds at once in the window, the panel and the menu bar. Leaves it at Auto."""
    for way, title, word, other in (("Used", "82%", "82% used", "% left"), ("Left", "+18%", "18% left", "% used")):
        choose(f"Limits show: {way}")
        drive("tray", "wait 0.6")
        follows = lambda t: f"5-hour: {word}" in t and not re.search(rf": \d+{other}", t)
        for place in ("tree", "tree pop"):
            check(f"{look} shows what is {way.lower()} in {place}", until(lambda: follows(drive(place))), drive(place))
        check("and so does the menu bar", until(lambda: drive("title").startswith(title)), drive("title"))
        drive("tray", "wait 0.4")
    check("the choice is saved", '"amounts":"used"' in log.read_text(), log.read_text()[-400:])
    choose("Limits show: Auto")


def quits_while_starting(env):
    """Quit right after the start, when the app is still starting a server of its own."""
    for wait, icon_only in ((60, False), (150, False), (60, True), (150, True)):
        port = free_port()
        start_with(icon_only)
        with tempfile.TemporaryDirectory(prefix="headroom-quit-") as d:
            subprocess.run(["scripts/drive.sh", "open", d, str(port)], cwd=ROOT, env=env, capture_output=True)
            pid = int((ROOT / "build/parts/app.pid").read_text())
            (ROOT / "build/parts/drive").write_text(f"quit {wait}\n")
            ended = until(lambda: not runs(pid))
            how = " with only the icon" if icon_only else ""
            check(f"Quit {wait} ms after the start{how} ends the app", ended)
            if not ended:
                subprocess.run(["kill", str(pid)])
                time.sleep(1)
            left = listens(port)
            check("and leaves no server behind", not left, left)
            for server in left:
                subprocess.run(["kill", server])


def visible(*titles):
    """Those of the app's windows with these titles that show."""
    now = drive("windows")
    return [t for t in titles if f'"{t}" visible 1' in now]


def icon_only(log):
    """The app started with only the menu bar icon, and nothing else has been opened yet."""
    held = lambda: megabytes(int((ROOT / "build/parts/app.pid").read_text()))
    ours = lambda: visible("Headroom", "Headroom limits", "Headroom Settings", "Limits")
    in_dock = lambda: "policy 0" in drive("windows")

    check("the icon shows the tightest limit", until(lambda: drive("title").startswith("+18%")), drive("title"))
    drive("active", "wait 1")
    check("nothing else opens, and there is no Dock icon", (ours(), in_dock()) == ([], False), drive("windows"))
    check("the app then holds less than 16 MB", until(lambda: held() < 16), held())
    before = cpu_seconds()
    time.sleep(10)
    share = (cpu_seconds() - before) * 10
    check("and takes less than 1% of a processor", share < 1, share)
    news(used=70)
    check("a new figure reaches the icon", until(lambda: drive("title").startswith("+30%")), drive("title"))
    before = int(drive("alerts"))
    news(alert={"title": "Codex runs out soon", "body": "Made up for a test"})
    check("and an alert comes", until(lambda: int(drive("alerts")) > before), drive("alerts"))

    drive("tray", "wait 1")
    check("the first click opens the panel", ours() == ["Headroom limits"], drive("windows"))
    check("which has the newest figure", "5-hour: 70% used" in (tree := drive("tree pop")), tree)
    drive("tray", "wait 1")
    check("the second closes it, still without a Dock icon", (ours(), in_dock()) == ([], False), drive("windows"))
    check("after that the app holds less than 25 MB", until(lambda: held() < 25, 15), held())

    drive("front")
    check("opening the app again opens its window", until(lambda: ours() == ["Limits"]), drive("windows"))
    check("and puts it in the Dock", in_dock(), drive("windows"))
    menu = drive("app-menu")
    check("its menu has the app's name", "Quit Headroom\n" in menu and "Hide Headroom\n" in menu, menu)
    drive("close", "wait 1")
    check("closing it takes it out again", (ours(), in_dock()) == ([], False), drive("windows"))
    check("and the app holds less than 40 MB", until(lambda: held() < 40, 15), held())


def icon_only_settings(log):
    drive("wait 0.5", "item-menu Settings…")
    shown = lambda: visible("Headroom's menus", "Headroom Settings", "Limits")
    check("Settings opens from the icon's own menu", until(lambda: "Headroom Settings" in shown()), drive("windows"))
    drive("active", "wait 1")
    check("alone", shown() == ["Headroom Settings"], drive("windows"))
    check("with a menu for its keys", "Quit Headroom\n" in drive("app-menu"), drive("app-menu"))
    height = lambda: int(re.search(r'"Headroom Settings" visible 1 \d+x(\d+)', drive("windows"))[1])
    last_row = lambda: int(re.search(r"Restart if something looks stuck \(\d+,(-?\d+)", drive("tree settings"))[1])

    def scrolled():
        before = last_row()
        drive("scroll 260 300 -2000 settings", "wait 0.5")
        return last_row() - before

    # This Mac's own screen can be too low for all of it, too.
    full = height() + scrolled()
    drive("close settings", "wait 0.5", "low 600", "item-menu Settings…", "wait 1")
    check("on a low screen it is only as tall as that", height() <= 600 < full, (height(), full))
    moved = scrolled()
    check("and scrolls to its last row", abs(moved - (full - height())) < 3, (moved, full, height()))
    drive("close settings", "wait 0.5", "item-menu Open Headroom")
    check("Open Headroom opens the window", until(lambda: shown() == ["Limits"]), drive("windows"))


ICON_QUIT = "item-menu Quit Headroom"
# How to quit, after what, and whether the app started with only the icon.
QUITS = [
    (ICON_QUIT, [], True),
    (ICON_QUIT, ["tray", "wait 1"], True),
    (ICON_QUIT, ["tray", "wait 1", "tray", "wait 1"], True),
    (ICON_QUIT, ["front", "wait 1", "close", "wait 1"], True),
    (ICON_QUIT, ["item-menu Settings…", "wait 1"], True),
    ("quit-event", [], True),
    (ICON_QUIT, [], False),
    (ICON_QUIT, ["tray", "wait 1"], False),
    (ICON_QUIT, ["close", "wait 1"], False),
    ("quit-event", ["close", "wait 1"], False),
    ("key q 12 cmd", ["key-window"], False),
]


def quits_in_time(how, steps, icon_only):
    """The menu keeps the release of the mouse button to itself. An app that waits for it hangs for good."""
    def work(log):
        pid = int((ROOT / "build/parts/app.pid").read_text())
        drive("wait 0.5", *steps)
        # Not with drive(), which would wait for an app that has gone.
        (ROOT / "build/parts/drive").write_text(how + "\n")
        began = time.time()
        ended = until(lambda: not runs(pid), 5)
        took = time.time() - began
        start = "with only the icon" if icon_only else "with the window"
        after = " after " + ", ".join(s for s in steps if not s.startswith("wait")) if steps else ""
        check(f"started {start}, '{how}'{after} ends the app within 1.5 seconds", ended and took < 1.5, took)

    on_a_test_copy(work, icon_only=icon_only)


def set_up_first(log):
    seen = until(lambda: '"Welcome" visible 1' in drive("windows"))
    check("whoever hasn't set Headroom up gets the window all the same", seen, drive("windows"))


def runs(pid):
    return subprocess.run(["kill", "-0", str(pid)], capture_output=True).returncode == 0


def listens(port):
    """The programs that listen on a test's own port."""
    found = subprocess.run(["lsof", "-t", f"-iTCP:{port}", "-sTCP:LISTEN"], capture_output=True, text=True)
    return found.stdout.split()


def start_with(icon_only):
    """Sets the test copy's own switch for it."""
    switch = ["defaults", "write", "local.headroom.test", "StartsWithIconOnly", "-bool", str(icon_only)]
    subprocess.run(switch, capture_output=True)


def on_a_test_copy(work, icon_only=False, pose={}):
    """Opens the app on a made-up day, does `work` with the log of what the app asks its server, and quits."""
    global port
    port = free_port()
    with tempfile.TemporaryDirectory(prefix="headroom-window-") as d:
        log = pathlib.Path(d) / "asked.log"
        with log.open("w") as out:
            server = subprocess.Popen(
                [sys.executable, "scripts/sample-server.py", d, str(port), json.dumps(pose)], cwd=ROOT, stdout=out,
            )
        until((pathlib.Path(d) / "client-token").exists)
        env = {**os.environ, "APP": str(APP)}
        # The test copy remembers a sidebar that was hidden the last time.
        saved = "NSSplitView Subview Frames Headroom Sidebar"
        subprocess.run(["defaults", "delete", "local.headroom.test", saved], capture_output=True)
        start_with(icon_only)
        try:
            opened = subprocess.run(
                ["scripts/drive.sh", "open", d, str(port)], cwd=ROOT, env=env, capture_output=True,
                text=True,
            )
            check("the app starts", opened.returncode == 0, opened.stdout + opened.stderr)
            pid = int((ROOT / "build/parts/app.pid").read_text())
            work(log)
            if runs(pid):
                drive("quit")
            check("Quit ends the app", until(lambda: not runs(pid)))
        finally:
            if opened.returncode == 0 and runs(pid):
                subprocess.run(["kill", str(pid)])
            server.kill()
            server.wait()


def main():
    on_a_test_copy(walk)
    on_a_test_copy(memory)
    on_a_test_copy(icon_only, icon_only=True)
    on_a_test_copy(icon_only_settings, icon_only=True)
    for case in QUITS:
        quits_in_time(*case)
    on_a_test_copy(set_up_first, icon_only=True, pose={"first": True})
    quits_while_starting({**os.environ, "APP": str(APP)})
    start_with(False)
    print(f"\n{failures} failed" if failures else "\nall passed")
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
