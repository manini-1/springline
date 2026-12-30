#!/usr/bin/env python3
"""Checks what the built server does when things go wrong: a locked data file, a full disk, a stop
in the middle, files it can't read and figures that can't be right.

    scripts/check-faults.py path/to/springline

Each case has a made-up home folder and a server of its own, so they run side by side. The full disk
is a small disk image, which is made and removed again.
"""
import concurrent.futures, pathlib, socket, sqlite3, subprocess, sys, tempfile, time

from made_up import *


class Case:
    """A home folder with a server, and shorthands for looking at it."""

    def __init__(self, folder, prepare=None):
        self.home = pathlib.Path(folder)
        if prepare:
            prepare(self.home)
        install_agents(self.home)
        self.claude = self.home / ".claude/projects/p"
        self.codex = self.home / ".codex/sessions/2026"
        self.claude.mkdir(parents=True)
        self.codex.mkdir(parents=True)
        self.srv = Server(self.home, free_port())
        self.srv.count_by_itself()

    def on(self, *ids):
        for i in ids:
            self.srv.ask("PATCH", f"/v1/sources/{i}", {"enabled": True})

    def source(self, i):
        return next(s for s in self.srv.ask("GET", "/v1/sources")[1] if s["id"] == i)

    def fresh(self, i="claude"):
        return self.srv.totals(every=True).get(i, (0,))[0]

    def data(self):
        return sqlite3.connect(self.home / ".springline/springline.db", isolation_level=None, timeout=5)

    def add(self, *lines):
        with (self.claude / "s.jsonl").open("a") as f:
            f.writelines(lines)


def longest_wait(c, times):
    """Asks what the panel asks, over and over, and tells how long the slowest answer took, in seconds."""
    waits = []
    for _ in range(times):
        began = time.time()
        c.srv.ask("GET", "/v1/now")
        waits.append(time.time() - began)
        time.sleep(0.1)
    return max(waits)


def locked(c):
    c.add(claude_line("r1", NOW - 500))
    c.on("claude")
    until(lambda: c.fresh() == 10)
    free = longest_wait(c, 20)
    db = c.data()
    db.execute("BEGIN IMMEDIATE")
    c.add(claude_line("r2", NOW - 400))
    told = until(lambda: c.source("claude")["error"], 20)
    # As long as this window's questions may take before it says that the server is gone.
    wait = longest_wait(c, 60)
    yield (
        "a locked data file holds no question up for a second",
        "under 1 s" if wait < 1 else f"{wait:.2f} s, and {free:.2f} s while it was free", "under 1 s",
    )
    c.srv.ask("POST", "/v1/refresh")
    time.sleep(3)
    now = c.srv.ask("GET", "/v1/now")[1]
    yield "the first screen says so too, and doesn't seem to be asking for ever", (
        "can't be saved" in now["notice"], now["asking"],
    ), (True, False)
    db.execute("ROLLBACK")
    c.add(claude_line("r3", NOW - 300))
    until(lambda: c.fresh() == 30)
    yield "a locked data file: it's told, and no reply is lost", (
        "can't be saved" in told, c.fresh(),
    ), (True, 30)
    until(lambda: not c.source("claude")["error"])
    yield "and no longer once it's saved", (
        c.source("claude")["error"], c.srv.ask("GET", "/v1/now")[1]["notice"],
    ), ("", "")
    # Killed with replies read and not saved: they are read again.
    db.execute("BEGIN IMMEDIATE")
    c.add(claude_line("r4", NOW - 200))
    until(lambda: c.source("claude")["error"], 20)
    c.srv.proc.kill()
    c.srv.proc.wait()
    db.execute("ROLLBACK")
    db.close()
    c.srv.start()
    until(lambda: c.fresh() == 40)
    yield "a kill before saving loses nothing", c.fresh(), 40


def small_disk(home):
    """Mounts an 8 MB disk where the data goes."""
    image, folder = home / "disk.dmg", home / ".springline"
    folder.mkdir()
    subprocess.run(
        ["hdiutil", "create", "-quiet", "-size", "8m", "-fs", "HFS+", "-volname", "springline-fault", image],
        check=True,
    )
    subprocess.run(["hdiutil", "attach", "-quiet", "-nobrowse", "-mountpoint", folder, image], check=True)


def eject(home):
    subprocess.run(["hdiutil", "detach", "-quiet", "-force", home / ".springline"])


def full_disk(c):
    c.add(claude_line("r1", NOW - 500))
    c.on("claude")
    until(lambda: c.fresh() == 10)
    filler = c.home / ".springline/filler"
    with filler.open("wb", buffering=0) as f:
        for size in (1 << 20, 1 << 12, 512):
            try:
                while True:
                    f.write(b"x" * size)
            except OSError:
                pass
    # More than fits into what the data file has already taken for itself.
    c.add(*(claude_line(f"big{i}", NOW - 400) for i in range(4000)))
    told = until(lambda: c.source("claude")["error"], 25)
    filler.unlink()
    until(lambda: c.fresh() == 40010, 20)
    yield "a full disk: it's told, and nothing is lost once there is room", (
        "can't be saved" in told, c.fresh(),
    ), (True, 40010)
    c.srv.stop()
    yield "and the data file is sound", c.data().execute("PRAGMA integrity_check").fetchone()[0], "ok"


def unreadable(c):
    c.add(
        claude_line("r1", NOW - 500), "not json\n",
        '{"type":"user","message":{"content":"the word \\"assistant\\""}}\n',
        claude_line("half", NOW - 90)[:60],
    )
    shut = c.claude / "shut.jsonl"
    shut.write_text(claude_line("r2", NOW - 400))
    shut.chmod(0)
    folder = c.codex / "24"
    folder.mkdir()
    (folder / "a.jsonl").write_text("".join(codex_lines(NOW - 900)))
    folder.chmod(0)
    c.on("claude", "codex")
    until(lambda: c.source("codex")["error"])
    yield "a file that can't be opened is told, and a half-written line isn't", (c.source("claude")["error"], c.fresh()), (
        "One Claude Code session file couldn't be read, so its tokens are missing.", 10,
    )
    yield "and so is a folder", c.source("codex")["error"], "One Codex session file couldn't be read, so its tokens are missing."
    shut.chmod(0o600)
    folder.chmod(0o700)
    until(lambda: not c.source("claude")["error"] and not c.source("codex")["error"], 25)
    yield "both are read once they can be", (
        c.source("claude")["error"], c.source("codex")["error"], c.fresh(), c.fresh("codex"),
    ), ("", "", 20, 100)


def new_form(c):
    good = claude_line("r1", NOW - 500)
    c.add(
        good, claude_line("r2", NOW - 400).replace("input_tokens", "tokens_in"),
        claude_line("r3", NOW - 300).replace('"usage"', '"use"'),
    )
    meta, record = codex_lines(NOW - 900)
    (c.codex / "a.jsonl").write_text(meta + record + record.replace('"r1"', '"r2"').replace("output_tokens", "tokens_out"))
    whole = {"input": 300, "output": 40, "reasoning": 10, "cache": {"read": 700, "write": 0}}
    opencode(
        c.home,
        [
            ("m1", NOW - 90000, {"input": 300}), ("m2", NOW - 900, whole),
            ("m3", NOW - 800, {**whole, "input": "many"}), ("m4", NOW - 700, None),
        ],
    )
    c.on("claude", "codex", "go")
    want = {
        "claude": "2 lines in Claude Code's session files couldn't be read, so their tokens are missing.",
        "codex": "One line in Codex's session files couldn't be read, so its tokens are missing.",
        "go": "2 OpenCode replies couldn't be read, so their tokens are missing.",
    }
    told = lambda: {i: c.source(i)["error"].replace("OpenCode Go key", "") for i in want}
    until(lambda: told() == want)
    yield "replies in a form that isn't known are told", told(), want
    yield "and the others still count", {i: c.fresh(i) for i in want}, {
        "claude": 10, "codex": 100, "go": 300,
    }
    c.srv.stop()
    c.srv.start()
    until(lambda: told() == want)
    time.sleep(11)
    yield "a restart and another look tell the same", told(), want


def impossible(c):
    """Figures that can't be right, from every side."""
    huge = 2**63 - 1
    c.on("claude", "codex")
    status = {
        "session_id": "s",
        "rate_limits": {"five_hour": {"used_percentage": 90, "resets_at": (NOW + 9000) * 1000}},
    }
    yield "a reset time in milliseconds is taken without it", (
        c.srv.ask("POST", "/v1/statusline", status, c.srv.ingest)[0],
        "can't be right" in c.source("claude")["error"], c.srv.cli("now")[0],
    ), (204, True, 0)
    meta, record = codex_lines(NOW - 900)
    (c.codex / "a.jsonl").write_text(meta + record.replace("900", str(huge)) + record.replace('"r1"', '"r2"'))
    until(lambda: c.fresh("codex") == 100)
    yield "a huge count in a file is told, and the server goes on", (
        c.fresh("codex"), c.source("codex")["error"][:8],
    ), (100, "One line")
    attributes = lambda out: [{"key": k, "value": {"stringValue": v}} for k, v in {"event.name": "codex.sse_event", "event.kind": "response.completed",
        "input_token_count": str(huge), "output_token_count": out, "event.timestamp": iso(NOW - 60), "conversation.id": "t"}.items()]
    code, answer = c.srv.ask(
        "POST", "/v1/logs",
        {"resourceLogs": [{"scopeLogs": [{"logRecords": [{"attributes": attributes(o)} for o in "12"]}]}]},
        c.srv.ingest,
    )
    yield "telemetry with huge counts is refused, not added", (
        code, answer["partialSuccess"]["rejectedLogRecords"], c.fresh("codex"),
    ), (200, "2", 100)
    # What a Springline without these checks may have stored.
    c.srv.stop()
    db = c.data()
    db.executemany(
        "INSERT INTO usage_event VALUES (?,'codex',?,'s','gpt-5.6-sol','p',?,?,0,1,0,0)",
        [("x1", NOW - 50, huge, huge), ("x2", NOW - 40, huge, 1), ("x3", (NOW - 30) * 1000, 1, 1)],
    )
    db.execute(
        "UPDATE limit_window SET resets_at = ? WHERE id = 'claude/five_hour'", ((NOW + 9000) * 1000,),
    )
    db.close()
    c.srv.start()
    stream = socket.create_connection(("127.0.0.1", c.srv.port))
    stream.sendall(f"GET /v1/stream HTTP/1.1\r\nHost: 127.0.0.1\r\nAuthorization: Bearer {c.srv.client}\r\n\r\n".encode())
    # Alerts are looked for every 25 seconds, and only while a window listens.
    time.sleep(28)
    yield "stored ones neither stop the server nor count", (
        c.srv.proc.poll(), c.srv.ask("GET", "/v1/now")[0], c.fresh("codex"),
        "3 stored replies" in c.source("codex")["error"],
    ), (None, 200, 100, True)


def nonsense(c):
    """Requests that make no sense change nothing and say what would."""
    c.on("claude")
    code, answer = c.srv.ask("PATCH", "/v1/sources/claude", {"enabled": False, "key": "x"})
    yield "a change with a wrong half changes nothing", (
        code, answer["message"], c.source("claude")["enabled"],
    ), (400, "Claude Code takes no key", True)
    yield "a typo doesn't switch a source off", (
        c.srv.cli("sources", "claude", "yes")[0], c.srv.cli("sources", "claude")[0],
        c.source("claude")["enabled"],
    ), (1, 1, True)
    yield "off does", (c.srv.cli("sources", "claude", "off")[0], c.source("claude")["enabled"]), (0, False)
    yield "questions are checked", [
        c.srv.ask("GET", f"/v1/usage?{q}")[0]
        for q in ("by=project", "by=projcet", "from=abc", "to=1e9", "bucket=year")
    ], [200, 400, 400, 400, 400]
    yield "and in the terminal", c.srv.cli("usage", "7", "projcet")[0], 1
    now = c.srv.ask("GET", "/v1/settings")[1]
    wrong = [{"level": -5}, {"tray": "grok"}, {"appearance": "pink"}]
    yield "settings are checked", (
        [c.srv.ask("PUT", "/v1/settings", {**now, **w})[0] for w in wrong],
        c.srv.ask("GET", "/v1/settings")[1],
    ), ([400] * 3, now)


def damaged_settings(c):
    c.srv.ask("PUT", "/v1/settings", {**c.srv.ask("GET", "/v1/settings")[1], "setup": True, "level": 60})
    c.srv.stop()
    db = c.data()
    db.execute("UPDATE setting SET value = '{broken' WHERE key = 'settings'")
    c.srv.start()
    now = c.srv.ask("GET", "/v1/now")[1]
    kept = [v for _, v in db.execute("SELECT key, value FROM setting")]
    yield "damaged settings are told and kept, without the first start's page", (now["setup"], now["notice"][:30], kept), (
        True, "Your settings couldn't be read", ["{broken"],
    )
    # A locked data file: the sender of telemetry is asked to try again, and then it counts once.
    c.on("claude")
    body = (ROOT / "fixtures/claude-logs.json").read_bytes()
    db.execute("BEGIN IMMEDIATE")
    code = c.srv.ask("POST", "/v1/logs", body, c.srv.ingest)[0]
    db.execute("ROLLBACK")
    db.close()
    before = c.srv.totals(every=True)
    again = [c.srv.ask("POST", "/v1/logs", body, c.srv.ingest)[0] for _ in range(2)]
    yield "telemetry that can't be saved is sent again", (
        code, before, again, len(c.srv.totals(every=True)),
    ), (503, {}, [200, 200], 1)


def no_start(c):
    """A server that can't start says what is really in the way."""
    said = lambda port, home=c.home: subprocess.run(
        [BINARY, "serve"], env={**c.srv.env, "SPRINGLINE_PORT": str(port), "HOME": str(home)},
        capture_output=True, timeout=15,
    ).stderr.decode().strip()
    yield "a taken port", said(c.srv.port), f"springline: port {c.srv.port} is taken. Is Springline already running?"
    yield "a port that only the system may use", said(80), "springline: macOS doesn't let Springline use port 80"
    for name, spoil in (("folder", lambda f: f.mkdir()), ("text", lambda f: f.write_text("not a database" * 99))):
        home = c.home / name
        (home / ".springline").mkdir(parents=True)
        spoil(home / ".springline/springline.db")
        words = said(free_port(), home)
        yield f"a data file that is a {name}", ("springline.db" in words, "readable?" in words, words.count("\n")), (True, False, 0)


CASES = [
    (no_start, None, None),
    (nonsense, None, None), (damaged_settings, None, None), (unreadable, None, None),
    (new_form, None, None), (impossible, None, None), (locked, None, None), (full_disk, small_disk, eject),
]


def run(case, prepare, tidy):
    with tempfile.TemporaryDirectory(prefix="springline-fault-") as d:
        home = pathlib.Path(d)
        c = None
        try:
            c = Case(home, prepare)
            return list(case(c))
        finally:
            if c:
                c.srv.proc.kill()
                c.srv.proc.wait()
            if tidy:
                tidy(home)


def main():
    with concurrent.futures.ThreadPoolExecutor() as pool:
        for done in [pool.submit(run, *c) for c in CASES]:
            for name, got, want in done.result():
                check(name, got, want)
    return result()


if __name__ == "__main__":
    sys.exit(main())
