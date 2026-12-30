#!/usr/bin/env python3
"""Checks the packaged app itself: its window, menus, menu bar item and what it asks the server.

    python3 scripts/check-window.py [build/next/Springline.app [PART...]]

The parts are named in PART below. All of them run unless some are named, two at a time.

The app runs on a made-up day from sample-server.py, behind other windows and without taking the
keyboard. One or two more menu bar items show meanwhile. The app in build/ and its
server stay as they are.
"""
import concurrent.futures, json, os, pathlib, platform, re, shutil, socket, subprocess, sys, tempfile, threading, time, urllib.request

from footprint import megabytes

ROOT = pathlib.Path(__file__).resolve().parent.parent
APP = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else ROOT / "build/next/Springline.app").resolve()
ONLY = sys.argv[2:]
# What belongs to the copy of the app that this process has open.
PARTS = ROOT / os.environ.get("SPRINGLINE_PARTS", "build/parts")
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
    with tempfile.TemporaryDirectory(prefix="springline-glass-") as d:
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
                    if '"Springline limits" visible 1' in drive("windows"):
                        drive("tray", "wait 0.4")
                seen = back_of(shot) if shot.exists() else -1
                check(f"the {mode} panel can be read over {over}", low - 3 <= seen <= high + 3, (low, seen, high))
        drive("auto")


def used_ago():
    """How many seconds ago someone used the mouse or the keys of this Mac. The driver's own clicks don't count."""
    seen = subprocess.run(["ioreg", "-c", "IOHIDSystem", "-r", "-d", "1"], capture_output=True, text=True).stdout
    return int(re.search(r'"HIDIdleTime" = (\d+)', seen)[1]) / 1e9


def motion(is_open, look):
    """The panel grows out of the item, comes to rest and leaves nothing behind. Leaves it open."""
    parts = ("Springline icon", "Springline limits", "Springline shadow")
    left = lambda: [w for w in parts if f'"{w}" visible 1' in drive("windows")]
    with tempfile.TemporaryDirectory(prefix="springline-film-") as d:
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
        # "Runs out in 31 min" can become 30 meanwhile, which is one change. Something that still moves changes
        # nearly every picture.
        check(f"{look} comes to rest", rest and len(moves) < 2, moves)
    before, drawn = cpu_seconds(), int(drive("frames"))
    time.sleep(10)
    share, drawn = (cpu_seconds() - before) * 10, int(drive("frames")) - drawn
    check(f"while {look} is open it only draws what the clock changes", drawn < 40, drawn)
    check(f"while {look} is open and nothing moves the app takes less than 2% of a processor", share < 2, share)
    if not is_open() and used_ago() < 20:
        # A click anywhere else closes a panel, also a click of whoever is using this Mac meanwhile.
        print("      someone clicked elsewhere, which closed the panel, so it is opened again")
        drive("tray", "wait 1")
    check("it stays open until then", is_open(), drive("windows"))
    drive("tray")
    check("it closes and leaves nothing behind", until(lambda: not left()), left())
    check("the icon is back in the menu bar", drive("icon").strip() == "menu bar", drive("icon"))
    drive("tray", "wait 0.8")


def cpu_seconds():
    """How long the app has kept a processor busy so far."""
    pid = (PARTS / "app.pid").read_text().strip()
    text = subprocess.run(["ps", "-o", "time=", "-p", pid], capture_output=True, text=True).stdout.strip()
    minutes, seconds = text.split(":")[-2:]
    return int(minutes) * 60 + float(seconds)


def pictures(log):
    """A picture as large as the window costs up to 27 MB until the system has it back. So none is drawn without need, and
    a moment after the last one only that is kept. macOS gives none back while something else covers the window: it lies
    over all others here, and nobody sees it."""
    drive("size 1312 930", "ghost", "trace", "menu Tokens", "wait 2")
    pid = int((PARTS / "app.pid").read_text())
    window = re.search(r'NSWindow "Tokens" visible 1 (\d+)x(\d+)', drive("windows"))
    whole = "{}x{}".format(*(int(n) * 2 for n in window.groups()))

    def drawn(does):
        """How many pictures of the window, and how many of the panel, are drawn meanwhile."""
        said = PARTS / "app.log"
        start = len(said.read_text())
        does()
        sizes = re.findall(r"picture (\d+x\d+)", said.read_text()[start:])
        return sizes.count(whole), len(sizes) - sizes.count(whole)

    kept = lambda: int(drive("pictures"))
    drive("menu Settings…", "wait 0.8")
    check("a moment after the settings came only one picture is kept", until(lambda: kept() == 1, 1.5), kept())
    heights = []
    done = threading.Event()
    watch = threading.Thread(target=lambda: [heights.append(megabytes(pid)) for _ in iter(lambda: done.wait(0.1), True)])
    watch.start()
    at_rest = drawn(lambda: drive("wait 45"))
    done.set()
    watch.join()
    # One for a new minute, and one when the sample server takes up its line again.
    check("beside the settings the page is hardly ever drawn while it rests", at_rest[0] <= 3, at_rest)
    check("and less than 120 MB are held all the while", max(heights) < 120, max(heights))
    drive("use Done", "wait 1.5")
    told = drawn(lambda: (news(used=41), drive("wait 1")))
    check("what the server says at once goes into one picture", 1 <= told[0] <= 2, told)
    window_, panel_ = drawn(lambda: drive("tray", "wait 1.6"))
    check("the window isn't drawn while the panel opens", window_ <= 2 and panel_ > 20, (window_, panel_))
    check("and the panel's spare pictures go back too", until(lambda: kept() <= 2, 2), kept())
    drive("tray", "wait 1")


def memory(log):
    """Needs an app of its own: filming the window, as the other checks do, takes hundreds of MB in the app itself.
    macOS takes a while to free what is let go."""
    held = lambda: megabytes(int((PARTS / "app.pid").read_text()))
    for look in ("Air", "Instrument", "Companion", "Classic"):
        drive("menu Settings…", "wait 0.6", f"use {look}", "wait 0.4", "use Done", "wait 0.6")
    drive("behind", "wait 1")
    check("a window that is still holds less than 90 MB", until(lambda: held() < 90, 15), held())
    drive("menu Settings…", "wait 1")
    check("and less than 100 MB with its settings open", until(lambda: held() < 100, 15), held())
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
    is_open = lambda: '"Springline limits" visible 1' in drive("windows")
    is_lit = lambda: drive("lit").strip() == "lit"
    new = int(platform.mac_ver()[0].split(".")[0]) >= 27
    motion(is_open, "Classic")
    # Only from macOS 27 on does the menu bar say so.
    if new:
        check("the item stays lit while the panel is open", is_lit(), drive("lit"))
    for how, does in {
        "the item": "tray", "Escape": "key esc 53 pop", "a click on the window": "click 700 60",
        "another app": "other-app", "another Space": "other-space", "Open Springline": "click 75 596 pop",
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
    says = lambda words: until(lambda: drive("status").strip() == words)
    shows = lambda *words: until(lambda: all(w in (tree := drive("tree")) for w in words) and tree)

    check(
        "the window opens on Limits", shows("Codex, 5-hour: 82% used") and until(lambda: re.fullmatch(r"Checked \d0 sec ago", drive("status").strip())),
        drive("tree", "status"),
    )
    check("and the app is in the Dock", "policy 0" in drive("windows"), drive("windows"))
    screens_are_full()
    said = "Codex, 18% left, running low, 5-hour limit"
    check("the menu bar shows the tightest limit", drive("title").startswith("+18%"), drive("title"))
    check(
        "its tooltip and VoiceOver have the words",
        re.search(rf'tooltip "({said}, as of [^"]+)", read out as "Springline, \1"', drive("item")), drive("item"),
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
        "Tokens asks once for all the days, for the hours of the week and for what fills the limits",
        until(lambda: all(f"GET /v1/{what}" in log.read_text().splitlines() for what in ("ledger", "week", "shares"))),
    )
    check("Tokens shows its chart", shows("New tokens over time", "Of input read from cache"), drive("tree"))
    check("and how old they are", says("Counted 3 hr ago"), drive("status"))
    drive("use Refresh")
    check("the toolbar's Refresh counts the tokens", asked("POST /v1/refresh/tokens"), log.read_text()[-400:])
    check("it says so meanwhile", says("Counted 3 hr ago, counting…"), drive("status"))
    drive("menu Refresh Tokens")
    check("and then that they are new", says("Counted just now"), drive("status"))
    lines = log.read_text().splitlines()
    check(
        "a second press meanwhile does nothing, and no agent was asked for its limits",
        (lines.count("POST /v1/refresh/tokens"), lines.count("POST /v1/refresh")) == (1, 0), log.read_text()[-400:],
    )
    drive("menu As Table")
    check(
        "the menu turns the chart into a table", shows("Together") and "tokens over time" not in drive("tree"),
        drive("tree"),
    )

    page_controls()
    a_year()
    check("its view shows the chart again", shows("New tokens over time"), drive("tree"))

    drive("menu Agents")
    # The letter that stands in for a missing icon is a picture too, so VoiceOver doesn't read it.
    drive("wish no-apps", "key-window", "wait 0.5")
    tree = drive("tree settings")
    check("an agent's name is read without its icon", 'AXButton "Claude Code, ' in tree and "AXImage" not in tree, tree)
    drive("wish no-apps off", "behind")
    drive("use Codex on")
    check(
        "a switch reaches the server", asked('PATCH /v1/sources/codex {"enabled":false,"key":null,"site":null}'),
        log.read_text()[-400:],
    )
    switch = lambda: re.search(r'"Codex on" =(\d)', drive("tree settings"))
    check("and shows where it stands", until(lambda: (s := switch()) and s[1] == "0"), drive("tree settings"))
    drive("use Done", "wait 0.6")

    drive("menu Settings…")
    check(
        "Settings opens and the panel closes",
        until(lambda: is_beside() and '"Springline limits" visible 1' not in drive("windows")), drive("windows", "beside"),
    )

    drive("use Dark")
    check("a choice in Settings is saved", sent('"appearance":"dark"'), log.read_text()[-400:])
    drive("use When a used-up limit opens again")
    check("and so is a switch", sent('"alert_back":false'), log.read_text()[-400:])

    drive("use Count new tokens automatically")
    check("and the one for the tokens", sent('"counts_by_itself":true'), log.read_text()[-400:])

    drive("use Auto", "use Done", "menu Limits", "menu Refresh Limits")
    # The menu is open for a moment, as when someone reads it.
    items = lambda: drive("item-menu", "wait 0.5")
    busy = items()
    check("Refresh asks once", asked("POST /v1/refresh"), log.read_text()[-400:])
    check("the item's own menu can't refresh meanwhile", "(Refresh Limits)" in busy, busy)
    check("and shows all of its items", "all shown" in busy, busy)
    again = until(lambda: "  Refresh Limits" in items())
    check("and can again after it", again, items())


def all_of_panel(log):
    glass()
    panel()


def filmed(ms, *commands):
    """What `watch` in drive.m saw of the window: the time, and how much was drawn in the headline and below it."""
    with tempfile.TemporaryDirectory(prefix="springline-watch-") as d:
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


def beside():
    """How wide the settings are, where they begin, how wide the window is and what has the keyboard."""
    found = re.search(r"settings (-?\d+) at (-?\d+) of (\d+) keys (\w+)", drive("beside"))
    return (*map(int, found.groups()[:3]), found[4])


def is_beside():
    """The settings are all there."""
    wide, left, window, _ = beside()
    return wide == 344 and left + wide == window


def left_of_window():
    return int(re.search(r"visible 1 \d+x\d+ at (-?\d+)", drive("windows"))[1])


def arrow_shows():
    """The arrow of Refresh stands out from the button around it, wherever its colour comes from."""
    with tempfile.TemporaryDirectory(prefix="springline-shot-") as d:
        # In a window that nobody is in it's pale.
        tree = drive("key-window", "wait 0.3", f"shot {d}/a.png", "tree all")
        subprocess.run(["sips", "-s", "format", "bmp", f"{d}/a.png", "--out", f"{d}/a.bmp"], capture_output=True)
        data = pathlib.Path(f"{d}/a.bmp").read_bytes()
    start, across, down, bits = (int.from_bytes(data[i:i + n], "little", signed=True) for i, n in ((10, 4), (18, 4), (22, 4), (28, 2)))
    row, step = (across * bits // 8 + 3) // 4 * 4, bits // 8
    left, wide = map(int, re.search(r'AXButton "Refresh" .*\((-?\d+),-?\d+ (\d+)x\d+\)', tree).groups())
    # Behind it lies one without a title.
    width, height, x = map(int, re.search(r'"(?:Limits|Tokens)" visible 1 (\d+)x(\d+) at (-?\d+),', drive("windows")).groups())
    # The picture can have a margin around the window. The toolbar's buttons have their middle 26 points below the top.
    middle = (left + wide // 2 - x) * 2 + (across - width * 2) // 2
    top = (abs(down) - height * 2) // 2 + 36
    lines = [abs(down) - 1 - y if down > 0 else y for y in range(top, top + 32)]
    seen = [data[start + y * row + x * step] for y in lines for x in range(middle - 16, middle + 16)]
    return max(seen) - min(seen) > 100


def settings_beside():
    """Every way to open the settings and to put them away, and where they leave the page and the keyboard."""
    states = lambda: drive("states")
    page = lambda: int(re.search(r'AXButton "Codex, 5-hour: [^"]*".*?\(-?\d+,-?\d+ (\d+)x', drive("tree"))[1])
    drive("key-window", "wait 0.5")
    whole = page()
    for opens, closes in (
        ("use Settings", "use Settings"), ("menu Settings…", "menu Settings…"), ("key , 43 cmd", "key , 43 cmd"),
        ("menu Agents", "use Done"), ("menu Settings…", "key esc 53"),
    ):
        drive(opens)
        check(f"'{opens}' opens the settings", until(is_beside), beside())
        check("which take the keyboard", beside()[3] == "SpringlineSettings", beside())
        # Beside them it is 716 wide with 20 at each side.
        check("and the page makes room", until(lambda: page() == 676), (whole, page()))
        drive("key-window", closes)
        check(f"'{closes}' puts them away", until(lambda: beside()[0] == 0), beside())
        check("the page has the keyboard again, and its whole width", until(lambda: page() == whole) and "Metal" in beside()[3], beside())
    # The page has the keyboard after a click on it.
    drive("use Settings", "wait 0.6", "click 300 90", "key esc 53")
    check("Escape puts them away from the page too", until(lambda: beside()[0] == 0), beside())
    drive("use Settings", "wait 0.12", "use Settings")
    check("a second click on the gear turns them round halfway", until(lambda: beside()[0] == 0), beside())
    drive("wish still", "use Settings")
    check("with Reduce Motion they are there at once", is_beside(), beside())
    drive("use Settings", "wish still off", "wait 0.3", "behind", "menu Settings…", "wait 0.6")
    for choice, name in (("Dark", "NSAppearanceNameDarkAqua"), ("Light", "NSAppearanceNameAqua")):
        drive(f"use {choice}")
        check(f"{choice} is for the settings too", until(lambda: f"settings {name} " in states()), states())
        check("and for the arrow in the toolbar", until(arrow_shows), choice)
    drive("use Auto", "close", "wait 0.8", "front", "wait 1")
    check("a window that opens again has none", beside()[0] == 0, beside())
    check("the main window can't be made too narrow for its page", "least 720x400" in states(), states())
    drive("size 560 420", "wait 0.4", "close", "wait 0.8", "front", "wait 1")
    check("one that was left narrower opens wide enough", " visible 1 720x" in drive("windows"), drive("windows"))
    whole = page()
    drive("menu Settings…", "wait 0.8")
    check("in a narrow window the settings lie over the page", is_beside() and page() == whole, (beside(), whole, page()))
    segments = lambda: re.findall(r'AXRadioButton "(Limits|Tokens)" =\S* ?\((-?\d+),-?\d+ (\d+)x', drive("tree all"))
    ends = until(lambda: len(found := segments()) == 2 and max(int(x) + int(wide) for _, x, wide in found))
    check("and the tabs stay over what is left of it", ends and ends <= beside()[1] + left_of_window(), (segments(), beside()))
    last_row = lambda: int(re.search(r"Restart if something looks stuck \(-?\d+,(-?\d+)", drive("tree settings"))[1])
    low = int(re.search(r" visible 1 720x\d+ at -?\d+,(-?\d+)", drive("windows"))[1])
    drive("scroll 600 300 -3000", "wait 0.5")
    check("and scroll to their last row", last_row() > low, (last_row(), low))
    drive("use Done", "size 1060 740", "wait 0.6")


def in_window(place):
    """The middle of something in the tree, as the driver's mouse wants it."""
    x, y, wide, tall = map(int, place)
    high, left, low = map(int, re.search(r"visible 1 \d+x(\d+) at (-?\d+),(-?\d+)", drive("windows")).groups())
    return x + wide // 2 - left, high - (y + tall // 2 - low)


def page_controls():
    """The controls on the page of the tokens."""
    shows = lambda *words: until(lambda: all(word in drive("tree") for word in words))
    tree = drive("tree")
    check("the page says which period and view hold", '"7 Days" = selected' in tree and '"Show as Table" = selected' in tree, tree)
    place = r"\((-?\d+),(-?\d+) (\d+)x(\d+)\)"
    found = re.search(r'AXButton "Tokens\. Choose what is counted" = ' + place, tree)
    check("what is counted is a menu", found, tree)
    if found:
        x, y = in_window(found.groups())
        said = drive(f"pull {x} {y} Replies", "wait 0.6")
        names = ("Tokens", "Cost", "Sessions", "Replies")
        check("which offers all four", all(name in said for name in names), said)
        check("and counts the chosen one", until(lambda: '"Replies. Choose' in drive("tree")), drive("tree"))
        drive(f"pull {x} {y} Cost", "wait 0.6")
        check("cost shows in dollars", shows("Cost. Choose", "$", ", at API prices"), drive("tree"))
        locked = "Count cache reads. Cost always includes cache reads"
        check("and the switch for cache reads says why it rests", shows(locked), drive("tree"))
        check("which holds for its menu too", re.search(r"Count Cache Reads\[[^]]*\]-", drive("menus")), drive("menus"))
        drive(f"pull {x} {y} Tokens", "wait 0.6")
        # A menu keeps the mouse button's release to itself, and the page mustn't wait for it.
        check("the page takes the next press", "pressed 1" in drive("press Day", "wait 0.3"), drive("tree"))
    check("the page says what the tokens would cost", shows("At API prices"), drive("tree"))
    drive("press How this is calculated", "wait 0.8")
    check("and how that is calculated", shows("It isn't what you paid", "looked up on", "platform.claude.com"), drive("tree"))
    drive("press How this is calculated", "wait 0.8")
    check("until it is closed again", until(lambda: "It isn't what you paid" not in drive("tree")), drive("tree"))
    # One switch for everything that counts tokens here.
    check("without cache reads the page says new tokens", shows("New tokens per session", "with their new tokens"), drive("tree"))
    drive("press Count cache reads", "wait 0.8")
    check("the switch counts them everywhere", shows("Cache reads included.", "Tokens per session", "with their tokens"), drive("tree"))
    check("and keeps the choice", "Count cache reads\" =1" in drive("tree"), drive("tree"))
    drive("menu Count Cache Reads", "wait 0.8")
    check("the menu takes it back", shows("New tokens per session", "with their new tokens"), drive("tree"))
    # A day has its hours as lines or bars, and its sessions on a timeline.
    drive("press Earlier", "wait 0.5")
    # The hours come with an answer of their own.
    check("a day shows its hours as lines at first", shows('"Show Hours as Lines" = selected', "New tokens over time"), drive("tree"))
    drive("press Show Sessions", "wait 0.4")
    tree = drive("tree")
    block = re.search(r'AXButton "" =(.+?)\. Opens the session below ' + place, tree)
    check("a day shows its sessions as blocks", block, tree)
    if block:
        drive("click %d %d" % in_window(block.groups()[1:]))
        opened = r"from its first reply to its last.*? " + place
        check("a click on one opens it in the list", until(lambda: re.search(opened, drive("tree"))), drive("tree"))
        time.sleep(0.8)
        found = re.search(opened, drive("tree"))
        y = found and in_window(found.groups())[1]
        check("and the page has gone there", y and 60 < y < 740, (y, found and found[0]))
        drive("scroll 500 500 3000", "wait 0.4")
    drive("press Show Hours as Bars", "wait 0.4")
    check("the bars can be for its hours", "New tokens over time" in drive("tree"), drive("tree"))
    drive("menu Export as CSV…", "wait 1.5")
    check("Export asks where the file goes", "NSSavePanel" in drive("windows"), drive("windows"))
    with tempfile.TemporaryDirectory() as folder:
        drive(f"save {folder}", "wait 1")
        files = list(pathlib.Path(folder).glob("Springline *.csv"))
        first = files and files[0].read_text().splitlines()[0]
        check("and writes the hours of that day", first == ("Date,Hour,Agent,New tokens,US dollars at API prices,"
              "Tokens without a price"), (files, first))
    drive("press Show Hours as Lines", "press 7 Days", "press Show as Lines", "press Today", "wait 1")
    the_lines()


def the_lines():
    """The chart as lines answers to the mouse and the keys, and rests when nobody touches it."""
    place = r"\((-?\d+),(-?\d+) (\d+)x(\d+)\)"
    chart = lambda: re.search(r'=((?:So far, )?[^="]*?(?:tokens over time|: )[^="]*) \((-?\d+),(-?\d+) (\d+)x242\)', drive("tree"))
    found = chart()
    check("the week shows as lines", found and "tokens over time" in found[1], drive("tree"))
    if not found:
        return
    x, y = in_window((*found.groups()[1:], 242))
    wide = int(found[4])
    drive(f"move {x} {y}", "wait 0.3")
    check("the pointer says what a day had", until(lambda: "over time" not in chart()[1]), chart()[1])
    day = chart()[1]
    drive(f"move {x + wide // 2 - 12} {y}", "wait 0.3")
    check("and that today isn't over", chart()[1].startswith("So far, "), chart()[1])
    drive("move 5 300", "wait 0.6")
    before = int(drive("frames"))
    time.sleep(1)
    check("nothing is drawn while nobody touches it", int(drive("frames")) - before <= 1, int(drive("frames")) - before)
    drive(f"click {x} {y}", "wait 0.8")
    check("a click opens the day", '"Day" = selected' in drive("tree"), drive("tree"))
    drive("key esc 53", "wait 0.8")
    check("and Escape goes back to the week", '"7 Days" = selected' in drive("tree"), (day, drive("tree")))


def a_year():
    """Days are chosen in the year with the mouse and with the keys, and Escape takes everything back."""
    shows = lambda *words: until(lambda: all(word in drive("tree") for word in words))
    place = r"\((-?\d+),(-?\d+) (\d+)x(\d+)\)"
    year = re.search(r"=Your year.*? " + place, drive("tree"))
    check("the year is there and says what is chosen", year, drive("tree"))
    if not year:
        return
    x, y = in_window(year.groups())
    drive(f"move {x} {y}", "wait 0.2", f"down {x} {y}", f"drag {x + 30} {y}", f"drag {x + 70} {y}", "wait 0.2")
    check("dragging over it chooses days while the button is down", "days before." in drive("tree"), drive("tree"))
    drive(f"up {x + 70} {y}")
    check("a button for Today comes with days that are over", shows('AXButton "Today"'), drive("tree"))
    drive("key left 123", "wait 0.2")
    one = drive("tree")
    check("an arrow key goes on to one day", '"Day" = selected' in one, one)
    drive("key right 124 shift", "wait 0.2")
    check("and with Shift it adds days", "the 8 days before" in drive("tree"), drive("tree"))
    drive("key esc 53")
    check("Escape goes back to the week", shows('"7 Days" = selected', "the week before"), drive("tree"))
    codex = re.search(r"=Codex\. Shows only this agent " + place, drive("tree"))
    check("the agents are named below it", codex, drive("tree"))
    if codex:
        x, y = in_window(codex.groups())
        drive(f"click {x} {y}")
        check("a click on one looks only at that", shows("Codex used", "=Filter Codex"), drive("tree"))
        drive("press Open Codex", "wait 0.6")
        check("and its own page is one press away", shows("Where these numbers come from"), drive("tree"))
        drive("key esc 53", "wait 0.6")
        check("which goes back to the same", shows("Codex used", "=Filter Codex"), drive("tree"))
        drive("key esc 53")
        check("Escape takes the filter away, too", shows("You used"), drive("tree"))
    frames = lambda: int(drive("frames"))
    drive("move 5 300", "wait 1")
    before = frames()
    time.sleep(1)
    check("and then nothing is drawn any more", frames() - before <= 1, frames() - before)


def screens_are_full():
    """No screen is empty for a moment, not even the first time."""
    for screen in ("Tokens", "Limits"):
        seen = filmed(900, f"menu {screen}")
        empty = [ms for ms, _, page in seen if page < 300]
        check(f"{screen} is there at once", len(seen) > 30 and not empty, (len(seen), empty))


def tiles():
    """The tiles of the looks in Settings: whether each is chosen, and its place on the screen."""
    found = re.findall(r'AXRadioButton "(\w+)" =(\d) \((-?\d+),(-?\d+) (\d+)x(\d+)\)', drive("tree settings"))
    return {name: (on == "1", *map(int, place)) for name, on, *place in found}


def clicks_on_looks():
    """A look is chosen by a click anywhere on its tile, however quick, slow or unsteady the hand is."""
    drive("menu Settings…", "wait 0.8")
    high, left, top = map(int, re.search(r"visible 1 \d+x(\d+) at (-?\d+),(-?\d+)", drive("windows")).groups())
    all_tiles = tiles()
    missed = []
    ways = {
        "quick": "down {x} {y}|up {x} {y}",
        "slow": "down {x} {y}|wait 0.4|up {x} {y}",
        "unsteady": "down {x} {y}|wait 0.05|drag {x2} {y2}|wait 0.05|up {x2} {y2}",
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
    drive("use Done", "wait 0.6")


def settings(log):
    """The gear, the tiles of the looks, and every way in and out."""
    until(lambda: "Codex, 5-hour" in drive("tree"))
    drive("size 1060 740", "wait 0.3")
    gear = re.search(r'AXButton "Settings" =.*\((-?\d+),(-?\d+) (\d+)x(\d+)\)', drive("tree all"))
    check("the toolbar has a button for Settings", gear, drive("tree all"))
    if gear:
        left, low, wide, tall = map(int, gear.groups())
        high, x, y = map(int, re.search(r'visible 1 \d+x(\d+) at (-?\d+),(-?\d+)', drive("windows")).groups())
        # In a window behind others the first click only brings it forward, as everywhere on the Mac.
        drive("key-window", f"click {left + wide // 2 - x} {high - (low + tall // 2 - y)}")
        check("a click on it opens them", until(is_beside), beside())
        drive("behind")
    clicks_on_looks()
    choose("Classic")
    alerts_while_closed()
    settings_beside()


def picture():
    """The window's pixels below the toolbar."""
    with tempfile.TemporaryDirectory(prefix="springline-shot-") as d:
        file, plain = f"{d}/a.png", f"{d}/a.bmp"
        drive(f"shot {file}")
        subprocess.run(["sips", "-s", "format", "bmp", file, "--out", plain], capture_output=True)
        data = pathlib.Path(plain).read_bytes()
        # A BMP goes from its lowest row up.
        return data[len(data) // 10: len(data) * 8 // 10]


def is_like(a, b):
    """All but a few pixels are the same. A few seconds more can change a word."""
    step = 97
    pairs = list(zip(a[::step], b[::step]))
    return len(a) == len(b) and sum(abs(x - y) > 24 for x, y in pairs) < len(pairs) * 0.01


def agent_page(log):
    """The page of one agent: every way to it and back."""
    until(lambda: "Codex, 5-hour" in drive("tree"))
    sent = lambda part: until(lambda: part in log.read_text())
    title = lambda name: until(lambda: f'"{name}" visible 1' in drive("windows"))
    there = lambda words: until(lambda: words in drive("tree"))
    origin = "Where these numbers come from"
    drive("size 1060 740", "key-window", "move 900 60", "scroll 400 500 -150", "wait 0.8")
    before = picture()
    seen = filmed(1300, "press Codex")
    check("an agent's name on the page opens its own", title("Codex") and there(origin), drive("tree"))
    check("nothing is empty on the way", len(seen) > 30 and min(page for *_, page in seen) > 300, seen)
    check("its tokens are asked for alone", sent("by=project&bucket=day&agent=codex"), log.read_text()[-400:])
    check("and the lines for its settings", sent("GET /v1/connect/codex"), log.read_text()[-400:])
    check("and shown", there("~/.agent/settings.json"), drive("tree"))
    check("there is a way back in the toolbar", '"Back"' in drive("tree all"), drive("tree all"))
    drive("wait 1")
    frames = int(drive("frames"))
    drive("wait 2")
    still = int(drive("frames")) - frames
    check("and then the window is still", still <= 2, still)
    for back in ("key [ 33 cmd", "key esc 53", "menu Back", "use Back"):
        drive("press Codex", "wait 0.7", back, "wait 0.7")
        check(f"'{back}' leads back", title("Limits") and origin not in drive("tree"), drive("windows"))
    drive("wait 0.5")
    check("to where the page was", is_like(before, picture()))

    drive("menu Tokens", "wait 0.6", "menu Agents", "wait 0.6", "use Devin, Last reply 15 min ago")
    check("a row of the settings opens the agent's page beside them", title("Devin") and is_beside(), drive("windows"))
    check("one that names no projects shows its models", there("glm-5.4"), drive("tree"))
    drive("press How this is calculated", "wait 0.8")
    check("it says how its cost is calculated", there("It isn't what you paid"), drive("tree"))
    drive("press How this is calculated", "wait 0.8")
    check("and one without limits has no part for them", "Used So Far" not in drive("tree"), drive("tree"))
    drive("use Refresh")
    check("Refresh counts its tokens and asks nobody for limits", sent("POST /v1/refresh/tokens") and
          "POST /v1/refresh\n" not in log.read_text(), log.read_text()[-400:])
    # Blood presses only what can be seen.
    drive("use Done", "wait 0.6", "scroll 500 500 -3000", "wait 0.4", "press Devin on")
    check("its switch reaches the server", sent('PATCH /v1/sources/devin {"enabled":false'), log.read_text()[-400:])
    check("and the page says so", there("Devin is off."), drive("tree"))
    drive("menu Limits")
    check("a tab leads to its overview", title("Limits"), drive("windows"))

    check("the status says who needs a look", "Claude Code needs a look" in drive("status"), drive("status"))
    drive("use " + drive("status").strip())
    check("and leads to that agent", title("Claude Code") and there("It didn't answer within 20 seconds."), drive("tree"))
    # On the screen a larger y is higher up. The page itself comes after the overview that it lies over.
    high = lambda words, tree: int(re.findall(re.escape(words) + r'[^\n]*\(-?\d+,(-?\d+) ', tree)[-1])
    tree = drive("tree")
    check(
        "whose page begins with what is wrong and the switch",
        "Needs a look · Tried 3 min ago, last answer 19 min ago" in tree
        and high("It didn't answer within 20 seconds.", tree) > high("Claude, 5-hour", tree), tree,
    )
    drive("close", "wait 0.8", "front", "wait 1")
    check("a window that opens again shows the overview", title("Limits"), drive("windows"))
    drive("wish still", "press Codex", "wait 0.1")
    check("with Reduce Motion the page is there at once", title("Codex") and there(origin), drive("tree"))
    drive("wish still off", "menu Limits", "behind")


def fresh(log):
    """How old the limits are is never out of sight, Refresh shows what it does, and how often agents are asked."""
    sent = lambda part: until(lambda: part in log.read_text())
    status = lambda: drive("status").strip()
    wheel = lambda which: (found := re.search(rf"{which} (\w+)", drive("wheels"))) and found[1]
    aged = lambda: until(lambda: re.match(r"(Checked )?(just now|\d+ (sec|min) ago)", status()))

    until(lambda: "OpenCode refused the key" in drive("tree"))
    check("an error doesn't hide how old the figures are", aged() and "need a look" in status(), status())
    for how in ("size 720 740", "menu Settings…", "size 1060 740"):
        drive(how, "wait 0.7")
        check(f"nor after '{how}'", aged(), status())
    check("each agent has a time on the page, also one that never answered", "Tried 40 sec ago" in drive("tree") or "Tried 50 sec ago" in drive("tree"), drive("tree"))
    check("the server hears that someone looks", sent('POST /v1/watch {"open":true}'), log.read_text()[-400:])

    note = lambda: drive("tree settings")
    check("the settings say how agents are asked", "Springline asks all your agents at the same time." in note(), note())
    drive("menu Every 2 minutes")
    check("the menu has the same choice", sent('"check_every":2,'), log.read_text()[-400:])
    check("so short a time comes with a warning", until(lambda: "make an agent stop answering for a while" in note()), note())
    drive("menu Only when I refresh")
    check("and it goes with it", until(lambda: "only as new as your last refresh" in note()), note())
    drive("menu Every 5 minutes", "use Done", "wait 0.6")

    check("the toolbar's arrow rests", wheel("window") == "rests", drive("wheels"))
    drive("menu Refresh Limits", "wait 0.4")
    check("it turns while agents are asked", wheel("window") == "turns" and "checking…" in status(), (drive("wheels"), status()))
    check("and tells when one couldn't be read", until(lambda: wheel("window") == "failed"), drive("wheels"))
    check("then it rests again", until(lambda: wheel("window") == "rests"), drive("wheels"))

    # The Tokens page has a time and an arrow of its own.
    drive("menu Tokens", "wait 0.5")
    # Refused keys have nothing to do with the count, files that can't be read do.
    check("on Tokens it is about the count alone", status() == "Counted 3 hr ago, Antigravity needs a look", status())
    drive("menu Refresh Tokens", "wait 0.3")
    check("the arrow turns while tokens are counted", wheel("window") == "turns" and "counting…" in status(), (drive("wheels"), status()))
    drive("menu Limits", "wait 0.2")
    check("but not on Limits", wheel("window") == "rests" and "ing…" not in status(), (drive("wheels"), status()))
    drive("menu Tokens")
    check("the count's time is new", until(lambda: status().startswith("Counted just now")), status())
    drive("menu Limits", "wait 0.4")

    names = ("Codex", "Claude", "Antigravity", "OpenCode Go", "ZCode")
    order = lambda tree: sorted(names, key=lambda name: (at := re.search(rf"[\"=]{name}\b", tree)) and at.start() or 1 << 30)
    check("whoever has no limits comes last on the page", order(drive("tree")) == list(names), drive("tree"))
    drive("tray", "wait 1.4")
    size = re.search(r'"Springline limits" visible 1 (\d+)x(\d+)', drive("windows"))
    check("the panel opens", bool(size), drive("windows"))
    if size:
        pop = lambda: drive("tree pop")
        check("and in the panel", order(pop()) == list(names), pop())
        check("it says how old its figures are and when the next ones come", "Updated " in pop() and "Next check in 5 min" in pop(), pop())
        before = log.read_text().count("POST /v1/refresh")
        click = f"click {int(size[1]) - 61} {int(size[2]) - 26} pop"
        drive(click, "wait 0.3", click, "wait 0.3")
        check("its arrow turns too", wheel("panel") == "turns" and "Checking…" in pop(), (drive("wheels"), pop()))
        check("and a second click meanwhile does nothing", log.read_text().count("POST /v1/refresh") - before == 1, log.read_text()[-400:])
        check("it names who couldn't be read", until(lambda: "Couldn't check ZCode" in pop()), pop())
        check("and rests again", until(lambda: wheel("panel") == "rests" and "Next check" in pop()), drive("wheels"))
        drive("tray", "wait 0.6")
    drive("close")
    check("with nothing open the server hears that too", sent('POST /v1/watch {"open":false}'), log.read_text()[-400:])


# A limit of the made-up day that isn't picked at first, and what the look tells once it is.
PICKS = {
    "Air": (r"Claude, Weekly: 39% left", "At this pace", "a limit shows its way through the sky"),
    "Instrument": (r"Codex, Weekly: 73% left", "Codex, weekly", "it turns its large gauge to another limit"),
    "Companion": (r"Claude, 5-hour: 62% left", "Claude, 5-hour", "it tells the story of another limit"),
}


def in_look(look):
    """The panel and the page of a look work like Classic's."""
    def work(log):
        drive("size 1060 740")
        choose(look)
        if look in PICKS:
            limit, told, name = PICKS[look]
            saved = until(lambda: f'"look":"{look.lower()}"' in log.read_text())
            check(f"{look} is saved", saved, log.read_text()[-400:])
            check("and is there at once", until(lambda: "5-hour: 18% left" in drive("tree")), drive("tree"))
            check("it has no use for Classic's two ways", "Used So Far" not in drive("tree all"), drive("tree all"))
            button = re.search(rf'AXButton "({limit}[^"]*)"', drive("tree"))
            drive(f"press {button[1]}" if button else "tree", "wait 1")
            check(name, until(lambda: told in drive("tree")), drive("tree"))
            is_open = lambda: '"Springline limits" visible 1' in drive("windows")
            motion(is_open, look)
            drive("tray")
            until(lambda: not is_open())
        drive("wait 1.5")
        steady(look)
        unseen(look)
        used_or_left(look, log)

    return work


def choose(choice):
    """Makes a choice in Settings, which has to be open for it."""
    drive("behind", "menu Settings…", "wait 0.6")
    said = drive(f"use {choice}")
    check(f"Settings offers {choice}", "no control" not in said, said)
    drive("use Done", "behind", "wait 0.6")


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
    for wait, icon_only in ((60, False), (150, False), (20, True), (40, True), (60, True), (80, True), (150, True)):
        port = free_port()
        start_with(icon_only)
        with tempfile.TemporaryDirectory(prefix="springline-quit-") as d:
            subprocess.run(["scripts/drive.sh", "open", d, str(port)], cwd=ROOT, env=env, capture_output=True)
            pid = int((PARTS / "app.pid").read_text())
            (PARTS / "drive").write_text(f"quit {wait}\n")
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
    held = lambda: megabytes(int((PARTS / "app.pid").read_text()))
    ours = lambda: visible("Springline", "Springline limits", "Limits")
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
    check("the first click opens the panel", ours() == ["Springline limits"], drive("windows"))
    check("which has the newest figure", "5-hour: 70% used" in (tree := drive("tree pop")), tree)
    drive("tray", "wait 1")
    check("the second closes it, still without a Dock icon", (ours(), in_dock()) == ([], False), drive("windows"))
    check("after that the app holds less than 25 MB", until(lambda: held() < 25, 15), held())

    drive("front")
    check("opening the app again opens its window", until(lambda: ours() == ["Limits"]), drive("windows"))
    check("and puts it in the Dock", in_dock(), drive("windows"))
    menu = drive("app-menu")
    check("its menu has the app's name", "Quit Springline Test\n" in menu and "Hide Springline Test\n" in menu, menu)
    drive("close", "wait 1")
    check("closing it takes it out again", (ours(), in_dock()) == ([], False), drive("windows"))
    check("and the app holds less than 40 MB", until(lambda: held() < 40, 15), held())


def icon_only_settings(log):
    drive("wait 0.5", "item-menu Settings…")
    check("Settings opens the window from the icon's own menu", until(lambda: visible("Limits")), drive("windows"))
    check("with the settings in it", until(is_beside), beside())
    drive("active", "wait 1")
    check("and a menu for its keys", "Quit Springline Test\n" in drive("app-menu"), drive("app-menu"))
    drive("close", "wait 1", "item-menu Open Springline")
    check("Open Springline opens the window", until(lambda: visible("Limits")), drive("windows"))
    check("without them", beside()[0] == 0, beside())


ICON_QUIT = "item-menu Quit Springline"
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


def on_bar(case):
    """Whether it opens the menu bar item's panel or menu."""
    how, steps, _ = case
    return any(word.startswith(("tray", "item-menu")) for word in (how, *steps))


def quits_in_time(how, steps, icon_only):
    """The menu keeps the release of the mouse button to itself. An app that waits for it hangs for good."""
    def work(log):
        pid = int((PARTS / "app.pid").read_text())
        # Right after the start the icon can still be missing from the menu bar, and a click on it goes nowhere.
        check("the icon is in the menu bar", until(lambda: drive("title").strip()))
        drive("wait 0.5", *steps)
        # Not with drive(), which would wait for an app that has gone.
        (PARTS / "drive").write_text(how + "\n")
        began = time.time()
        ended = until(lambda: not runs(pid), 5)
        took = time.time() - began
        start = "with only the icon" if icon_only else "with the window"
        after = " after " + ", ".join(s for s in steps if not s.startswith("wait")) if steps else ""
        check(f"started {start}, '{how}'{after} ends the app within 1.5 seconds", ended and took < 1.5, took)

    on_a_test_copy(work, icon_only=icon_only)


def set_up_first(log):
    seen = until(lambda: '"Welcome" visible 1' in drive("windows"))
    check("whoever hasn't set Springline up gets the window all the same", seen, drive("windows"))


def first_minute():
    """From the first page to the menu bar, with a server and made-up agents of its own."""
    global port
    port = free_port()
    with tempfile.TemporaryDirectory(prefix="springline-first-") as d:
        home, data = pathlib.Path(d) / "home", pathlib.Path(d) / "data"
        home.mkdir()
        data.mkdir()
        small = {**os.environ, "SPRINGLINE_PADDING": "2000", "SPRINGLINE_TIMES": "8"}
        subprocess.run([sys.executable, "scripts/first_minute.py", "--home", str(home)], cwd=ROOT, env=small, check=True)
        env = {**os.environ, "APP": str(APP), "HOME": str(home), "USER": "ada", "PATH": f"{home}/bin:/usr/bin:/bin:/usr/sbin:/sbin"}
        start_with(False)
        opened = subprocess.run(["scripts/drive.sh", "open", str(data), str(port)], cwd=ROOT, env=env, capture_output=True, text=True)
        check("the app starts", opened.returncode == 0, opened.stdout + opened.stderr)
        pid = int((PARTS / "app.pid").read_text())
        try:
            from_the_choice_to_the_menu_bar()
        finally:
            if runs(pid):
                drive("quit")
            check("Quit ends the app and its server", until(lambda: not runs(pid) and not listens(port)))


def from_the_choice_to_the_menu_bar():
    ours = lambda: visible("Springline limits")
    says = lambda words, where="tree": words in drive(where)
    frames = lambda: int(drive("frames"))
    check("the first page counts the agents", until(lambda: says("Springline found four agents on this Mac.")), drive("tree"))
    time.sleep(1.5)
    drive("press Look Around with Sample Numbers")
    check("they can look around first", until(lambda: says("These are sample numbers, not yours.") and says("Codex, 5-hour"), 10), drive("tree"))
    drive("press Use My Own")
    check("and are back at the choice", until(lambda: says("Springline found four agents on this Mac.")), drive("tree"))
    time.sleep(1.5)
    before = frames()
    time.sleep(1.5)
    check("and rests until someone chooses", frames() - before < 4, frames() - before)
    drive("press Read My History")
    check("the reading begins in the same window", until(lambda: says("new tokens so far")), drive("tree"))
    # The limits' bars have filled by then.
    until(lambda: says("back to "))
    before, began = frames(), time.time()
    time.sleep(1.5)
    pace = (frames() - before) / (time.time() - began)
    check("and draws about ten pictures a second", pace < 16, pace)
    drive("cover")
    # macOS takes a moment to say so.
    time.sleep(2.5)
    before = frames()
    time.sleep(1)
    check("and none while nobody can see it", frames() - before < 2, frames() - before)
    drive("cover off")
    check("then it looks back", until(lambda: says("You were active on"), 40), drive("tree"))
    switches = re.findall(r'AXCheckBox ".*?" =(\d)', drive("tree"))
    check("with all three switches off", switches == ["0", "0", "0"], switches)
    drive("press Done")
    check("the arch leaves and the panel opens under the item", until(lambda: "Springline limits" in ours(), 6), drive("windows"))
    check("and says once where it is", until(lambda: says("Your headroom is always up here.", "tree pop")), drive("tree pop"))
    check("while the window shows the Tokens page", says("You used "), drive("tree"))
    drive("tray")
    until(lambda: "Springline limits" not in ours())
    time.sleep(0.5)
    drive("tray")
    until(lambda: "Springline limits" in ours())
    check("the next time it says how the limits are", not says("Your headroom is always up here.", "tree pop"))


def runs(pid):
    return subprocess.run(["kill", "-0", str(pid)], capture_output=True).returncode == 0


def listens(port):
    """The programs that listen on a test's own port."""
    found = subprocess.run(["lsof", "-t", f"-iTCP:{port}", "-sTCP:LISTEN"], capture_output=True, text=True)
    return found.stdout.split()


def start_with(icon_only):
    """Sets the test copy's own switch for it."""
    switch = ["defaults", "write", f"fun.springline.app.test{PARTS.name.removeprefix('parts').replace('-', '.')}", "StartsWithIconOnly", "-bool", str(icon_only)]
    subprocess.run(switch, capture_output=True)


def plans(log):
    """What someone pays for their plans: typed into the settings, and what the pages say of it."""
    until(lambda: "Codex, 5-hour" in drive("tree"))
    there = lambda *words: until(lambda: all(word in drive("tree") for word in words))
    beside_it = lambda *words: until(lambda: all(word in drive("tree settings") for word in words))
    kept = lambda part: until(lambda: part in log.read_text().rsplit("PUT /v1/settings", 1)[-1])
    drive("size 1060 740", "key-window", "menu Tokens", "wait 1.2", "scroll 500 400 -700", "wait 0.5")
    check("without a price there is only a question", there("What do your plans give you?") and "What your plans give you" not in drive("tree"), drive("tree"))
    drive("press Enter What You Pay", "wait 1")
    check("it opens the settings at an agent, with the field ready", beside_it("Amount in US dollars") and "NSText" in beside()[3], (beside(), drive("tree settings")))
    check("which offer the maker's price", beside_it("a month", "List prices from"), drive("tree settings"))
    check("and enter none", '"plan_prices":[{' not in log.read_text(), log.read_text()[-300:])
    drive("type 19,99", "wait 0.6")
    check("what they type is kept, in cents", kept('"plan_prices":[{"agent":"codex","cents":1999,"yearly":false,"from":0}]'), log.read_text()[-900:])
    check("and shows as it is meant", beside_it("You pay $19.99 a month", "19.99"), drive("tree settings"))
    check("the page sets the plan against its tokens", there("What your plans give you", "Your Codex plan costs", "times as much"), drive("tree"))
    drive("type abc", "wait 0.5")
    check("something else isn't taken, and it says so", beside_it("Enter an amount such as 20 or 19.99.", "19.99"), drive("tree settings"))
    drive("type 100", "wait 0.5", "use Undo", "wait 0.5")
    check("Undo takes the last change back", kept('"cents":1999'), log.read_text()[-900:])
    drive("use Add an Earlier Price", "wait 0.6")
    check("an earlier price has the day that the later one began", beside_it("since", "before that", "The first day of this price"), drive("tree settings"))
    check("and is kept", kept('"from":0}]') and log.read_text().rsplit("PUT /v1/settings", 1)[-1].count('"agent":"codex"') == 2, log.read_text()[-900:])
    drive("use Undo", "wait 0.5", "use Codex: You pay $19.99 a month", "wait 0.6")
    check("it folds up again", until(lambda: "Amount in US dollars" not in drive("tree settings")), drive("tree settings"))
    drive("wait 1")
    frames = int(drive("frames"))
    drive("wait 3")
    check("and then nothing is drawn", int(drive("frames")) - frames <= 2, drive("frames"))
    drive("use Done", "wait 0.6", "menu Limits", "wait 0.8", "press Codex", "wait 0.8")
    check("the agent's page says whether it has paid for itself", there("What your plan gives you", "Paid for itself"), drive("tree"))
    drive("key-window", "scroll 500 400 -3000", "wait 0.5", "press Change", "wait 1")
    check("and has the way to change it", beside_it("Amount in US dollars"), drive("tree settings"))
    # The tokens of the month so far come to a known sum, and each count adds four dollars.
    cost = float(re.search(r"tokens would cost \$([\d,.]+)", drive("tree"))[1].replace(",", ""))
    drive(f"type {cost + 2:.2f}", "wait 1", "use Done", "wait 0.8", "scroll 500 400 3000", "wait 0.4")
    check("with a higher price there is a rest to go", there("to go this month"), drive("tree"))
    frames = int(drive("frames"))
    drive("use Refresh", "wait 3.5")
    # Just after midnight the newest reply is of yesterday, and then the page names that day.
    check("the moment that it has paid for itself is seen", there("Paid for itself"), drive("tree"))
    drive("wait 1")
    frames = int(drive("frames"))
    drive("wait 3")
    check("and is over soon", int(drive("frames")) - frames <= 2, drive("frames"))


def on_a_test_copy(work, icon_only=False, pose={}):
    """Opens the app on a made-up day, does `work` with the log of what the app asks its server, and quits."""
    global port
    port = free_port()
    with tempfile.TemporaryDirectory(prefix="springline-window-") as d:
        log = pathlib.Path(d) / "asked.log"
        with log.open("w") as out:
            server = subprocess.Popen(
                [sys.executable, "scripts/sample-server.py", d, str(port), json.dumps(pose)], cwd=ROOT, stdout=out,
            )
        until((pathlib.Path(d) / "client-token").exists)
        env = {**os.environ, "APP": str(APP)}
        start_with(icon_only)
        try:
            opened = subprocess.run(
                ["scripts/drive.sh", "open", d, str(port)], cwd=ROOT, env=env, capture_output=True,
                text=True,
            )
            check("the app starts", opened.returncode == 0, opened.stdout + opened.stderr)
            pid = int((PARTS / "app.pid").read_text())
            work(log)
            if runs(pid):
                drive("quit")
            check("Quit ends the app", until(lambda: not runs(pid)))
        finally:
            if opened.returncode == 0 and runs(pid):
                subprocess.run(["kill", str(pid)])
            server.kill()
            server.wait()


def on_icon():
    on_a_test_copy(icon_only, icon_only=True)
    on_a_test_copy(icon_only_settings, icon_only=True)


def samples(log):
    """Looking around with sample numbers, from the Help menu and back. The server beside the app makes them up."""
    bar = "These are sample numbers, not yours."
    asked = lambda: log.read_text().count("\n")
    title = lambda: drive("title").strip()
    look = lambda name: drive("menu Settings…", "wait 0.6", f"use {name}", "wait 0.4", "use Done", "wait 0.6")
    until(lambda: "Codex, 5-hour" in drive("tree"))
    before = until(title)
    check("nothing is said of samples before", bar not in drive("tree"))
    drive("menu Look Around with Sample Numbers")
    check("the sample numbers come up", until(lambda: "Codex, 5-hour" in (now := drive("tree")) and bar in now, 10), drive("tree"))
    check("from a server at the next port", listens(port + 1))
    check("the menu bar shows none of them", title() == "TEST" and "showing sample numbers" in drive("item"), drive("item"))
    for page in ("Tokens", "Limits"):
        drive(f"menu {page}", "wait 1")
        check(f"{page} says that they are samples", bar in drive("tree"), drive("tree"))
    drive("tray", "wait 1.5")
    check("and so does the panel", until(lambda: "Sample numbers" in drive("tree pop")), drive("tree pop"))
    drive("tray", "wait 0.8")
    alerts, quiet = int(drive("alerts")), asked()
    news(alert={"title": "Codex runs out soon", "body": "Made up for a test"})
    check("a real alert comes all the same", until(lambda: int(drive("alerts")) > alerts), drive("alerts"))
    look("Air")
    check("what is chosen there isn't saved with the real server", "PUT /v1/settings" not in log.read_text())
    check("which is only asked what it was before", asked() - quiet < 8, log.read_text()[-600:])
    drive("press Use My Own")
    check("one click leads back", until(lambda: bar not in drive("tree") and title() == before), drive("tree"))
    check("only the look stays", until(lambda: '"look":"air"' in log.read_text().rsplit("PUT /v1/settings", 1)[-1]), log.read_text()[-600:])
    check("and its server is gone", until(lambda: not listens(port + 1)))
    drive("menu Look Around with Sample Numbers")
    until(lambda: bar in drive("tree"), 10)
    until(lambda: listens(port + 1), 10)
    drive("close")
    check("closing the window ends it too", until(lambda: title() == before and not listens(port + 1)), drive("item"))
    drive("item-menu Open Springline")
    check("and the real numbers are there again", until(lambda: "Codex, 5-hour" in (now := drive("tree")) and bar not in now), drive("tree"))
    drive("menu Look Around with Sample Numbers")
    until(lambda: listens(port + 1), 10)


def quits(cases):
    for case in cases:
        quits_in_time(*case)


def starts():
    on_a_test_copy(set_up_first, icon_only=True, pose={"first": True})
    quits_while_starting({**os.environ, "APP": str(APP)})


PART = {
    "panel": lambda: on_a_test_copy(all_of_panel),
    "settings": lambda: on_a_test_copy(settings),
    "walk": lambda: on_a_test_copy(walk),
    "agent": lambda: on_a_test_copy(agent_page, pose={"every": True, "wrong": "claude"}),
    **{look.lower(): lambda look=look: on_a_test_copy(in_look(look)) for look in (*PICKS, "Classic")},
    # Only with the tokens of Codex: whose cost most, and whose are the newest, depends on the day.
    "plans": lambda: on_a_test_copy(plans, pose={"every": True, "alone": "codex"}),
    "fresh": lambda: on_a_test_copy(fresh, pose={"every": True, "case": "refused", "unread": "agy", "slow": {"claude": 2}, "fails": ["zcode"]}),
    "samples": lambda: on_a_test_copy(samples),
    "memory": lambda: on_a_test_copy(memory),
    "pictures": lambda: on_a_test_copy(pictures, pose={"every": True}),
    "icon": on_icon,
    "quits": lambda: quits([case for case in QUITS if not on_bar(case)]),
    "quits-on-icon": lambda: quits([case for case in QUITS if on_bar(case)]),
    "starts": starts,
    "first": first_minute,
}


# macOS lets only one item of the menu bar be open. So the parts that open one take turns, and these go beside them.
ASIDE = ("settings", "agent", "plans", "starts", "quits")


def all_parts(names):
    """Each part in a process and with a copy of the app of its own, two at a time."""
    def run(name):
        env = {**os.environ, "SPRINGLINE_PARTS": f"build/parts-{name}"}
        return subprocess.run([sys.executable, __file__, str(APP), name], env=env, capture_output=True, text=True)

    wrong = []
    with concurrent.futures.ThreadPoolExecutor(1) as bar, concurrent.futures.ThreadPoolExecutor(1) as aside:
        work = [(name, (aside if name in ASIDE else bar).submit(run, name)) for name in names]
        for name, done in ((name, job.result()) for name, job in work):
            print(f"# {name}\n{done.stdout}{done.stderr}", flush=True)
            if done.returncode:
                wrong.append(name)
            shutil.rmtree(ROOT / f"build/parts-{name}", ignore_errors=True)
    print("FAIL  in the parts " + ", ".join(wrong) if wrong else "all parts passed")
    return wrong


def main():
    names = ONLY or list(PART)
    if len(names) > 1:
        return 1 if all_parts(names) else 0
    PART[names[0]]()
    start_with(False)
    print(f"\n{failures} failed" if failures else "\nall passed")
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
